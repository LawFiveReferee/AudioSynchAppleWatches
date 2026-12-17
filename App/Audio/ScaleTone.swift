import AVFoundation
import SwiftUI

/// Plays short generated sounds: the do-re-mi scale (to check that Silent Mode is off, since watchOS
/// exposes no silent-mode flag) and the R2-style whistle that marks a confirmed handshake.
@Observable final class ScaleTone {
  var playing = false
  private var engine: AVAudioEngine?
  private var task: Task<Void, Never>?

  /// C5 D5 E5 F5 G5 A5 B5 C6
  static let notes: [Double] = [523.25, 587.33, 659.25, 698.46, 783.99, 880.00, 987.77, 1046.50]

  static func scaleSamples(volume: Float) -> [Float] {
    let sr = 48000.0
    var samples: [Float] = []
    let amp = Double(max(0.2, min(1, volume))) * 0.8
    for (i, f) in notes.enumerated() {
      let dur = i == notes.count - 1 ? 0.7 : 0.28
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
    return samples
  }

  /// Plays the scale in the background (the Send screen's silent-mode check).
  @MainActor
  func play(volume: Float) {
    guard !playing else { return }
    task = Task { @MainActor [weak self] in
      guard let self else { return }
      AttemptLogHub.log?.add(LogEntry(kind: "Sound test", bytes: 0, note: "do-re-mi scale played from the Send screen"))
      await self.playAndWait(Self.scaleSamples(volume: volume))
    }
  }

  /// Plays mono 48 kHz samples and returns when they have finished (or `stop()` was called).
  @MainActor
  func playAndWait(_ samples: [Float]) async {
    guard !playing, !samples.isEmpty else { return }
    playing = true
    defer { engine?.stop(); engine = nil; playing = false }
    do {
      try await AudioHealth.activateSession()
      let sr = 48000.0
      let eng = AVAudioEngine(); engine = eng
      let player = AVAudioPlayerNode()
      let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
      eng.attach(player); eng.connect(player, to: eng.mainMixerNode, format: fmt)
      try eng.start()
      guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
      buf.frameLength = AVAudioFrameCount(samples.count)
      samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
      player.scheduleBuffer(buf, completionHandler: nil)
      player.play()
      try await Task.sleep(for: .seconds(Double(samples.count) / sr + 0.2))
    } catch {}
  }

  func stop() { task?.cancel(); engine?.stop(); engine = nil; playing = false }
}
