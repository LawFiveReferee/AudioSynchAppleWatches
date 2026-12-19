// Law5Packet.swift
// Self-contained: no UI dependencies. Compact binary payload for the Law 5 audio sync modem.
//
// Payload layout (big-endian), `payload` excludes the length byte and CRC that the framing adds:
//   0  version           UInt8   (3)
//   1  counter           UInt8   (message counter, wraps)
//   2  flags             UInt8   bit0 = match state present, bit1 = ACK (see Law5Ack), bit2 = table, bit3 = final ACK, bit4 = error ACK
//   3  copy              UInt8   high nibble = copy index, low nibble = copy count
//   4  formatID          UInt8   index into Law5Format.all
//   5  changedMask       UInt8   bit n set => settings field n differs from the format default and follows
//        bit0 halfLengthMin(1) bit1 extraTimeLengthMin(1) bit2 halftimeLengthMin(1) bit3 breakType(1)
//        bit4 breakIntervalMin(1) bit5 stoppageMode(1) bit6 secondHalfOverrideMin(1) bit7 mustEndByMinutes(2)
//   .. delta values in bit order
//   .. senderClockMs     UInt48  sender's Unix clock (ms) at the START OF THE PREAMBLE of this very copy
//   if state present (times are ELAPSED at `senderClockMs`, so nothing depends on how long sending takes):
//      phase UInt8 (bit7 = in stoppage), periodElapsedMs UInt32 (et), stoppageAccumMs UInt24,
//      stoppageElapsedMs UInt32 (only when in stoppage), pausedAccumMs UInt24
//   A receiver rebuilds each start time as (base - elapsed), where base is the sender's clock reading
//   (clocks assumed equal) or the receiver's own clock reading when the sound arrived (calibrated).
//
// Typical size with state: ~35-45 bytes before framing (+1 length byte, +2 CRC-16).

import Foundation

public enum Law5CRC {
  /// CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF).
  public static func crc16(_ bytes: [UInt8]) -> UInt16 {
    var crc: UInt16 = 0xFFFF
    for b in bytes {
      crc ^= UInt16(b) << 8
      for _ in 0..<8 { crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1 }
    }
    return crc
  }
}

public enum Law5Phase: UInt8, CaseIterable, Codable {
  case pregame = 0, firstHalf, halftime, secondHalf, extraTime, fullTime
  public var label: String {
    switch self {
    case .pregame: return "Pregame"
    case .firstHalf: return "1st Half"
    case .halftime: return "Halftime"
    case .secondHalf: return "2nd Half"
    case .extraTime: return "Extra Time"
    case .fullTime: return "Full Time"
    }
  }
}

public enum Law5BreakType: UInt8, CaseIterable, Codable {
  case none = 0, hydration, cooling
  public var label: String {
    switch self { case .none: return "None"; case .hydration: return "Hydration"; case .cooling: return "Cooling" }
  }
}

public enum Law5StoppageMode: UInt8, CaseIterable, Codable {
  case runningClock = 0, pausedClock
  public var label: String { self == .runningClock ? "Running clock" : "Paused clock" }
}

public struct Law5Settings: Equatable, Codable {
  public var halfLengthMin: Int
  public var extraTimeLengthMin: Int
  public var halftimeLengthMin: Int
  public var breakType: Law5BreakType
  public var breakIntervalMin: Int
  public var stoppageMode: Law5StoppageMode
  public var secondHalfOverrideMin: Int?   // nil = same as first half
  public var mustEndByMinutes: Int?        // minutes after local midnight, nil = none

  public init(halfLengthMin: Int, extraTimeLengthMin: Int, halftimeLengthMin: Int,
              breakType: Law5BreakType = .none, breakIntervalMin: Int = 0,
              stoppageMode: Law5StoppageMode = .runningClock,
              secondHalfOverrideMin: Int? = nil, mustEndByMinutes: Int? = nil) {
    self.halfLengthMin = halfLengthMin; self.extraTimeLengthMin = extraTimeLengthMin
    self.halftimeLengthMin = halftimeLengthMin; self.breakType = breakType
    self.breakIntervalMin = breakIntervalMin; self.stoppageMode = stoppageMode
    self.secondHalfOverrideMin = secondHalfOverrideMin; self.mustEndByMinutes = mustEndByMinutes
  }

