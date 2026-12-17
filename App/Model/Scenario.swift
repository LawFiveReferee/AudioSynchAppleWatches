import SwiftUI

enum Scenario: String, CaseIterable, Identifiable {
  case full = "Full data set (max)"
  case pregame = "Pregame format only"
  case firstHalf = "In progress — 1st half"
  case stoppage = "In a stoppage"
  case halftime = "Halftime"
  case extraTime = "Extra time"
  case live = "Current timer (live)"
  var id: String { rawValue }

  /// Builds the sender-side state anchored on this watch's clock.
  func build(formatID: Int, settings: Law5Settings, timer: MatchTimer, nowMs: Double) -> (Law5Settings, Law5MatchState?) {
    let now = Int64(nowMs)
    switch self {
    case .full:
      // Every settings field differs from the format default and every state field is populated,
      // so the payload is at its maximum size.
      let base = Law5Format.format(id: formatID)?.defaults ?? settings
      var s = base
      s.halfLengthMin = base.halfLengthMin + 5
      s.extraTimeLengthMin = base.extraTimeLengthMin + 5
      s.halftimeLengthMin = base.halftimeLengthMin + 5
      s.breakType = Law5BreakType(rawValue: (base.breakType.rawValue + 1) % 3) ?? .hydration
      s.breakIntervalMin = base.breakIntervalMin + 7
      s.stoppageMode = base.stoppageMode == .runningClock ? .pausedClock : .runningClock
      s.secondHalfOverrideMin = base.halfLengthMin + 3
      s.mustEndByMinutes = 21 * 60 + 30
      return (s, Law5MatchState(phase: .secondHalf, periodStartMs: now - 12 * 60_000 - 34_500,
                                stoppageAccumMs: 95_000, stoppageStartMs: now - 18_000, pausedAccumMs: 95_000))
    case .pregame: return (settings, nil)
    case .firstHalf:
      return (settings, Law5MatchState(phase: .firstHalf, periodStartMs: now - 17 * 60_000 - 42_300))
    case .stoppage:
      let paused = settings.stoppageMode == .pausedClock
      return (settings, Law5MatchState(phase: .firstHalf, periodStartMs: now - 31 * 60_000 - 10_000,
                                       stoppageAccumMs: 40_000, stoppageStartMs: now - 25_000,
                                       pausedAccumMs: paused ? 40_000 : 0))
    case .halftime:
      return (settings, Law5MatchState(phase: .halftime, periodStartMs: now - 3 * 60_000 - 20_000))
    case .extraTime:
      return (settings, Law5MatchState(phase: .extraTime, periodStartMs: now - 4 * 60_000 - 5_000))
    case .live:
      return (timer.settings, timer.exportState())
    }
  }
}
