// Law5WaitingSounds.swift
// Self-contained: Foundation only, no UI or audio-engine dependencies, so it can be lifted into any app.
//
// Quiet "still working" sounds that a sending watch can play while it waits for the receiver's reply.
//
// HOW TO ADD YOUR OWN STYLE
//   1. Write a struct that conforms to `WaitingSoundStyle` (an id, a name and a `render` function that returns
//      mono Float samples between -1 and 1; any level is fine, loudness is matched afterwards).
//   2. Add an instance of it to `WaitingSounds.all`.
// That is all: it joins the random rotation and shows up in the log. Keep every tone below `ceilingHz`
// (the player passes the lowest modem tone minus a margin) so the sound never lands on the data tones the
// microphone is listening for.

import Foundation

public protocol WaitingSoundStyle {
  /// Stable identifier (for logs and saved settings).
  var id: String { get }
  /// Name shown to people.
  var name: String { get }
  /// Renders `seconds` of sound. Keep all frequencies, harmonics included, at or below `ceilingHz`.
  /// `seed` changes on every wait: use it for anything random so repeats do not sound identical.
  func render(seconds: Double, sampleRate: Double, ceilingHz: Double, seed: UInt64) -> [Float]
}

public enum WaitingSounds {
  /// The rotation. Append your own styles here.
  public static let all: [WaitingSoundStyle] = [
    ElectronicPurrChirrup(), ElectronicPurr(), DroidBurble(), DroidHum(),
  ]

  /// Sample rate used for waiting sounds: they are all low, so a low rate keeps the work small.
  public static let sampleRate = 11025.0

  /// Renders a style, fades both ends, matches the loudness across styles and keeps the peak safe.
  public static func render(_ style: WaitingSoundStyle, seconds: Double, ceilingHz: Double,
                            seed: UInt64 = UInt64.random(in: .min ... .max), rms: Float = 0.11) -> [Float] {
    var x = style.render(seconds: seconds, sampleRate: sampleRate, ceilingHz: ceilingHz, seed: seed)
    guard !x.isEmpty else { return x }
    for i in 0..<x.count where !x[i].isFinite { x[i] = 0 }      // a faulty custom style must never reach the speaker
    let n = x.count, fade = min(n / 2, Int(0.25 * sampleRate))
    for i in 0..<fade { let g = Float(i) / Float(fade); x[i] *= g; x[n - 1 - i] *= g }
    var sum: Float = 0
    for v in x { sum += v * v }
    let level = (sum / Float(n)).squareRoot()
    guard level > 1e-9 else { return x }
    var k = rms / level
    let peak = (x.map { abs($0) }.max() ?? 0) * k
    if peak > 0.9 { k *= 0.9 / peak }
    for i in 0..<n { x[i] *= k }
    return x
  }
}

/// Picks styles in random order and never repeats one until every style has been used once
/// (a "shuffle bag"). The first pick of a new round also differs from the last pick of the old one.
public struct WaitingSoundShuffler {
  private var bag: [Int] = []
  private var last: Int?
  public init() {}
  public mutating func next(count: Int) -> Int {
    guard count > 1 else { return 0 }
    bag.removeAll { $0 >= count }
    if bag.isEmpty {
      bag = Array(0..<count).shuffled()
      if bag.first == last { bag.swapAt(0, bag.count - 1) }
    }
    let pick = bag.removeFirst()
    last = pick
    return pick
  }
}

// MARK: - Styles

/// A cat's purr made electronic: a 24 Hz pulsed, buzzy tone that swells like breathing, with a small
/// rising chirrup at the top of each breath.
public struct ElectronicPurrChirrup: WaitingSoundStyle {
  public init() {}
  public var id: String { "purr-chirrup" }
  public var name: String { "Electronic purr + chirrup" }
  public func render(seconds: Double, sampleRate: Double, ceilingHz: Double, seed: UInt64) -> [Float] {
    WaitingSoundKit.purr(f0: 240, rate: 24, chirrup: true, weights: [1, 0.8, 0.6, 0.4, 0.25],
                         seconds: seconds, sampleRate: sampleRate, ceilingHz: ceilingHz)
  }
}

/// The same purr, lower and rounder, with no chirrup.
public struct ElectronicPurr: WaitingSoundStyle {
  public init() {}
  public var id: String { "purr" }
  public var name: String { "Electronic purr" }
  public func render(seconds: Double, sampleRate: Double, ceilingHz: Double, seed: UInt64) -> [Float] {
    WaitingSoundKit.purr(f0: 190, rate: 22, chirrup: false, weights: [1, 0.9, 0.5, 0.3],
                         seconds: seconds, sampleRate: sampleRate, ceilingHz: ceilingHz)
  }
}

