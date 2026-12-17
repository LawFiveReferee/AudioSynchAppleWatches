// Law5Encoder.swift
// Self-contained: no UI dependencies. Turns packets into MFSK audio samples.

import Foundation

public enum Law5Encoder {
  public static let sampleRate: Double = 48000

  public struct Burst {
    public var samples: [Float]
    public var sampleRate: Double
    public var frameBytes: Int            // bytes per copy incl. length + CRC
    public var totalBytesOnAir: Int
    public var copies: Int
    public var durationSeconds: Double
    public var leadSeconds: Double        // silence before first preamble
  }

  /// Builds `config.repeats` copies back to back.
  /// - startClockMs: Unix ms at which sample 0 will leave the speaker.
  /// - payloadForCopy: called per copy with the copy index and the Unix ms at which THAT copy's preamble starts
  ///   (embed it as the sender clock stamp). Must return equal-length payloads.
  /// - leadSeconds: sound (R2 style) or silence before the first preamble.
  public static func makeBurst(config: Law5ModemConfig, startClockMs: Double, leadSeconds: Double = 0.15,
                               payloadForCopy: (Int, Int64) -> [UInt8]) -> Burst {
    let sr = sampleRate
    let lead = Int(leadSeconds * sr)
    let gap = Int(config.gapMs / 1000 * sr)
    var out = config.r2Style ? pauseFiller(seconds: leadSeconds, config: config, seed: 0)
                             : [Float](repeating: 0, count: lead)
    var frameLen = 0
    for copy in 0..<max(1, config.repeats) {
      let preambleStartSample = out.count
      let stamp = Int64((startClockMs + Double(preambleStartSample) / sr * 1000).rounded())
      let frame = Law5Framing.frame(payload: payloadForCopy(copy, stamp))
      frameLen = frame.count
      let symbols = config.preambleTones + Law5Framing.encodeSymbols(frame: frame, bitsPerSymbol: config.bitsPerSymbol)
      out += synthesize(symbols: symbols, config: config)
      if config.r2Style { out += flourish(config: config) }
      if copy < config.repeats - 1 {
        out += config.r2Style ? pauseFiller(seconds: config.gapMs / 1000, config: config, seed: copy + 1)
                              : [Float](repeating: 0, count: gap)
      }
    }
    out += config.r2Style ? pauseFiller(seconds: 0.15, config: config, seed: 7) : [Float](repeating: 0, count: Int(0.1 * sr))
    let copies = max(1, config.repeats)
    return Burst(samples: out, sampleRate: sr, frameBytes: frameLen, totalBytesOnAir: frameLen * copies,
                 copies: copies, durationSeconds: Double(out.count) / sr, leadSeconds: Double(lead) / sr)
  }

  /// R2-style: phase-continuous tones that slur into each other during the first 20% of a symbol,
  /// with light vibrato, a second harmonic and a small upward flick in the last 20%.
  /// The decoder only analyses the middle 60% of each symbol, so the effects don't hurt decoding.
  static func synthesizeR2(symbols: [Int], config: Law5ModemConfig) -> [Float] {
    let sr = sampleRate
    let n = Int((config.symbolMs / 1000 * sr).rounded())
    let glideN = max(1, Int(0.2 * Double(n)))
    let tailStart = Int(0.8 * Double(n))
    let amp = Double(max(0, min(1, config.volume))) * 0.95 / 1.2
    var out = [Float](repeating: 0, count: n * symbols.count)
    var phase = 0.0
    var prevF = symbols.first.map { config.frequency(ofTone: $0) } ?? 0
    for (si, tone) in symbols.enumerated() {
      let target = config.frequency(ofTone: tone)
      for i in 0..<n {
        var f = target
        if i < glideN { let u = Double(i) / Double(glideN); f = prevF + (target - prevF) * (u * u * (3 - 2 * u)) }
        else if i >= tailStart { let u = Double(i - tailStart) / Double(n - tailStart); f += 60 * u * u }
        let t = Double(si * n + i) / sr
        f += 8 * sin(2 * Double.pi * 22 * t)
        phase += 2 * Double.pi * f / sr
        if phase > 2 * Double.pi * 1000 { phase -= 2 * Double.pi * 1000 }
        out[si * n + i] = Float(amp * (sin(phase) + 0.2 * sin(2 * phase)))
      }
      prevF = target + 60
    }
    let ramp = Int(0.006 * sr)
    for i in 0..<min(ramp, out.count) {
      let e = Float(0.5 - 0.5 * cos(Double.pi * Double(i) / Double(ramp)))
      out[i] *= e; out[out.count - 1 - i] *= e
    }
    return out
  }

  // MARK: R2 pauses

  /// Pauses at least this long get a low whistle; shorter ones get clicks.
  static let longPauseSeconds = 0.25

  /// Sound for a pause that would otherwise be silent. Stays below the modem band (whistles) or is
  /// too brief to matter (clicks), and fades to silence at both ends, so the decoder is unaffected.
  static func pauseFiller(seconds: Double, config: Law5ModemConfig, seed: Int) -> [Float] {
    let n = Int(seconds * sampleRate)
    guard n > 0 else { return [] }
    return seconds >= longPauseSeconds ? whistle(samples: n, config: config, seed: seed)
                                       : clicks(samples: n, config: config, seed: seed)
  }

