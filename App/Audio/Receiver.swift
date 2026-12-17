import AVFoundation
import SwiftUI

/// Runs the decoder off the audio thread.
private final class DecoderPump: @unchecked Sendable {
  let decoder: Law5Decoder
  let queue = DispatchQueue(label: "law5.decoder", qos: .userInitiated)
  init(config: Law5ModemConfig) { decoder = Law5Decoder(config: config) }
}

/// Listens for either a match-data packet (then plays back a confirmation) or, when `awaitAck`
/// is set, for the confirmation of something this watch just sent.
@Observable final class Receiver {
  enum Status: String { case idle = "Idle", waiting = "Waiting", receiving = "Receiving", decoded = "Decoded", checksumFailed = "Checksum failed" }
  enum AckState: String { case none = "—", scheduled = "Waiting for sender to finish", sending = "Sending confirmation…", sent = "Confirmation sent", failed = "Confirmation failed" }

  var status: Status = .idle
  var level: Double = 0                // 0...1 meter
  var lastPacket: Law5Packet?          // a Law 5 settings/state message
  var lastTable: Law5TablePacket?      // a free-form table message
  var hasMessage: Bool { lastPacket != nil || lastTable != nil }
  var lastSummary = ""
  var lastRawOffsetMs: Double?
  var lastFrameSignal: (quality: Double, snr: Double)?
  var failures = 0
  var errorText: String?
  var decodedTick = 0                  // increments on each successful decode (drives navigation)
  var ackState: AckState = .none       // receiver side of the handshake
  var ackConfirmed: Bool?              // sender side: nil = still waiting, true = confirmed, false = timed out

  private var engine: AVAudioEngine?
  private var pump: DecoderPump?
  private var previousRawOffset: Double?
  private var settings: AppSettings?
  private var log: AttemptLog?
  private var awaitAck: (counter: UInt8, crcs: Set<UInt16>)?
  private var pending: (counter: UInt8, crc: UInt16)?
  private var ackTask: Task<Void, Never>?
  private var timeoutTask: Task<Void, Never>?
  private let ackTx = Transmitter()
  private(set) var appliedOffsetMs: Double = 0

  /// True while a confirmation is still due, so leaving the Listen screen must not stop the handshake.
  var handshakeInProgress: Bool { ackState == .scheduled || ackState == .sending }

