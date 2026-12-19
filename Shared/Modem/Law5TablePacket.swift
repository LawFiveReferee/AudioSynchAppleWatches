// Law5TablePacket.swift
// Self-contained: no UI dependencies. A free-form two-column table (label, value) sent as one packet.
//
// Payload layout (big-endian), before framing:
//   0  version        UInt8   (2, same protocol version as Law5Packet)
//   1  counter        UInt8
//   2  flags          UInt8   bit2 = table packet (bit1 = ACK is never set here)
//   3  copy           UInt8   high nibble = copy index, low nibble = copy count
//   4  senderClockMs  UInt48  sender's Unix clock (ms) at the start of this copy's preamble
//   10 rowCount       UInt8
//   rows, in order:
//     type UInt8 (0 = text, 1 = timer), labelLen UInt8, label UTF-8
//     text : valueLen UInt8, value UTF-8
//     timer: flags UInt8 (bit0 = counts down, bit1 = running), lengthSec UInt16,
//            elapsedMs UInt32 = the timer's elapsed time at senderClockMs (et); a running timer keeps running

import Foundation

public struct Law5TimerValue: Equatable {
  public var countDown: Bool
  public var lengthSec: Int          // nominal length, 0 = none
  public var running: Bool
  public var accumMs: Int            // elapsed before `runStartMs` (the frozen elapsed time when not running)
  public var runStartMs: Int64       // Unix ms the current run began (only meaningful when running)

  public init(countDown: Bool, lengthSec: Int, running: Bool = true, accumMs: Int = 0, runStartMs: Int64 = 0) {
    self.countDown = countDown; self.lengthSec = lengthSec; self.running = running
    self.accumMs = accumMs; self.runStartMs = runStartMs
  }

  public func elapsedMs(nowMs: Double) -> Double {
    Double(accumMs) + (running ? max(0, nowMs - Double(runStartMs)) : 0)
  }

  /// Seconds to display: elapsed for a count-up, remaining for a count-down (never below 0).
  public func displaySeconds(nowMs: Double) -> Double {
    let e = elapsedMs(nowMs: nowMs) / 1000
    return countDown ? max(0, Double(lengthSec) - e) : e
  }

  public func isExpired(nowMs: Double) -> Bool {
    countDown && lengthSec > 0 && elapsedMs(nowMs: nowMs) >= Double(lengthSec) * 1000
  }
}

public enum Law5RowValue: Equatable {
  case text(String)
  case timer(Law5TimerValue)
}

public struct Law5Row: Equatable {
  public var label: String
  public var value: Law5RowValue
  public init(label: String, value: Law5RowValue) { self.label = label; self.value = value }
  public var isTimer: Bool { if case .timer = value { return true }; return false }
}

public struct Law5TablePacket: Equatable {
  public var counter: UInt8
  public var rows: [Law5Row]
  public var senderClockMs: Int64 = 0
  public var copyIndex: UInt8 = 0
  public var copyCount: UInt8 = 1

  public init(counter: UInt8, rows: [Law5Row]) { self.counter = counter; self.rows = rows }

  public static let maxRows = 40
  public static let headerBytes = 11

  /// Rows in transmission order: timers first (in their given order), then the rest.
  public static func ordered(_ rows: [Law5Row]) -> [Law5Row] {
    rows.filter(\.isTimer) + rows.filter { !$0.isTimer }
  }

  public static func isTable(_ payload: [UInt8]) -> Bool { payload.count >= 3 && payload[2] & 4 != 0 && payload[2] & 2 == 0 }

  /// Longest prefix of `s` that fits in `max` UTF-8 bytes without splitting a character.
  static func utf8(_ s: String, max: Int) -> [UInt8] {
    var out: [UInt8] = []
    for ch in s {
      let b = Array(String(ch).utf8)
      if out.count + b.count > max { break }
      out += b
    }
    return out
  }

  public func serialize() -> [UInt8] {
    var b: [UInt8] = [Law5Packet.currentVersion, counter, 4, (copyIndex << 4) | (copyCount & 0xF)]
    Self.put(&b, UInt64(max(0, senderClockMs)), bytes: 6)
    let rows = Self.ordered(self.rows).prefix(Self.maxRows)
    b.append(UInt8(rows.count))
    for r in rows {
      let label = Self.utf8(r.label, max: 255)
      switch r.value {
      case .text(let v):
        let val = Self.utf8(v, max: 255)
        b.append(0); b.append(UInt8(label.count)); b += label
        b.append(UInt8(val.count)); b += val
      case .timer(let t):
        b.append(1); b.append(UInt8(label.count)); b += label
        b.append((t.countDown ? 1 : 0) | (t.running ? 2 : 0))
        Self.put(&b, UInt64(max(0, min(65535, t.lengthSec))), bytes: 2)
        // Elapsed time at the sender's clock reading for this copy (et), not a start time.
        let elapsed = Int64(t.accumMs) + (t.running ? max(0, max(0, senderClockMs) - t.runStartMs) : 0)
        Self.put(&b, UInt64(max(0, min(0x7FFF_FFFF, elapsed))), bytes: 4)
      }
    }
    return b
  }

  public init?(payload p: [UInt8]) {
    var i = 0
    func byte() -> UInt8? { guard i < p.count else { return nil }; defer { i += 1 }; return p[i] }
    func uint(_ n: Int) -> UInt64? {
      guard i + n <= p.count else { return nil }
      var v: UInt64 = 0
      for k in 0..<n { v = (v << 8) | UInt64(p[i + k]) }
      i += n; return v
    }
    func string() -> String? {
      guard let n = byte(), i + Int(n) <= p.count else { return nil }
      defer { i += Int(n) }
      return String(decoding: p[i..<(i + Int(n))], as: UTF8.self)
    }
    guard let ver = byte(), ver == Law5Packet.currentVersion, let cnt = byte(), let flags = byte(),
          flags & 4 != 0, flags & 2 == 0, let copy = byte(), let clock = uint(6), let count = byte() else { return nil }
    var out: [Law5Row] = []
    for _ in 0..<Int(count) {
      guard let type = byte(), let label = string() else { return nil }
      switch type {
      case 0:
        guard let v = string() else { return nil }
        out.append(Law5Row(label: label, value: .text(v)))
      case 1:
        guard let f = byte(), let len = uint(2), let el = uint(4) else { return nil }
        // Elapsed `el` at the sender's reading `clock`: running timers are "accum = el, running since clock".
        let running = f & 2 != 0
        out.append(Law5Row(label: label, value: .timer(Law5TimerValue(
          countDown: f & 1 != 0, lengthSec: Int(len), running: running, accumMs: Int(clamping: min(el, 0x7FFF_FFFF)),
          runStartMs: running ? Int64(clock) : 0))))
      default: return nil
      }
    }
    counter = cnt; rows = out; senderClockMs = Int64(clock)
    copyIndex = copy >> 4; copyCount = max(1, copy & 0xF)
  }

  /// Rows with running-timer anchors moved from the sender's clock to the receiver's (`offsetMs` = receiver − sender).
  public func rows(applyingOffset offsetMs: Double) -> [Law5Row] {
    rows.map { r in
      guard case .timer(var t) = r.value, t.running else { return r }
      t.runStartMs += Int64(offsetMs.rounded())
      return Law5Row(label: r.label, value: .timer(t))
    }
  }

  private static func put(_ b: inout [UInt8], _ v: UInt64, bytes n: Int) {
    for k in stride(from: n - 1, through: 0, by: -1) { b.append(UInt8((v >> UInt64(8 * k)) & 0xFF)) }
  }
}
