import SwiftUI

/// The values behind one timer sync, shown on both watches so they can be checked by hand.
///   elapsed now = et + (now - base)
/// where `base` is st (the sender's clock when its sound started; clocks assumed equal) or, when
/// calibrated, `arrivalMs` (the receiver's own clock when that sound arrived).
struct SyncInfo {
  var sent: Bool                  // true on the sending watch
  var stMs: Double                // sender's clock (Unix ms) at the start of the sound
  var etMs: Double?               // elapsed time of the main timer at st
  var arrivalMs: Double?          // receiver's clock when the sound arrived (receiver only)
  var calibrated = false          // receiver used its arrival time instead of st

  var baseMs: Double { calibrated ? (arrivalMs ?? stMs) : stMs }
  var differenceMs: Double? { arrivalMs.map { $0 - stMs } }
  func elapsedMs(nowMs: Double) -> Double? { etMs.map { $0 + (nowMs - baseMs) } }
}

/// Wall-clock-anchored match timer shared by sender and receiver.
/// All stored times are in THIS watch's clock (offset already applied on receive).
@Observable final class MatchTimer {
  var active = false
  var formatID = 0
  var settings = Law5Format.all[0].defaults
  var phase: Law5Phase = .pregame
  var periodStartMs: Double = 0
  var stoppageAccumMs: Double = 0
  var pausedAccumMs: Double = 0
  var stoppageStartMs: Double?
  var appliedOffsetMs: Double = 0
  var tableMode = false           // true when showing a free-form table instead of Law 5 settings
  var tableRows: [Law5Row] = []   // table rows; timer anchors are in THIS watch's clock
  var sync: SyncInfo?             // how this timer was synchronised (see SyncInfo)
  var received = false            // true when loaded from a received packet, false when sent from this watch

  struct Reading {
    var clockSeconds: Double       // main displayed clock
    var stoppageSeconds: Double    // total stoppage (completed + current)
    var inStoppage: Bool
    var targetSeconds: Double?     // nominal period length
  }

  func load(packet: Law5Packet, offsetMs: Double, received: Bool = true) {
    formatID = packet.formatID; settings = packet.settings
    self.received = received
    tableMode = false; tableRows = []; sync = nil
    appliedOffsetMs = offsetMs
    if let s = packet.state {
      phase = s.phase
      periodStartMs = Double(s.periodStartMs) + offsetMs
      stoppageAccumMs = Double(s.stoppageAccumMs); pausedAccumMs = Double(s.pausedAccumMs)
      stoppageStartMs = s.stoppageStartMs.map { Double($0) + offsetMs }
    } else {
      phase = .pregame; periodStartMs = 0; stoppageAccumMs = 0; pausedAccumMs = 0; stoppageStartMs = nil
    }
    active = true
  }

  /// Loads a free-form table. `rows` must already be in this watch's clock.
  func loadTable(rows: [Law5Row], offsetMs: Double, received: Bool) {
    tableMode = true; tableRows = Law5TablePacket.ordered(rows); sync = nil
    appliedOffsetMs = offsetMs; self.received = received
    phase = .pregame; periodStartMs = 0; stoppageAccumMs = 0; pausedAccumMs = 0; stoppageStartMs = nil
    active = true
  }

  /// Timer rows in order: the first is the main clock, the second the secondary one.
  var tableTimers: [(label: String, timer: Law5TimerValue)] {
    tableRows.compactMap { r in if case .timer(let t) = r.value { return (r.label, t) }; return nil }
  }
  var tableTexts: [(label: String, value: String)] {
    tableRows.compactMap { r in if case .text(let v) = r.value { return (r.label, v) }; return nil }
  }

  /// Restarts every timer in the table from zero, running, now.
  func resetTable(nowMs: Double) {
    tableRows = tableRows.map { r in
      guard case .timer(var t) = r.value else { return r }
      t.accumMs = 0; t.runStartMs = Int64(nowMs); t.running = true
      return Law5Row(label: r.label, value: .timer(t))
    }
  }

  func load(formatID: Int, settings: Law5Settings, state: Law5MatchState?) {
    let p = Law5Packet(counter: 0, formatID: formatID, settings: settings, state: state)
    load(packet: p, offsetMs: 0, received: false)
  }

  var targetSeconds: Double? {
    switch phase {
    case .firstHalf: return Double(settings.halfLengthMin * 60)
    case .secondHalf: return Double((settings.secondHalfOverrideMin ?? settings.halfLengthMin) * 60)
    case .halftime: return Double(settings.halftimeLengthMin * 60)
    case .extraTime: return Double(settings.extraTimeLengthMin * 60)
    default: return nil
    }
  }

  /// elapsed = now − period start. Paused-clock: frozen while stopped. Running-clock: stoppage is tallied on top.
  func reading(nowMs: Double) -> Reading {
    guard phase != .pregame && phase != .fullTime else {
      return Reading(clockSeconds: 0, stoppageSeconds: 0, inStoppage: false, targetSeconds: nil)
    }
    let elapsed = max(0, nowMs - periodStartMs)
    let current = stoppageStartMs.map { max(0, nowMs - $0) } ?? 0
    let clock = settings.stoppageMode == .pausedClock ? max(0, elapsed - pausedAccumMs - current) : elapsed
    return Reading(clockSeconds: clock / 1000, stoppageSeconds: (stoppageAccumMs + current) / 1000,
                   inStoppage: stoppageStartMs != nil, targetSeconds: targetSeconds)
  }

  /// Restarts the current period at 0:00 now and clears any stoppage.
  func reset(nowMs: Double) {
    guard phase != .pregame && phase != .fullTime else { return }
    periodStartMs = nowMs
    stoppageAccumMs = 0; pausedAccumMs = 0; stoppageStartMs = nil
  }

  /// Forgets the whole session so the app is ready for a brand new sync.
  func clear() {
    active = false; formatID = 0; settings = Law5Format.all[0].defaults
    phase = .pregame; periodStartMs = 0; stoppageAccumMs = 0; pausedAccumMs = 0
    stoppageStartMs = nil; appliedOffsetMs = 0; received = false
    tableMode = false; tableRows = []; sync = nil
  }

  func startStoppage(nowMs: Double) { if stoppageStartMs == nil { stoppageStartMs = nowMs } }
  func endStoppage(nowMs: Double) {
    guard let s = stoppageStartMs else { return }
    let d = max(0, nowMs - s)
    stoppageAccumMs += d
    if settings.stoppageMode == .pausedClock { pausedAccumMs += d }
    stoppageStartMs = nil
  }

  /// Current state as a payload struct (this watch's clock).
  func exportState() -> Law5MatchState? {
    guard active, phase != .pregame else { return nil }
    return Law5MatchState(phase: phase, periodStartMs: Int64(periodStartMs), stoppageAccumMs: Int(stoppageAccumMs),
                          stoppageStartMs: stoppageStartMs.map { Int64($0) }, pausedAccumMs: Int(pausedAccumMs))
  }
}

func formatClock(_ seconds: Double, tenths: Bool = true) -> String {
  let s = max(0, seconds)
  let whole = Int(s)
  let t = Int((s - Double(whole)) * 10)
  let base = String(format: "%d:%02d", whole / 60, whole % 60)
  return tenths ? base + ".\(t)" : base
}