  /// Every setting as (label, value) rows, for display on the timer screens.
  public var summaryRows: [(label: String, value: String)] {
    [
      ("Half length", "\(halfLengthMin) min"),
      ("2nd half", secondHalfOverrideMin.map { "\($0) min" } ?? "same as 1st"),
      ("Halftime", "\(halftimeLengthMin) min"),
      ("Extra time", "\(extraTimeLengthMin) min"),
      ("Break", breakType.label),
      ("Break every", breakType == .none ? "—" : "\(breakIntervalMin) min"),
      ("Stoppage", stoppageMode.label),
      ("Must end by", mustEndByMinutes.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } ?? "—"),
    ]
  }

  /// Human-readable list of fields that differ from `base`.
  public func differences(from base: Law5Settings) -> [String] {
    var out: [String] = []
    if halfLengthMin != base.halfLengthMin { out.append("Half length \(halfLengthMin) min") }
    if extraTimeLengthMin != base.extraTimeLengthMin { out.append("Extra time \(extraTimeLengthMin) min") }
    if halftimeLengthMin != base.halftimeLengthMin { out.append("Halftime \(halftimeLengthMin) min") }
    if breakType != base.breakType { out.append("Break \(breakType.label)") }
    if breakIntervalMin != base.breakIntervalMin { out.append("Break every \(breakIntervalMin) min") }
    if stoppageMode != base.stoppageMode { out.append("Stoppage: \(stoppageMode.label)") }
    if secondHalfOverrideMin != base.secondHalfOverrideMin {
      out.append(secondHalfOverrideMin.map { "2nd half \($0) min" } ?? "2nd half = 1st half")
    }
    if mustEndByMinutes != base.mustEndByMinutes {
      out.append(mustEndByMinutes.map { String(format: "Must end by %02d:%02d", $0 / 60, $0 % 60) } ?? "No must-end time")
    }
    return out
  }
}

/// Built-in format list. PLACEHOLDER values: align with the real GameConfiguration when available.
public struct Law5Format: Identifiable, Equatable {
  public let id: Int
  public let name: String
  public let defaults: Law5Settings

  public static let all: [Law5Format] = [
    Law5Format(id: 0, name: "Adult 90", defaults: Law5Settings(halfLengthMin: 45, extraTimeLengthMin: 15, halftimeLengthMin: 15)),
    Law5Format(id: 1, name: "U17–U19 90", defaults: Law5Settings(halfLengthMin: 45, extraTimeLengthMin: 10, halftimeLengthMin: 15)),
    Law5Format(id: 2, name: "U15–U16 80", defaults: Law5Settings(halfLengthMin: 40, extraTimeLengthMin: 10, halftimeLengthMin: 10)),
    Law5Format(id: 3, name: "U13–U14 70", defaults: Law5Settings(halfLengthMin: 35, extraTimeLengthMin: 10, halftimeLengthMin: 10)),
    Law5Format(id: 4, name: "U11–U12 60", defaults: Law5Settings(halfLengthMin: 30, extraTimeLengthMin: 5, halftimeLengthMin: 10)),
    Law5Format(id: 5, name: "U9–U10 50", defaults: Law5Settings(halfLengthMin: 25, extraTimeLengthMin: 5, halftimeLengthMin: 5)),
    Law5Format(id: 6, name: "Hot-weather 90", defaults: Law5Settings(halfLengthMin: 45, extraTimeLengthMin: 15, halftimeLengthMin: 15, breakType: .hydration, breakIntervalMin: 22)),
  ]
  public static func format(id: Int) -> Law5Format? { all.first { $0.id == id } }
}

public struct Law5MatchState: Equatable, Codable {
  public var phase: Law5Phase
  public var periodStartMs: Int64          // Unix ms, in the SENDER's clock
  public var stoppageAccumMs: Int          // completed stoppage time this period
  public var stoppageStartMs: Int64?       // Unix ms when current stoppage began, nil = none
  public var pausedAccumMs: Int            // clock time frozen so far (paused-clock mode)
  public init(phase: Law5Phase, periodStartMs: Int64, stoppageAccumMs: Int = 0,
              stoppageStartMs: Int64? = nil, pausedAccumMs: Int = 0) {
    self.phase = phase; self.periodStartMs = periodStartMs; self.stoppageAccumMs = stoppageAccumMs
    self.stoppageStartMs = stoppageStartMs; self.pausedAccumMs = pausedAccumMs
  }
}