  /// WHISTLE DETECTOR HOOK: pause the whistle detector while listening here if it shares the mic.
  @MainActor
  func start(settings: AppSettings, log: AttemptLog, awaitAck: (counter: UInt8, crcs: Set<UInt16>)? = nil) async {
    cancelAll()
    self.settings = settings; self.log = log; self.awaitAck = awaitAck
    errorText = nil; lastSummary = ""; failures = 0; ackState = .none
    ackConfirmed = nil
    do {
      guard await AudioHealth().requestMic() else { errorText = "Microphone access denied"; return }
      try await AudioHealth.activateSession()
      let eng = AVAudioEngine()
      let input = eng.inputNode
      let fmt = input.outputFormat(forBus: 0)
      guard fmt.sampleRate > 0 else { errorText = "No microphone input"; return }
      let pump = DecoderPump(config: settings.config)
      self.pump = pump
      let sr = fmt.sampleRate
      input.installTap(onBus: 0, bufferSize: 4096, format: fmt) { [weak self] buffer, when in
        guard let ch = buffer.floatChannelData?[0] else { return }
        let n = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: ch, count: n))
        let nowMs = Clock.nowMs
        var startMs = nowMs - Double(n) / sr * 1000
        if when.isHostTimeValid {
          let dt = AVAudioTime.seconds(forHostTime: mach_absolute_time()) - AVAudioTime.seconds(forHostTime: when.hostTime)
          startMs = nowMs - dt * 1000
        }
        pump.queue.async {
          let result = pump.decoder.feed(samples, sampleRate: sr, chunkStartMs: startMs)
          Task { @MainActor [weak self] in self?.handle(result) }
        }
      }
      eng.prepare(); try eng.start()
      engine = eng; status = .waiting
      if awaitAck != nil {
        timeoutTask = Task { @MainActor [weak self] in
          try? await Task.sleep(for: .seconds(14))
          guard !Task.isCancelled, let self, self.ackConfirmed == nil else { return }
          self.ackConfirmed = false
          self.log?.add(LogEntry(kind: "ACK timeout", bytes: 0, checksumOK: false, note: "no confirmation in 14 s"))
          self.stop()
        }
      }
    } catch { errorText = error.localizedDescription; status = .idle }
  }

  /// Stops the microphone only; a pending confirmation keeps its schedule.
  func stop() {
    engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil; pump = nil
    if status != .decoded { status = .idle }
    level = 0
  }

  /// Stops everything, including any scheduled confirmation.
  func cancelAll() {
    ackTask?.cancel(); timeoutTask?.cancel(); ackTx.cancel()
    pending = nil; stop()
  }

  /// Forgets everything received so the next Listen starts a brand new sync session.
  func resetSession() {
    cancelAll()
    status = .idle; lastPacket = nil; lastTable = nil; lastSummary = ""; lastRawOffsetMs = nil; lastFrameSignal = nil
    failures = 0; errorText = nil; ackState = .none; ackConfirmed = nil
    previousRawOffset = nil; appliedOffsetMs = 0; awaitAck = nil
  }

  /// Call when the Listen/Send screen goes away.
  func leave() { if !handshakeInProgress { cancelAll() } }

  @MainActor private func handle(_ r: Law5Decoder.FeedResult) {
    guard engine != nil, let settings, let log else { return }
    let db = 20 * log10(Double(max(r.rms, 1e-6)))
    level = min(1, max(0, (db + 60) / 60))
    for ev in r.events {
      switch ev {
      case .preambleDetected: if status != .decoded { status = .receiving }
      case .frame(let f): process(f, settings: settings, log: log)
      }
    }
  }

  @MainActor private func process(_ f: Law5Decoder.Frame, settings: AppSettings, log: AttemptLog) {
    var e = LogEntry(kind: "Receive", bytes: f.rawBytes.count, decodeMs: f.processingSeconds * 1000,
                     airtimeSec: f.airtimeSeconds, checksumOK: f.crcOK, qualityPct: Double(f.signalQuality) * 100,
                     snrDb: Double(f.snrDb), corrections: f.hammingCorrections)
    guard f.crcOK else {
      if status != .decoded { status = .checksumFailed }
      failures += 1; e.note = "preamble \(Int(f.preambleScore * 100))%"
      log.add(e); return
    }
    if Law5Packet.isAck(f.payload) { handleAck(f, entry: e, log: log); return }
    guard awaitAck == nil else { return }                       // waiting for an ACK: ignore stray data
    var law5: Law5Packet?, table: Law5TablePacket?
    let counter: UInt8, copyIndex: UInt8, copyCount: UInt8, senderClockMs: Int64
    if Law5TablePacket.isTable(f.payload) {
      guard let t = Law5TablePacket(payload: f.payload) else {
        if status != .decoded { status = .checksumFailed }
        failures += 1; e.note = "bad table packet"; log.add(e); return
      }
      table = t; counter = t.counter; copyIndex = t.copyIndex; copyCount = t.copyCount; senderClockMs = t.senderClockMs
    } else {
      guard let packet = Law5Packet(payload: f.payload) else {
        if status != .decoded { status = .checksumFailed }
        failures += 1; e.note = "bad packet/version"; log.add(e); return
      }
      law5 = packet; counter = packet.counter; copyIndex = packet.copyIndex; copyCount = packet.copyCount
      senderClockMs = packet.senderClockMs
    }
    // Later copies of a message we already have: only use them to learn when the sender is finished.
    if let p = pending, p.counter == counter {
      if ackState == .scheduled, copyIndex + 1 >= copyCount { scheduleAck(after: 0.5) }
      return
    }
    let raw = f.preambleStartMs - Double(senderClockMs)    // receiver − sender
    let applied = settings.calibrationEnabled ? raw : 0
    e.offsetBeforeMs = raw; e.offsetAfterMs = raw - applied
    if let p = previousRawOffset { e.jitterMs = raw - p }
    previousRawOffset = raw
    appliedOffsetMs = applied; lastRawOffsetMs = raw
    lastPacket = law5; lastTable = table
    lastFrameSignal = (Double(f.signalQuality) * 100, Double(f.snrDb))
    if let packet = law5 {
      lastSummary = "\(Law5Format.format(id: packet.formatID)?.name ?? "?") #\(packet.counter)"
    } else if let t = table {
      lastSummary = "Table #\(t.counter) · \(t.rows.count) rows"
    }
    e.note = "#\(counter) copy \(copyIndex + 1)/\(copyCount)" + (table != nil ? " table" : "")
    log.add(e)
    status = .decoded; decodedTick += 1

    // Handshake: echo the frame CRC once the sender has finished its remaining copies.
    let n = f.rawBytes.count
    pending = (counter, (UInt16(f.rawBytes[n - 2]) << 8) | UInt16(f.rawBytes[n - 1]))
    ackState = .scheduled
    let remaining = Int(copyCount) - 1 - Int(copyIndex)
    let c = settings.config
    let stride = c.airtimeSeconds(forFrameBytes: n) + (c.r2Style ? 0.24 : 0) + c.gapMs / 1000
    scheduleAck(after: remaining <= 0 ? 0.5 : Double(remaining) * stride + 0.8)
  }

  @MainActor private func handleAck(_ f: Law5Decoder.Frame, entry: LogEntry, log: AttemptLog) {
    var e = entry; e.kind = "Receive ACK"
    guard let want = awaitAck, let ack = Law5Ack(payload: f.payload) else { return }   // stray ACK
    if ack.counter == want.counter && want.crcs.contains(ack.crcEcho) {
      e.note = "#\(ack.counter) CRC \(String(ack.crcEcho, radix: 16)) matches"; log.add(e)
      ackConfirmed = true; status = .decoded
      timeoutTask?.cancel(); stop()
    } else {
      e.note = "ACK mismatch #\(ack.counter)"; e.checksumOK = false; log.add(e)
    }
  }

  @MainActor private func scheduleAck(after delay: Double) {
    ackTask?.cancel()
    ackTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(delay))
      guard !Task.isCancelled, let self else { return }
      await self.sendAck()
    }
  }

  @MainActor private func sendAck() async {
    guard let p = pending, let settings else { return }
    ackState = .sending
    stop()                                                       // free the mic before the speaker plays
    var cfg = settings.config; cfg.repeats = 2
    let ack = Law5Ack(counter: p.counter, crcEcho: p.crc)
    await ackTx.transmit(config: cfg, label: "Send ACK", trigger: "auto reply to message #\(p.counter)") { _, _ in ack.serialize() }
    ackState = ackTx.status == .done ? .sent : .failed
  }
}
