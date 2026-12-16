import AVFoundation
import SwiftUI

/// Runs the decoder off the audio thread.
private final class DecoderPump: @unchecked Sendable {
  let decoder: Law5Decoder
  let queue = DispatchQueue(label: "law5.decoder", qos: .userInitiated)
  init(config: Law5ModemConfig) { decoder = Law5Decoder(config: config) }
}

@Observable final class Receiver {
  enum Status: String { case idle = "Idle", waiting = "Waiting", receiving = "Receiving", decoded = "Decoded", checksumFailed = "Checksum failed" }
  var status: Status = .idle
  var level: Double = 0                // 0...1 meter
  var lastPacket: Law5Packet?
  var lastSummary = ""
  var lastRawOffsetMs: Double?
  var lastFrameSignal: (quality: Double, snr: Double)?
  var failures = 0
  var errorText: String?
  var decodedTick = 0                  // increments on each successful decode (drives navigation)

  private var engine: AVAudioEngine?
  private var pump: DecoderPump?
  private var previousRawOffset: Double?
  private var settings: AppSettings?
  private var log: AttemptLog?
  private(set) var appliedOffsetMs: Double = 0

  /// WHISTLE DETECTOR HOOK: pause the whistle detector while listening here if it shares the mic.
  @MainActor
  func start(settings: AppSettings, log: AttemptLog) async {
    stop()
    self.settings = settings; self.log = log
    errorText = nil; lastSummary = ""; failures = 0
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
    } catch { errorText = error.localizedDescription; status = .idle }
  }

  func stop() {
    engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil; pump = nil
    if status != .decoded { status = .idle }
    level = 0
  }

  @MainActor private func handle(_ r: Law5Decoder.FeedResult) {
    guard engine != nil, let settings, let log else { return }
    let db = 20 * log10(Double(max(r.rms, 1e-6)))
    level = min(1, max(0, (db + 60) / 60))
    for ev in r.events {
      switch ev {
      case .preambleDetected: status = .receiving
      case .frame(let f): process(f, settings: settings, log: log)
      }
    }
  }

  @MainActor private func process(_ f: Law5Decoder.Frame, settings: AppSettings, log: AttemptLog) {
    var e = LogEntry(kind: "Receive", bytes: f.rawBytes.count, decodeMs: f.processingSeconds * 1000,
                     airtimeSec: f.airtimeSeconds, checksumOK: f.crcOK, qualityPct: Double(f.signalQuality) * 100,
                     snrDb: Double(f.snrDb), corrections: f.hammingCorrections)
    guard f.crcOK, let packet = Law5Packet(payload: f.payload) else {
      status = .checksumFailed; failures += 1
      e.note = f.crcOK ? "bad packet/version" : "preamble \(Int(f.preambleScore * 100))%"
      log.add(e); return
    }
    let raw = f.preambleStartMs - Double(packet.senderClockMs)    // receiver − sender
    let applied = settings.calibrationEnabled ? raw : 0
    e.offsetBeforeMs = raw; e.offsetAfterMs = raw - applied
    if let p = previousRawOffset { e.jitterMs = raw - p }
    previousRawOffset = raw
    appliedOffsetMs = applied; lastRawOffsetMs = raw
    lastPacket = packet; lastFrameSignal = (Double(f.signalQuality) * 100, Double(f.snrDb))
    lastSummary = "\(Law5Format.format(id: packet.formatID)?.name ?? "?") #\(packet.counter)"
    e.note = "#\(packet.counter)"
    log.add(e)
    status = .decoded; decodedTick += 1
    stop()
  }
}