public struct Law5Packet: Equatable {
  public static let currentVersion: UInt8 = 3

  public var version: UInt8 = Law5Packet.currentVersion
  public var counter: UInt8
  public var formatID: Int
  public var settings: Law5Settings
  public var senderClockMs: Int64 = 0       // stamped by the encoder per copy
  public var state: Law5MatchState?
  public var copyIndex: UInt8 = 0           // which repeat of the burst this is (set per copy)
  public var copyCount: UInt8 = 1           // total repeats in the burst

  public init(counter: UInt8, formatID: Int, settings: Law5Settings, state: Law5MatchState?) {
    self.counter = counter; self.formatID = formatID; self.settings = settings; self.state = state
  }

  // MARK: Serialize

  public func serialize() -> [UInt8] {
    var b: [UInt8] = [version, counter, state == nil ? 0 : 1, (copyIndex << 4) | (copyCount & 0xF), UInt8(truncatingIfNeeded: formatID)]
    let base = Law5Format.format(id: formatID)?.defaults ?? settings
    var mask: UInt8 = 0
    var delta: [UInt8] = []
    if settings.halfLengthMin != base.halfLengthMin { mask |= 1 << 0; delta.append(UInt8(clamping: settings.halfLengthMin)) }
    if settings.extraTimeLengthMin != base.extraTimeLengthMin { mask |= 1 << 1; delta.append(UInt8(clamping: settings.extraTimeLengthMin)) }
    if settings.halftimeLengthMin != base.halftimeLengthMin { mask |= 1 << 2; delta.append(UInt8(clamping: settings.halftimeLengthMin)) }
    if settings.breakType != base.breakType { mask |= 1 << 3; delta.append(settings.breakType.rawValue) }
    if settings.breakIntervalMin != base.breakIntervalMin { mask |= 1 << 4; delta.append(UInt8(clamping: settings.breakIntervalMin)) }
    if settings.stoppageMode != base.stoppageMode { mask |= 1 << 5; delta.append(settings.stoppageMode.rawValue) }
    if settings.secondHalfOverrideMin != base.secondHalfOverrideMin {
      mask |= 1 << 6; delta.append(UInt8(clamping: settings.secondHalfOverrideMin ?? 0))
    }
    if settings.mustEndByMinutes != base.mustEndByMinutes {
      mask |= 1 << 7
      let v = UInt16(clamping: settings.mustEndByMinutes ?? 0xFFFF)
      delta.append(UInt8(v >> 8)); delta.append(UInt8(v & 0xFF))
    }
    b.append(mask); b += delta
    Self.put(&b, UInt64(max(0, senderClockMs)), bytes: 6)
    if let s = state {
      let st = max(0, senderClockMs)
      b.append(s.phase.rawValue | (s.stoppageStartMs != nil ? 0x80 : 0))
      Self.put(&b, UInt64(min(0xFFFF_FFFF, max(0, st - s.periodStartMs))), bytes: 4)          // et
      Self.put(&b, UInt64(max(0, s.stoppageAccumMs)), bytes: 3)
      if let ss = s.stoppageStartMs { Self.put(&b, UInt64(min(0xFFFF_FFFF, max(0, st - ss))), bytes: 4) }
      Self.put(&b, UInt64(max(0, s.pausedAccumMs)), bytes: 3)
    }
    return b
  }

  // MARK: Parse

