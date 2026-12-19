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
  enum AckState: String { case none = "—", scheduled = "Waiting for sender to finish", sending = "Sending confirmation…", sent = "Confirmation sent", awaitingFinal = "Waiting for sender's final signal", complete = "Handshake complete", reportedError = "Reported a checksum error", failed = "Confirmation failed" }

  var status: Status = .idle
  var level: Double = 0                // 0...1 meter
  var bands: [Double] = Bands.silent   // equalizer bands (0...1), smoothed
  var rxBytes = 0                      // bytes of the frame being received so far
  var rxTotalBytes = 0                 // size of that frame (0 until its length byte is decoded)
  var lastPacket: Law5Packet?          // a Law 5 settings/state message
  var lastTable: Law5TablePacket?      // a free-form table message
  var lastSync: SyncInfo?              // st, et and arrival time of the last message
  var hasMessage: Bool { lastPacket != nil || lastTable != nil }
  var lastSummary = ""
  var lastRawOffsetMs: Double?
  var offsetIgnored = false            // the measured offset was over the limit, so none was applied
  var lastFrameSignal: (quality: Double, snr: Double)?
  var failures = 0
  var errorText: String?
  var decodedTick = 0                  // increments on each successful decode (drives navigation)
  var ackState: AckState = .none       // receiver side of the handshake
  var ackConfirmed: Bool?              // sender side: nil = still waiting, true = confirmed, false = every attempt failed
  var ackAttemptFailed = false         // sender side: this attempt got no reply or an error report
  var lastAttemptNote = ""             // why the last attempt failed
  var sendAttempt = 0                  // sender side: which attempt is under way (0 = none)
  var sendAttemptsMax = 5

  private var engine: AVAudioEngine?
  private var pump: DecoderPump?
  private var previousRawOffset: Double?
  private var settings: AppSettings?
  private var log: AttemptLog?
  private var awaitAck: (counter: UInt8, crcs: Set<UInt16>)?
  private var awaitFinal: (counter: UInt8, crc: UInt16)?      // receiver side: sender's closing signal still due
  var finalizing = false                                      // sender side: closing signal and whistle in progress
  /// Plays the handshake-complete whistle (owned here so it survives screen changes).
  let fx = ScaleTone()
  /// Sound and/or haptic while the sender waits for the receiver's reply.
  let waiting = WaitingFeedback()
  private var pending: (counter: UInt8, crc: UInt16)?
  private var ackTask: Task<Void, Never>?
  private var timeoutTask: Task<Void, Never>?
  private var nackTask: Task<Void, Never>?
  private let ackTx = Transmitter()
  private(set) var appliedOffsetMs: Double = 0

  /// True while a confirmation is still due, so leaving the Listen screen must not stop the handshake.
  var handshakeInProgress: Bool { ackState == .scheduled || ackState == .sending || ackState == .awaitingFinal || finalizing }

  /// WHISTLE DETECTOR HOOK: pause the whistle detector while listening here if it shares the mic.
  @MainActor
  func start(settings: AppSettings, log: AttemptLog, awaitAck: (counter: UInt8, crcs: Set<UInt16>)? = nil,
             awaitFinal: (counter: UInt8, crc: UInt16)? = nil, ackTimeout: Double = 14) async {
    // Listening for the sender's closing signal must keep the state of the handshake that is under way.
    if awaitFinal == nil { cancelAll() } else { stop(); timeoutTask?.cancel() }
    self.settings = settings; self.log = log; self.awaitAck = awaitAck; self.awaitFinal = awaitFinal
    if awaitFinal == nil {
      errorText = nil; lastSummary = ""; failures = 0; ackState = .none
      ackConfirmed = nil
    }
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
          let bands = samples.withUnsafeBufferPointer { Bands.analyze($0, sampleRate: sr) }
          let result = pump.decoder.feed(samples, sampleRate: sr, chunkStartMs: startMs)
          Task { @MainActor [weak self] in self?.handle(result, bands: bands) }
        }
      }
      // Waiting sound shares this engine (never a second one beside the microphone).
      if awaitAck != nil && settings.waitingMode.hasSound { waiting.attach(to: eng) }
      eng.prepare(); try eng.start()
      engine = eng
      if awaitFinal == nil { status = .waiting }
      if awaitFinal != nil {
        timeoutTask = Task { @MainActor [weak self] in
          try? await Task.sleep(for: .seconds(15))
          guard !Task.isCancelled, let self, self.awaitFinal != nil else { return }
          self.awaitFinal = nil; self.ackState = .sent
          self.log?.add(LogEntry(kind: "Final timeout", bytes: 0, checksumOK: false, note: "no closing signal from sender in 15 s"))
          self.stop()
        }
      }
      if awaitAck != nil {
        ackAttemptFailed = false; lastAttemptNote = ""
        waiting.begin(mode: settings.waitingMode, config: settings.config, seconds: ackTimeout + 1, log: log)
        timeoutTask = Task { @MainActor [weak self] in
          try? await Task.sleep(for: .seconds(ackTimeout))
          guard !Task.isCancelled, let self, self.ackConfirmed == nil, !self.ackAttemptFailed else { return }
          self.ackAttemptFailed = true; self.lastAttemptNote = "no reply"
          self.log?.add(LogEntry(kind: "ACK timeout", bytes: 0, checksumOK: false, note: "no confirmation in \(Int(ackTimeout)) s"))
          self.stop()
        }
      }
    } catch { errorText = error.localizedDescription; status = .idle }
  }

  /// Stops the microphone only; a pending confirmation keeps its schedule.
  func stop() {
    waiting.stop()
    engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil; pump = nil
    waiting.detach()
    if status != .decoded { status = .idle }
    level = 0; bands = Bands.silent
  }

  /// Stops everything, including any scheduled confirmation.
  func cancelAll() {
    ackTask?.cancel(); timeoutTask?.cancel(); nackTask?.cancel(); ackTx.cancel(); fx.stop()
    pending = nil; awaitFinal = nil; finalizing = false; stop()
  }

  /// Forgets everything received so the next Listen starts a brand new sync session.
  func resetSession() {
    cancelAll()
    status = .idle; lastPacket = nil; lastTable = nil; lastSync = nil; lastSummary = ""; lastRawOffsetMs = nil; lastFrameSignal = nil
    failures = 0; errorText = nil; ackState = .none; ackConfirmed = nil; finalizing = false
    ackAttemptFailed = false; lastAttemptNote = ""; sendAttempt = 0
    previousRawOffset = nil; appliedOffsetMs = 0; awaitAck = nil
    rxBytes = 0; rxTotalBytes = 0; level = 0; bands = Bands.silent
  }

  /// Call when the Listen/Send screen goes away.
  func leave() { if !handshakeInProgress { cancelAll() } }

  @MainActor private func handle(_ r: Law5Decoder.FeedResult, bands newBands: [Double]) {
    guard engine != nil, let settings, let log else { return }
    let db = 20 * log10(Double(max(r.rms, 1e-6)))
    level = min(1, max(0, (db + 60) / 60))
    bands = Bands.smooth(old: bands, new: newBands)
    for ev in r.events {
      switch ev {
      case .preambleDetected:
        if awaitAck != nil { waiting.stop() }                  // the reply has started: keep the channel quiet
        nackTask?.cancel(); rxBytes = 0; rxTotalBytes = 0; if status != .decoded { status = .receiving }
      case .frame(let f):
        if f.crcOK { rxBytes = f.rawBytes.count; rxTotalBytes = f.rawBytes.count }
        process(f, settings: settings, log: log)
      }
    }
    if r.state == .receiving, r.frameBytes > 0, r.symbolsTotal > 0 {
      rxTotalBytes = r.frameBytes
      rxBytes = min(r.frameBytes, r.frameBytes * r.symbolsDone / r.symbolsTotal)
    }
  }

  @MainActor private func process(_ f: Law5Decoder.Frame, settings: AppSettings, log: AttemptLog) {
    var e = LogEntry(kind: "Receive", bytes: f.rawBytes.count, decodeMs: f.processingSeconds * 1000,
                     airtimeSec: f.airtimeSeconds, checksumOK: f.crcOK, qualityPct: Double(f.signalQuality) * 100,
                     snrDb: Double(f.snrDb), corrections: f.hammingCorrections)
    guard f.crcOK else {
      if status != .decoded { status = .checksumFailed }
      failures += 1; e.note = "preamble \(Int(f.preambleScore * 100))%"
      log.add(e)
      // A clear preamble but a bad checksum: tell the sender right away so it resends instead of waiting.
      if awaitAck == nil, awaitFinal == nil, pending == nil, f.preambleScore >= 0.6 { scheduleNack() }
      return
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
      if copyIndex + 1 >= copyCount {
        if ackState == .scheduled {
          scheduleAck(after: 0.5)
        } else if ackState == .sent || ackState == .awaitingFinal || ackState == .failed {
          // The sender is sending the message again because it never heard our confirmation: confirm again.
          ackState = .scheduled; scheduleAck(after: 0.5)
        }
      }
      return
    }
    let raw = f.preambleStartMs - Double(senderClockMs)    // receiver − sender
    let overLimit = abs(raw) > settings.maxOffsetSeconds * 1000
    let applied = settings.calibrationEnabled && !overLimit ? raw : 0
    offsetIgnored = settings.calibrationEnabled && overLimit
    e.offsetBeforeMs = raw; e.offsetAfterMs = raw - applied
    if let p = previousRawOffset { e.jitterMs = raw - p }
    previousRawOffset = raw
    appliedOffsetMs = applied; lastRawOffsetMs = raw
    lastPacket = law5; lastTable = table
    var et: Double?
    if let packet = law5 { et = packet.state.map { Double(senderClockMs - $0.periodStartMs) } }
    else if let t = table, case .timer(let tv)? = Law5TablePacket.ordered(t.rows).first(where: \.isTimer)?.value { et = Double(tv.accumMs) }
    lastSync = SyncInfo(sent: false, stMs: Double(senderClockMs), etMs: et, arrivalMs: f.preambleStartMs, calibrated: applied != 0)
    lastFrameSignal = (Double(f.signalQuality) * 100, Double(f.snrDb))
    if let packet = law5 {
      lastSummary = "\(Law5Format.format(id: packet.formatID)?.name ?? "?") #\(packet.counter)"
    } else if let t = table {
      lastSummary = "Table #\(t.counter) · \(t.rows.count) rows"
    }
    e.note = "#\(counter) copy \(copyIndex + 1)/\(copyCount)" + (table != nil ? " table" : "")
      + (offsetIgnored ? String(format: " · offset %+.1f s ignored (limit %.0f s)", raw / 1000, settings.maxOffsetSeconds) : "")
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
    guard let ack = Law5Ack(payload: f.payload) else { return }
    if ack.isError {                                            // the receiver saw our message but its checksum failed
      guard awaitAck != nil, ackConfirmed != true, !ackAttemptFailed else { return }
      e.kind = "Receive NACK"; e.note = "receiver reported a checksum error"; e.checksumOK = false; log.add(e)
      lastAttemptNote = "receiver reported a checksum error"; ackAttemptFailed = true
      timeoutTask?.cancel(); stop()
      return
    }
    if ack.isFinal {                                            // the sender heard our confirmation
      guard let fw = awaitFinal, ack.counter == fw.counter, ack.crcEcho == fw.crc else { return }
      e.kind = "Receive Final"; e.note = "#\(ack.counter) handshake complete"; log.add(e)
      awaitFinal = nil; timeoutTask?.cancel(); ackState = .complete; stop()
      let samples = settings?.confirmSamples() ?? Law5Encoder.confirmFanfare(volume: 0.8)
      Task { @MainActor [weak self] in await self?.fx.playAndWait(samples) }
      return
    }
    guard let want = awaitAck else { return }                   // stray ACK
    if ack.counter == want.counter && want.crcs.contains(ack.crcEcho) {
      e.note = "#\(ack.counter) CRC \(String(ack.crcEcho, radix: 16)) matches"; log.add(e)
      ackConfirmed = true; status = .decoded
      timeoutTask?.cancel(); stop()
      startFinalSequence(counter: ack.counter, crc: ack.crcEcho)
    } else {
      e.note = "ACK mismatch #\(ack.counter)"; e.checksumOK = false; log.add(e)
    }
  }

  /// After a bad frame, wait to see whether another copy follows; if the channel stays quiet, report the error.
  @MainActor private func scheduleNack() {
    nackTask?.cancel()
    nackTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(1.2))
      guard !Task.isCancelled, let self, self.pending == nil, let settings = self.settings, let log = self.log else { return }
      await self.sendNack(settings: settings, log: log)
    }
  }

  @MainActor private func sendNack(settings: AppSettings, log: AttemptLog) async {
    stop()                                                       // free the mic before the speaker plays
    var cfg = settings.config; cfg.repeats = 1
    let nack = Law5Ack(counter: 0, crcEcho: 0, isError: true)
    await ackTx.transmit(config: cfg, label: "Send NACK", trigger: "checksum failed") { _, _ in nack.serialize() }
    nackTask = nil                                               // start() cancels everything, including this task
    await start(settings: settings, log: log)
    ackState = .reportedError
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
    guard ackTx.status == .done else { ackState = .failed; return }
    ackState = .sent
    // Keep listening: the sender answers with a closing signal once it has heard this confirmation.
    ackState = .awaitingFinal
    await start(settings: settings, log: log ?? AttemptLog(), awaitFinal: (p.counter, p.crc))
  }

  /// Sender side, after a confirmation: tell the receiver it was heard, then whistle.
  @MainActor private func startFinalSequence(counter: UInt8, crc: UInt16) {
    guard let settings else { return }
    finalizing = true
    ackTask?.cancel()
    ackTask = Task { @MainActor [weak self] in
      guard let self else { return }
      defer { self.finalizing = false }
      // Let the receiver finish its second confirmation copy and switch its microphone on.
      let c = settings.config
      let wait = c.airtimeSeconds(forFrameBytes: 8) + (c.r2Style ? 0.24 : 0) + c.gapMs / 1000 + 0.15 + 1.0
      try? await Task.sleep(for: .seconds(wait))
      guard !Task.isCancelled else { return }
      var cfg = c; cfg.repeats = 1
      let fin = Law5Ack(counter: counter, crcEcho: crc, isFinal: true)
      await self.ackTx.transmit(config: cfg, label: "Send Final", trigger: "handshake confirmed") { _, _ in fin.serialize() }
      guard !Task.isCancelled else { return }
      self.log?.add(LogEntry(kind: "Handshake complete", bytes: 0, checksumOK: true, note: "#\(counter) confirmed, closing signal sent"))
      await self.fx.playAndWait(settings.confirmSamples())
    }
  }
}
