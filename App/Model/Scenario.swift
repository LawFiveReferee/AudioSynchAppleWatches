import SwiftUI

enum Scenario: String, CaseIterable, Identifiable {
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