  public init?(payload p: [UInt8]) {
    var i = 0
    func byte() -> UInt8? { guard i < p.count else { return nil }; defer { i += 1 }; return p[i] }
    func uint(_ n: Int) -> UInt64? {
      guard i + n <= p.count else { return nil }
      var v: UInt64 = 0
      for k in 0..<n { v = (v << 8) | UInt64(p[i + k]) }
      i += n; return v
    }
    guard let ver = byte(), ver == Law5Packet.currentVersion,
          let cnt = byte(), let flags = byte(), flags & 2 == 0, flags & 4 == 0, let copy = byte(), let fid = byte(), let mask = byte(),
          let format = Law5Format.format(id: Int(fid)) else { return nil }
    var s = format.defaults
    if mask & 1 != 0 { guard let v = byte() else { return nil }; s.halfLengthMin = Int(v) }
    if mask & 2 != 0 { guard let v = byte() else { return nil }; s.extraTimeLengthMin = Int(v) }
    if mask & 4 != 0 { guard let v = byte() else { return nil }; s.halftimeLengthMin = Int(v) }
    if mask & 8 != 0 { guard let v = byte(), let t = Law5BreakType(rawValue: v) else { return nil }; s.breakType = t }
    if mask & 16 != 0 { guard let v = byte() else { return nil }; s.breakIntervalMin = Int(v) }
    if mask & 32 != 0 { guard let v = byte(), let m = Law5StoppageMode(rawValue: v) else { return nil }; s.stoppageMode = m }
    if mask & 64 != 0 { guard let v = byte() else { return nil }; s.secondHalfOverrideMin = v == 0 ? nil : Int(v) }
    if mask & 128 != 0 { guard let v = uint(2) else { return nil }; s.mustEndByMinutes = v == 0xFFFF ? nil : Int(v) }
    guard let clock = uint(6) else { return nil }
    var st: Law5MatchState?
    if flags & 1 != 0 {
      guard let ph = byte(), let phase = Law5Phase(rawValue: ph & 0x7F), let et = uint(4), let sa = uint(3) else { return nil }
      var stoppageElapsed: UInt64?
      if ph & 0x80 != 0 { guard let se = uint(4) else { return nil }; stoppageElapsed = se }
      guard let pa = uint(3) else { return nil }
      // Start times in the SENDER's clock: its reading at the start of the sound minus the elapsed time.
      st = Law5MatchState(phase: phase, periodStartMs: Int64(clock) - Int64(et), stoppageAccumMs: Int(sa),
                          stoppageStartMs: stoppageElapsed.map { Int64(clock) - Int64($0) }, pausedAccumMs: Int(pa))
    }
    self.version = ver; self.counter = cnt; self.formatID = Int(fid); self.settings = s
    self.senderClockMs = Int64(clock); self.state = st
    self.copyIndex = copy >> 4; self.copyCount = max(1, copy & 0xF)
  }

  /// True if the payload is an acknowledgement rather than match data.
  public static func isAck(_ payload: [UInt8]) -> Bool { payload.count >= 3 && payload[2] & 2 != 0 }

  private static func put(_ b: inout [UInt8], _ v: UInt64, bytes n: Int) {
    for k in stride(from: n - 1, through: 0, by: -1) { b.append(UInt8((v >> UInt64(8 * k)) & 0xFF)) }
  }
}

/// Receiver -> sender confirmation: echoes the message counter and the CRC-16 of the frame it decoded.
/// The sender then answers with the same echo marked `isFinal` (flag bit 3), which tells the receiver
/// that the sender heard its confirmation, completing a three-way handshake. `isError` (flag bit 4) is a
/// negative acknowledgement: the receiver saw a message arrive but its checksum failed (counter and echo are 0).
public struct Law5Ack: Equatable {
  public var counter: UInt8
  public var crcEcho: UInt16
  public var isFinal = false
  public var isError = false
  public init(counter: UInt8, crcEcho: UInt16, isFinal: Bool = false, isError: Bool = false) {
    self.counter = counter; self.crcEcho = crcEcho; self.isFinal = isFinal; self.isError = isError
  }
  public func serialize() -> [UInt8] {
    [Law5Packet.currentVersion, counter, 2 | (isFinal ? 8 : 0) | (isError ? 16 : 0), UInt8(crcEcho >> 8), UInt8(crcEcho & 0xFF)]
  }
  public init?(payload p: [UInt8]) {
    guard p.count >= 5, p[0] == Law5Packet.currentVersion, p[2] & 2 != 0 else { return nil }
    counter = p[1]; crcEcho = (UInt16(p[3]) << 8) | UInt16(p[4]); isFinal = p[2] & 8 != 0; isError = p[2] & 16 != 0
  }
}
