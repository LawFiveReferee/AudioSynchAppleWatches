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
  /// - payloadForCopy: called per copy with the Unix ms at which THAT copy's preamble starts
  ///   (embed it as the sender clock stamp). Must return equal-length payloads.
  public static func makeBurst(config: Law5ModemConfig, startClockMs: Double,
                               payloadForCopy: (Int64) -> [UInt8]) -> Burst {
    let sr = sampleRate
    let lead = Int(0.15 * sr)
    let gap = Int(config.gapMs / 1000 * sr)
    var out = [Float](repeating: 0, count: lead)
    var frameLen = 0
    for copy in 0..<max(1, config.repeats) {
      let preambleStartSample = out.count
      let stamp = Int64((startClockMs + Double(preambleStartSample) / sr * 1000).rounded())
      let frame = Law5Framing.frame(payload: payloadForCopy(stamp))
      frameLen = frame.count
      let symbols = config.preambleTones + Law5Framing.encodeSymbols(frame: frame, bitsPerSymbol: config.bitsPerSymbol)
      out += synthesize(symbols: symbols, config: config)
      if copy < config.repeats - 1 { out += [Float](repeating: 0, count: gap) }
    }
    out += [Float](repeating: 0, count: Int(0.1 * sr))
    let copies = max(1, config.repeats)
    return Burst(samples: out, sampleRate: sr, frameBytes: frameLen, totalBytesOnAir: frameLen * copies,
                 copies: copies, durationSeconds: Double(out.count) / sr, leadSeconds: Double(lead) / sr)
  }

  /// One sine burst per symbol with short raised-cosine edges (no clicks).
  public static func synthesize(symbols: [Int], config: Law5ModemConfig) -> [Float] {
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