  /// A very low, warbling "wheeoo" (228-480 Hz). Even seeds rise then fall, odd seeds fall then rise.
  static func whistle(samples n: Int, config: Law5ModemConfig, seed: Int) -> [Float] {
    let sr = sampleRate
    // An octave below the original whistle (456-960 Hz), whatever pitch the data tones use.
    let lo = 228.0, hi = 480.0
    let amp = Double(max(0, min(1, config.volume))) * 0.5
    var out = [Float](repeating: 0, count: n)
    var phase = 0.0
    for i in 0..<n {
      let u = Double(i) / Double(n), t = Double(i) / sr
      let arc = pow(sin(Double.pi * u), 0.8)
      var f = seed % 2 == 0 ? lo + (hi - lo) * arc : hi - (hi - lo) * arc
      f *= 1 + 0.035 * sin(2 * Double.pi * (8 + Double(seed % 3)) * t)
      phase += 2 * Double.pi * f / sr
      let edge = min(1, min(u, 1 - u) * Double(n) / (0.03 * sr))
      out[i] = Float(amp * edge * sin(phase))
    }
    return out
  }

  /// A few dry "tk-tk" clicks: a few milliseconds of decaying noise plus a short ping, then silence.
  static func clicks(samples n: Int, config: Law5ModemConfig, seed: Int) -> [Float] {
    let sr = sampleRate
    var out = [Float](repeating: 0, count: n)
    let amp = Double(max(0, min(1, config.volume))) * 0.6
    let count = max(1, min(4, Int(Double(n) / sr / 0.045)))
    var rng: UInt32 = 0x9E3779B1 &* UInt32(truncatingIfNeeded: seed + 1)   // UInt32 math: the watch has 32-bit Int
    let usable = Int(Double(n) * 0.8)
    for c in 0..<count {
      let start = Int(0.01 * sr) + c * max(1, usable / count)
      let len = Int(0.006 * sr)
      let pitch = 900 + 450 * Double((c + seed) % 3)
      var prev = 0.0
      for k in 0..<len where start + k < n {
        let t = Double(k) / sr
        rng = rng &* 1664525 &+ 1013904223
        let noise = Double(Int32(bitPattern: rng)) / Double(Int32.max)
        let hp = noise - prev; prev = noise                        // crude high-pass
        let v = 0.6 * hp * exp(-t / 0.0010) + 0.5 * sin(2 * Double.pi * pitch * t) * exp(-t / 0.0015)
        out[start + k] = Float(amp * v * 0.6)
      }
    }
    return out
  }

  /// Distinctive happy R2 whistle played by both watches once a handshake is confirmed:
  /// a swooping rise, three quick chirps, then a long wobbling fall.
  public static func confirmFanfare(volume: Float) -> [Float] {
    let sr = sampleRate
    let amp = Double(max(0.2, min(1, volume))) * 0.8 / 1.25
    var out: [Float] = []
    var phase = 0.0
    func segment(_ dur: Double, vibrato: Double, _ freq: (Double) -> Double) {
      let n = Int(dur * sr)
      let base = out.count
      out += [Float](repeating: 0, count: n)
      for i in 0..<n {
        let u = Double(i) / Double(n), t = Double(base + i) / sr
        let f = freq(u) * (1 + vibrato * sin(2 * Double.pi * 17 * t))
        phase += 2 * Double.pi * f / sr
        let env = min(1, min(u, 1 - u) * dur / 0.015)
        out[base + i] = Float(amp * env * (sin(phase) + 0.25 * sin(2 * phase)))
      }
    }
    segment(0.32, vibrato: 0.02) { 500 + 1500 * pow($0, 1.4) }                    // swoop up
    for _ in 0..<3 { segment(0.11, vibrato: 0) { $0 < 0.5 ? 1500 + 1800 * ($0 * 2) : 3300 - 1800 * (($0 - 0.5) * 2) } }
    segment(0.62, vibrato: 0.05) { 3000 - 2200 * pow($0, 0.8) }                    // long fall
    return out
  }

  /// Rising, wobbling "boo-weep" played after each copy (ignored by the decoder).
  static func flourish(config: Law5ModemConfig) -> [Float] {
    let sr = sampleRate
    let n = Int(0.24 * sr)
    let amp = Double(max(0, min(1, config.volume))) * 0.95 / 1.2
    var out = [Float](repeating: 0, count: n)
    var phase = 0.0
    for i in 0..<n {
      let u = Double(i) / Double(n), t = Double(i) / sr
      let f = (1400 + 2300 * pow(u, 1.6) + 220 * sin(2 * Double.pi * 16 * t))
      phase += 2 * Double.pi * f / sr
      let env = sin(Double.pi * u)
      out[i] = Float(amp * env * (sin(phase) + 0.2 * sin(2 * phase)))
    }
    return out
  }

  /// One sine burst per symbol with short raised-cosine edges (no clicks).
  public static func synthesize(symbols: [Int], config: Law5ModemConfig) -> [Float] {
    if config.r2Style { return synthesizeR2(symbols: symbols, config: config) }
    let sr = sampleRate
    let n = Int((config.symbolMs / 1000 * sr).rounded())
    let ramp = max(1, min(n / 6, Int(0.004 * sr)))
    var out = [Float](repeating: 0, count: n * symbols.count)
    let amp = max(0, min(1, config.volume)) * 0.95
    for (si, tone) in symbols.enumerated() {
      let w = Float(2 * Double.pi * config.frequency(ofTone: tone) / sr)
      let base = si * n
      for i in 0..<n {
        var env: Float = 1
        if i < ramp { env = 0.5 - 0.5 * cosf(Float.pi * Float(i) / Float(ramp)) }
        else if i >= n - ramp { env = 0.5 - 0.5 * cosf(Float.pi * Float(n - 1 - i) / Float(ramp)) }
        out[base + i] = amp * env * sinf(w * Float(i))
      }
    }
    return out
  }
}
