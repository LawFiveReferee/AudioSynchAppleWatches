import AVFoundation
import SwiftUI

@Observable final class Transmitter {
  enum Status: Equatable { case idle, preparing, playing, done, failed(String) }
  var status: Status = .idle
  var progress: Double = 0
  var bytesSent = 0
  var totalBytes = 0
  var airtime: Double = 0
  private var engine: AVAudioEngine?
  private var task: Task<Void, Never>?

  func cancel() { task?.cancel(); teardown(); status = .idle }

  private func teardown() { engine?.stop(); engine = nil }

  /// WHISTLE DETECTOR HOOK: a real referee app would pause its whistle detector before this
  /// call and resume it after `transmit` returns, so the app does not hear its own modem.
  @MainActor
  func transmit(packet: Law5Packet, config: Law5ModemConfig, log: AttemptLog) async {
    status = .preparing; progress = 0; bytesSent = 0
    do {
      try await AudioHealth.activateSession()
      let eng = AVAudioEngine(); engine = eng
      let player = AVAudioPlayerNode()
      let fmt = AVAudioFormat(standardFormatWithSampleRate: Law5Encoder.sampleRate, channels: 1)!
      eng.attach(player); eng.connect(player, to: eng.mainMixerNode, format: fmt)
      try eng.start()

      let lead = 0.8
      let latency = AVAudioSession.sharedInstance().outputLatency
      let nowMs = Clock.nowMs
      let hostNow = mach_absolute_time()
      // Sample 0 leaves the speaker at (now + lead + output latency); stamps derive from that.
      let startMs = nowMs + lead * 1000 + latency * 1000
      let burst = Law5Encoder.makeBurst(config: config, startClockMs: startMs) { stamp in
        var p = packet; p.senderClockMs = stamp; return p.serialize()
      }
      guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(burst.samples.count)) else {
        throw NSError(domain: "Law5", code: 1, userInfo: [NSLocalizedDescriptionKey: "Buffer allocation failed"])
      }
      buf.frameLength = AVAudioFrameCount(burst.samples.count)
      burst.samples.withUnsafeBufferPointer { src in buf.floatChannelData![0].update(from: src.baseAddress!, count: src.count) }
      totalBytes = burst.totalBytesOnAir; airtime = burst.durationSeconds
      player.scheduleBuffer(buf, completionHandler: nil)
      player.play(at: AVAudioTime(hostTime: hostNow + AVAudioTime.hostTime(forSeconds: lead)))
      status = .playing

      let began = Date()
      while !Task.isCancelled {
        let t = Date().timeIntervalSince(began) - lead
        progress = min(1, max(0, t / burst.durationSeconds))
        bytesSent = Int(Double(totalBytes) * progress)
        if t >= burst.durationSeconds { break }
        try await Task.sleep(for: .milliseconds(100))
      }
      progress = 1; bytesSent = totalBytes
      teardown(); status = .done
      log.add(LogEntry(kind: "Send", bytes: totalBytes, airtimeSec: burst.durationSeconds,
                       note: String(format: "%dx%dB, out-lat %.0fms", burst.copies, burst.frameBytes, latency * 1000)))
    } catch {
      teardown(); status = .failed(error.localizedDescription)
    }
  }
}
