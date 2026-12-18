import Foundation

/// Equalizer helper: energy in a handful of frequency bands (Goertzel), scaled to 0...1 for display.
enum Bands {
  static let count = 14
  /// Log-spaced from 400 Hz to 4 kHz, which covers the modem tones and the R2-style filler sounds.
  static let frequencies: [Double] = (0..<count).map { 400 * pow(10, Double($0) / Double(count - 1)) }
  static let silent = [Double](repeating: 0, count: count)

  static func analyze(_ samples: UnsafeBufferPointer<Float>, sampleRate: Double) -> [Double] {
    let n = min(samples.count, 1024)
    guard n >= 64, sampleRate > 0 else { return silent }
    let tail = samples.baseAddress! + (samples.count - n)
    return frequencies.map { f in
      let coeff = 2 * cos(2 * Double.pi * f / sampleRate)
      var s1 = 0.0, s2 = 0.0
      for i in 0..<n {
        let s0 = Double(tail[i]) + coeff * s1 - s2
        s2 = s1; s1 = s0
      }
      let power = max(0, s1 * s1 + s2 * s2 - coeff * s1 * s2)
      let amplitude = 2 * power.squareRoot() / Double(n)
      let db = 20 * log10(max(amplitude, 1e-6))
      return min(1, max(0, (db + 60) / 45))
    }
  }

  /// Rises at once, falls slowly, so the bars look steady.
  static func smooth(old: [Double], new: [Double]) -> [Double] {
    guard old.count == new.count else { return new }
    return zip(old, new).map { max($1, $0 * 0.7) }
  }
}
