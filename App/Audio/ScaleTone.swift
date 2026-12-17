import AVFoundation
import SwiftUI

/// Plays a do-re-mi-fa-sol-la-ti-do scale so the user can hear whether Silent Mode is muting the watch.
/// watchOS exposes no silent-mode flag, so this is the only way to check.
@Observable final class ScaleTone {
  var playing = false
  private var engine: AVAudioEngine?
  private var task: Task<Void, Never>?

  /// C5 D5 E5 F5 G5 A5 B5 C6
  static let notes: [Double] = [523.25, 587.33, 659.25, 698.46, 783.99, 880.00, 987.77, 1046.50]

  @MainActor
  func play(volume: Float) {
    guard !playing else { return }
    playing = true
    task = Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        try await AudioHealth.activateSession()
        let sr = 48000.0
        let eng = AVAudioEngine(); self.engine = eng
        let player = AVAudioPlayerNode()
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
        eng.attach(player); eng.connect(player, to: eng.mainMixerNode, format: fmt)
        try eng.start()

        var samples: [Float] = []
        let amp = Double(max(0.2, min(1, volume))) * 0.8
        for (i, f) in Self.notes.enumerated() {
          let dur = i == Self.notes.count - 1 ? 0.7 : 0.28
          let n = Int(dur * sr)
          let attack = Int(0.01 * sr), release = Int(0.06 * sr)
          for k in 0..<n {
            let t = Double(k) / sr
            var env = 1.0
            if k < attack { env = Double(k) / Double(attack) }
            if k > n - release { env = min(env, Double(n - k) / Double(release)) }
            let v = sin(2 * .pi * f * t) + 0.25 * sin(4 * .pi * f * t)
            samples.append(Float(v / 1.25 * amp * env))
          }
        }
        guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)) else { throw CancellationError() }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
        player.scheduleBuffer(buf, completionHandler: nil)
        player.play()
        AttemptLogHub.log?.add(LogEntry(kind: "Sound test", bytes: 0, note: "do-re-mi scale played from the Send screen"))
        try await Task.sleep(for: .seconds(Double(samples.count) / sr + 0.2))
      } catch {}
      self.finish()
    }
  }

  @MainActor func stop() { task?.cancel(); finish() }

  @MainActor private func finish() {
    engine?.stop(); engine = nil; playing = false
  }
}
