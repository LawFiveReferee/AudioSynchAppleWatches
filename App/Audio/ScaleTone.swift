import AVFoundation
import SwiftUI

/// Plays short generated sounds: the do-re-mi scale (to check that Silent Mode is off, since watchOS
/// exposes no silent-mode flag) and the R2-style whistle that marks a confirmed handshake.
@Observable final class ScaleTone {
  var playing = false
  private var engine: AVAudioEngine?
  private var task: Task<Void, Never>?

  /// A C-major scale (do re mi fa sol la ti, repeating in each octave) that starts on the scale note
  /// nearest the lowest modem tone and ends on the one nearest the highest, so it covers the same range.
  static func scaleNotes(config: Law5ModemConfig) -> [Double] {
    var all: [Double] = []
    for octave in 2...9 {
      for semis in [0, 2, 4, 5, 7, 9, 11] {
        let midi = 12 * (octave + 1) + semis
        all.append(440 * pow(2, Double(midi - 69) / 12))
      }
    }
    func nearest(_ f: Double) -> Int { all.indices.min { abs(log2(all[$0] / f)) < abs(log2(all[$1] / f)) } ?? 0 }
    let lo = nearest(config.baseFrequency), hi = nearest(config.topFrequency)
    return Array(all[min(lo, hi)...max(lo, hi)])
  }

  static func scaleSamples(config: Law5ModemConfig) -> [Float] {
    let sr = 48000.0
    let notes = scaleNotes(config: config)
    var samples: [Float] = []
    let amp = Double(max(0.2, min(1, config.volume))) * 0.8
    let step = notes.count > 9 ? 0.2 : 0.28
    for (i, f) in notes.enumerated() {
      let dur = i == notes.count - 1 ? 0.7 : step
      let n = Int(dur * sr)
      let attack = Int(0.01 * sr), release = Int(0.06 * sr)
      for k in 0..<n {
        let t = Double(k) / sr
        var env = 1.0
        if k < attack { env = Double(k) / Double(attack) }
        if k > n - release { env = min(env, Double(n - k) / Double(release)) }
        let v = sin(2 * .pi * f * t) + 0.2 * sin(4 * .pi * f * t)
        samples.append(Float(v / 1.2 * amp * env))
      }
    }
    return samples
  }

  /// Plays the scale in the background (the Send screen's silent-mode check).
  @MainActor
  func play(config: Law5ModemConfig) {
    guard !playing else { return }
    task = Task { @MainActor [weak self] in
      guard let self else { return }
      let notes = Self.scaleNotes(config: config)
      AttemptLogHub.log?.add(LogEntry(kind: "Sound test", bytes: 0,
        note: String(format: "do-re-mi scale, %d notes, %.0f–%.0f Hz", notes.count, notes.first ?? 0, notes.last ?? 0)))
      await self.playAndWait(Self.scaleSamples(config: config))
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
