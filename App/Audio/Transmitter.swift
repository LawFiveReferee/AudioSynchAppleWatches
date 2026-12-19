import AVFoundation
import SwiftUI
import WatchKit

@Observable final class Transmitter {
  enum Status: Equatable { case idle, preparing, playing, done, failed(String) }
  var status: Status = .idle
  var progress: Double = 0
  var bytesSent = 0
  var totalBytes = 0
  var airtime: Double = 0
  var bands: [Double] = Bands.silent   // equalizer bands of the sound being played (0...1), smoothed
  /// CRC-16 of every frame (one per copy) of the last transmission; an ACK must echo one of these.
  var sentCRCs: Set<UInt16> = []
  /// The sender's clock reading (ms) at the start of the first copy's sound: the message's `st`.
  var firstStampMs: Int64 = 0
  private var engine: AVAudioEngine?
  private var buildNote = ""

  func cancel() { teardown(); status = .idle; progress = 0; bytesSent = 0; bands = Bands.silent }

  private func teardown() { engine?.stop(); engine = nil }

  /// Plays `config.repeats` copies. `build` returns the payload for (copy index, sender clock stamp).
  /// WHISTLE DETECTOR HOOK: a real referee app would pause its whistle detector before this
  /// call and resume it after `transmit` returns, so the app does not hear its own modem.
  @MainActor
  func transmit(config: Law5ModemConfig, label: String = "Send", trigger: String = "unknown", build: @escaping (Int, Int64) -> [UInt8]) async {
    status = .preparing; progress = 0; bytesSent = 0; sentCRCs = []; bands = Bands.silent
    // Record what started this transmission and whether the app was in front, to trace unexpected sends.
    let appState: String
    switch WKApplication.shared().applicationState {
    case .active: appState = "app active"
    case .inactive: appState = "app inactive"
    case .background: appState = "app background"
    @unknown default: appState = "app state ?"
    }
    AttemptLogHub.log?.add(LogEntry(kind: "Start \(label)", bytes: 0, note: "trigger: \(trigger) · \(appState)"))
    do {
      try await AudioHealth.activateSession()
      let eng = AVAudioEngine(); engine = eng
      let player = AVAudioPlayerNode()
      let fmt = AVAudioFormat(standardFormatWithSampleRate: Law5Encoder.sampleRate, channels: 1)!
      eng.attach(player); eng.connect(player, to: eng.mainMixerNode, format: fmt)
      try eng.start()

      // Playback is scheduled `lead` seconds ahead, which must outlast building the audio (long tables
      // take a while). If building was too slow, build again with a longer lead.
      let latency = AVAudioSession.sharedInstance().outputLatency
      let introSeconds = config.r2Style ? 0.6 : 0.15          // whistle or silence before the first preamble
      func buildBurst(lead: Double) -> (burst: Law5Encoder.Burst, hostNow: UInt64, began: Date, took: Double, crcs: Set<UInt16>, firstStamp: Int64) {
        let began = Date()
        let nowMs = Clock.nowMs
        let hostNow = mach_absolute_time()
        // Sample 0 leaves the speaker at (now + lead + output latency); stamps derive from that.
        let startMs = nowMs + lead * 1000 + latency * 1000
        var crcs: Set<UInt16> = []
        var firstStamp: Int64 = 0
        let burst = Law5Encoder.makeBurst(config: config, startClockMs: startMs, leadSeconds: introSeconds) { copy, stamp in
          if copy == 0 { firstStamp = stamp }
          let payload = build(copy, stamp)
          let f = Law5Framing.frame(payload: payload)
          crcs.insert((UInt16(f[f.count - 2]) << 8) | UInt16(f[f.count - 1]))
          return payload
        }
        return (burst, hostNow, began, Date().timeIntervalSince(began), crcs, firstStamp)
      }
      // The stamps inside the message assume sound starts exactly `lead` seconds after the build began. If building
      // (or copying) takes longer than that, sound would start late and the receiver would measure a clock offset
      // that is too large by the delay. So rebuild with a longer lead until there is real slack.
      var lead = 0.35, tries = 0, slack = 0.0
      var built = buildBurst(lead: lead)
      var buf: AVAudioPCMBuffer
      while true {
        guard let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(built.burst.samples.count)) else {
          throw NSError(domain: "Law5", code: 1, userInfo: [NSLocalizedDescriptionKey: "Buffer allocation failed"])
        }
        b.frameLength = AVAudioFrameCount(built.burst.samples.count)
        built.burst.samples.withUnsafeBufferPointer { src in b.floatChannelData![0].update(from: src.baseAddress!, count: src.count) }
        buf = b
        let playHost = built.hostNow + AVAudioTime.hostTime(forSeconds: lead)
        slack = AVAudioTime.seconds(forHostTime: playHost) - AVAudioTime.seconds(forHostTime: mach_absolute_time())
        if slack >= 0.1 || tries >= 6 { break }
        tries += 1
        lead = max(lead, Date().timeIntervalSince(built.began)) * 1.6 + 0.5
        built = buildBurst(lead: lead)
      }
      let burst = built.burst, hostNow = built.hostNow, playBegan = built.began
      buildNote = String(format: "build %.0fms, lead %.0fms, slack %.0fms%@", built.took * 1000, lead * 1000, slack * 1000, slack < 0 ? " LATE" : "")
      sentCRCs = built.crcs
      firstStampMs = built.firstStamp
      totalBytes = burst.totalBytesOnAir; airtime = burst.durationSeconds
      player.scheduleBuffer(buf, completionHandler: nil)
      player.play(at: AVAudioTime(hostTime: hostNow + AVAudioTime.hostTime(forSeconds: lead)))
      status = .playing

      while !Task.isCancelled {
        let t = Date().timeIntervalSince(playBegan) - lead
        progress = min(1, max(0, t / burst.durationSeconds))
        bytesSent = Int(Double(totalBytes) * progress)
        if t >= burst.durationSeconds { break }
        // Equalizer: analyse the 1024 samples that just left the speaker.
        let end = min(burst.samples.count, Int(t * Law5Encoder.sampleRate))
        let fresh: [Double]
        if t > 0, end > 64 {
          fresh = burst.samples.withUnsafeBufferPointer { Bands.analyze(UnsafeBufferPointer(rebasing: $0[max(0, end - 1024)..<end]), sampleRate: Law5Encoder.sampleRate) }
        } else { fresh = Bands.silent }
        bands = Bands.smooth(old: bands, new: fresh)
        try await Task.sleep(for: .milliseconds(60))
      }
      bands = Bands.silent
      progress = 1; bytesSent = totalBytes
      teardown(); status = .done
      AttemptLogHub.log?.add(LogEntry(kind: label, bytes: totalBytes, airtimeSec: burst.durationSeconds,
                       note: String(format: "%dx%dB, out-lat %.0fms, ", burst.copies, burst.frameBytes, latency * 1000) + buildNote))
    } catch {
      teardown(); status = .failed(error.localizedDescription)
    }
  }
}

/// Lets audio classes write to the shared log without threading it through every call.
enum AttemptLogHub { static var log: AttemptLog? }