/// Sparse, gliding R2-style warbles in the low range.
public struct DroidBurble: WaitingSoundStyle {
  public init() {}
  public var id: String { "burble" }
  public var name: String { "Droid burble" }
  public func render(seconds: Double, sampleRate sr: Double, ceilingHz: Double, seed: UInt64) -> [Float] {
    var rng = WaitingSoundKit.SplitMix64(seed: seed)
    let n = Int(seconds * sr)
    var out = [Float](repeating: 0, count: n)
    let hi = min(900, ceilingHz * 0.95), lo = min(320, hi * 0.45)
    var t = 0.15
    while t < seconds - 0.3 {
      let d = rng.next(in: 0.06...0.16), a = rng.next(in: lo...hi), b = rng.next(in: lo...hi)
      guard d.isFinite, a.isFinite, b.isFinite, t.isFinite else { break }
      let n0 = Int(t * sr), n1 = min(n, Int((t + d) * sr))
      var ph = 0.0
      if n1 > n0 {
        for i in n0..<n1 {
          let u = Double(i - n0) / Double(max(1, n1 - n0))
          let f = a + (b - a) * u + 18 * sin(2 * .pi * 24 * u * d)
          ph += 2 * .pi * f / sr
          var v = sin(ph) * pow(sin(.pi * u), 1.5) * 0.9
          if f * 2 * 1.02 <= ceilingHz { v += 0.25 * sin(2 * ph) * sin(.pi * u) }   // brightness only where it is safe
          out[i] += Float(v)
        }
      }
      t += d + rng.next(in: 0.18...0.55)
    }
    return out
  }
}

/// Two slightly different tones that beat against each other, swelling slowly with a gentle vibrato.
public struct DroidHum: WaitingSoundStyle {
  public init() {}
  public var id: String { "hum" }
  public var name: String { "Droid hum" }
  public func render(seconds: Double, sampleRate sr: Double, ceilingHz: Double, seed: UInt64) -> [Float] {
    let n = Int(seconds * sr)
    let base = min(420, ceilingHz * 0.9)
    let harmonic = base * 2 * 1.02 <= ceilingHz
    var out = [Float](repeating: 0, count: n)
    var p1 = 0.0, p2 = 0.0
    for i in 0..<n {
      let t = Double(i) / sr
      let v = 1 + 0.015 * sin(2 * .pi * 4.3 * t)
      p1 += 2 * .pi * base * v / sr; p2 += 2 * .pi * (base + 7) * v / sr
      let env = 0.45 + 0.55 * WaitingSoundKit.smooth(0.5 - 0.5 * cos(2 * .pi * t / 3.0))
      out[i] = Float((sin(p1) + sin(p2) + (harmonic ? 0.35 * sin(2 * p1) : 0)) * env)
    }
    return out
  }
}

// MARK: - Helpers for writing styles

public enum WaitingSoundKit {
  public static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }

  /// Small seeded random generator, so a style can be random yet repeatable.
  public struct SplitMix64 {
    var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func nextBits() -> UInt64 {
      state &+= 0x9E3779B97F4A7C15
      var z = state
      z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
      z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
      return z ^ (z >> 31)
    }
    public mutating func next(in r: ClosedRange<Double>) -> Double {
      r.lowerBound + (r.upperBound - r.lowerBound) * Double(nextBits() >> 11) / 9007199254740992.0   // 2^53, written out: Int is only 32 bits on Apple Watch
    }
  }

  /// A pulsed harmonic tone (the purr): `rate` Hz pulses, a slow breathing swell, optional chirrup.
  public static func purr(f0 requested: Double, rate: Double, chirrup: Bool, weights: [Double],
                          seconds: Double, sampleRate sr: Double, ceilingHz: Double) -> [Float] {
    let f0 = min(requested, ceilingHz * 0.9)
    let w = weights.enumerated().map { f0 * Double($0.offset + 1) * 1.012 <= ceilingHz ? $0.element : 0 }
    let n = Int(seconds * sr), cycle = 2.5
    let chirpLo = min(520, ceilingHz * 0.5), chirpHi = min(900, ceilingHz * 0.9)
    var out = [Float](repeating: 0, count: n)
    var ph = 0.0, pp = 0.0
    for i in 0..<n {
      let t = Double(i) / sr
      let breath = 0.35 + 0.65 * smooth(0.5 - 0.5 * cos(2 * .pi * t / cycle))
      pp += 2 * .pi * (rate + 2 * sin(2 * .pi * 0.35 * t)) / sr
      let gate = pow(0.5 + 0.5 * cos(pp), 1.6)
      ph += 2 * .pi * f0 * (1 + 0.012 * sin(2 * .pi * 5.2 * t)) / sr
      var h = 0.0
      for (k, wt) in w.enumerated() where wt > 0 { h += wt * sin(ph * Double(k + 1)) }
      var x = h * gate * breath
      if chirrup {
        let tc = t.truncatingRemainder(dividingBy: cycle) - cycle * 0.42
        if tc >= 0 && tc < 0.11 {
          let e = pow(sin(.pi * tc / 0.11), 2)
          x += 1.1 * e * sin(2 * .pi * (chirpLo * tc + (chirpHi - chirpLo) / 2 * tc * tc / 0.11))
        }
      }
      out[i] = Float(x)
    }
    return out
  }
}
