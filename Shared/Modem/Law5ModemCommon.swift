// Law5ModemCommon.swift
// Self-contained: no UI dependencies. Shared modem configuration, framing and forward error correction.
//
// Pipeline: payload -> [len][payload][CRC16] -> nibbles -> Hamming(8,4) (SECDED) -> bit interleave
//           (4 codewords, bit-major so one bad symbol hits <=1 bit per codeword) -> MFSK symbols.

import Foundation

public struct Law5ModemConfig: Codable, Equatable {
  public var baseFrequency: Double = 1200      // Hz, tone 0
  public var toneSpacing: Double = 150         // Hz between adjacent tones
  public var bitsPerSymbol: Int = 4            // 2...4 -> 4/8/16 tones
  public var symbolMs: Double = 30             // symbol duration
  public var repeats: Int = 1                  // copies sent back to back (a failed attempt is resent instead)
  public var volume: Float = 0.8               // 0...1 digital amplitude
  public var gapMs: Double = 400               // silence between copies
  public var detectThreshold: Float = 0.45     // preamble match score (0...1) to lock
  public var r2Style: Bool = true              // glides between tones, vibrato, harmonic, end flourish (sound only)

  public init() {}

  public var toneCount: Int { 1 << bitsPerSymbol }
  public func frequency(ofTone t: Int) -> Double { baseFrequency + Double(t) * toneSpacing }
  public var topFrequency: Double { frequency(ofTone: toneCount - 1) }
  /// Net payload rate after the 1/2-rate Hamming code.
  public var netBitsPerSecond: Double { Double(bitsPerSymbol) / (symbolMs / 1000) / 2 }

  /// Known symbols sent first: 8 alternating extreme tones + 4 sync tones.
  public var preambleTones: [Int] {
    let m = toneCount
    return [0, m - 1, 0, m - 1, 0, m - 1, 0, m - 1, m / 2, 1, m - 2, m / 2 - 1]
  }

  public func symbolCount(forFrameBytes n: Int) -> Int { Law5Framing.dataSymbolCount(frameBytes: n, bitsPerSymbol: bitsPerSymbol) }
  public func airtimeSeconds(forFrameBytes n: Int) -> Double {
    Double(preambleTones.count + symbolCount(forFrameBytes: n)) * symbolMs / 1000
  }
}

public enum Law5Framing {
  public static let maxPayload = 200

  /// [len][payload][crc hi][crc lo]; CRC covers len + payload.
  public static func frame(payload: [UInt8]) -> [UInt8] {
    let payload = payload.count > 255 ? Array(payload.prefix(255)) : payload   // callers keep to maxPayload
    var f = [UInt8(payload.count)] + payload
    let crc = Law5CRC.crc16(f)
    f.append(UInt8(crc >> 8)); f.append(UInt8(crc & 0xFF))
    return f
  }

  /// Returns the payload if length and CRC are valid.
  public static func unframe(_ bytes: [UInt8]) -> [UInt8]? {
    guard bytes.count >= 3 else { return nil }
    let n = Int(bytes[0])
    guard bytes.count >= n + 3 else { return nil }
    let body = Array(bytes[0..<(n + 1)])
    let crc = (UInt16(bytes[n + 1]) << 8) | UInt16(bytes[n + 2])
    return Law5CRC.crc16(body) == crc ? Array(bytes[1..<(n + 1)]) : nil
  }

  // MARK: Hamming(8,4) SECDED

  static func hammingEncode(_ nibble: UInt8) -> UInt8 {
    let d1 = nibble >> 3 & 1, d2 = nibble >> 2 & 1, d3 = nibble >> 1 & 1, d4 = nibble & 1
    let p1 = d1 ^ d2 ^ d4, p2 = d1 ^ d3 ^ d4, p3 = d2 ^ d3 ^ d4
    // bit positions 1...7 = p1 p2 d1 p3 d2 d3 d4, then overall parity
    let w = [p1, p2, d1, p3, d2, d3, d4]
    var v: UInt8 = 0
    for bit in w { v = (v << 1) | bit }
    let overall = w.reduce(0, ^)
    return (v << 1) | overall
  }

  /// Returns (nibble, correctedBit)
  static func hammingDecode(_ code: UInt8) -> (UInt8, Bool) {
    var bits = [UInt8](repeating: 0, count: 8)      // index 0 = position 1 ... index 7 = overall parity
    for k in 0..<8 { bits[k] = code >> UInt8(7 - k) & 1 }
    let s1 = bits[0] ^ bits[2] ^ bits[4] ^ bits[6]
    let s2 = bits[1] ^ bits[2] ^ bits[5] ^ bits[6]
    let s4 = bits[3] ^ bits[4] ^ bits[5] ^ bits[6]
    let syndrome = Int(s1) | Int(s2) << 1 | Int(s4) << 2
    let overall = bits.reduce(0, ^)
    var corrected = false
    if syndrome != 0 && overall == 1 { bits[syndrome - 1] ^= 1; corrected = true }
    else if syndrome == 0 && overall == 1 { corrected = true }   // error in parity bit only
    let nib = bits[2] << 3 | bits[4] << 2 | bits[5] << 1 | bits[6]
    return (nib, corrected)
  }

  // MARK: Symbols

  /// Number of data symbols for a frame of `frameBytes` bytes.
  public static func dataSymbolCount(frameBytes n: Int, bitsPerSymbol b: Int) -> Int {
    let nibbles = (2 * n + 3) / 4 * 4
    return (nibbles * 8 + b - 1) / b
  }

  public static func encodeSymbols(frame: [UInt8], bitsPerSymbol b: Int) -> [Int] {
    var nibbles: [UInt8] = []
    for byte in frame { nibbles.append(byte >> 4); nibbles.append(byte & 0xF) }
    while nibbles.count % 4 != 0 { nibbles.append(0) }
    let codes = nibbles.map(hammingEncode)
    var bits: [UInt8] = []
    for g in stride(from: 0, to: codes.count, by: 4) {
      for j in 0..<8 { for c in 0..<4 { bits.append(codes[g + c] >> UInt8(7 - j) & 1) } }
    }
    while bits.count % b != 0 { bits.append(0) }
    var syms: [Int] = []
    for i in stride(from: 0, to: bits.count, by: b) {
      var v = 0
      for k in 0..<b { v = (v << 1) | Int(bits[i + k]) }
      syms.append(v)
    }
    return syms
  }

  /// Decodes as many complete 4-codeword groups (2 bytes each) as the symbols allow.
  public static func decodeSymbols(_ syms: [Int], bitsPerSymbol b: Int) -> (bytes: [UInt8], corrections: Int) {
    var bits: [UInt8] = []
    for s in syms { for k in stride(from: b - 1, through: 0, by: -1) { bits.append(UInt8((s >> k) & 1)) } }
    var bytes: [UInt8] = []
    var corrections = 0
    var g = 0
    while g + 32 <= bits.count {
      var codes = [UInt8](repeating: 0, count: 4)
      for j in 0..<8 { for c in 0..<4 { codes[c] = (codes[c] << 1) | bits[g + j * 4 + c] } }
      var nibs: [UInt8] = []
      for c in codes { let (n, fixed) = hammingDecode(c); nibs.append(n); if fixed { corrections += 1 } }
      bytes.append(nibs[0] << 4 | nibs[1]); bytes.append(nibs[2] << 4 | nibs[3])
      g += 32
    }
    return (bytes, corrections)
  }
}
