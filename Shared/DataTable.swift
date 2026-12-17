import Foundation

/// One row the user types into a table on the iPhone: a label and either a text value or a timer.
struct TableRow: Identifiable, Codable, Equatable, Hashable {
  enum Kind: String, Codable, CaseIterable, Identifiable {
    case text = "Text", countUp = "Count-up timer", countDown = "Count-down timer"
    var id: String { rawValue }
    var isTimer: Bool { self != .text }
  }
  var id = UUID()
  var label: String = ""
  var kind: Kind = .text
  var value: String = ""          // text rows
  var lengthMin: Int = 0          // timer rows: nominal length in minutes (0 = none; required for a count-down)

  var isBlank: Bool { label.trimmingCharacters(in: .whitespaces).isEmpty && (kind.isTimer || value.trimmingCharacters(in: .whitespaces).isEmpty) }
}

/// A two-column table (label, value) that the Send screen can transmit.
struct DataTable: Identifiable, Codable, Equatable {
  var id = UUID()
  var name: String
  var rows: [TableRow] = []
  var isBuiltIn = false
  /// The built-in Law 5 table uses the compact Law 5 settings and match-state encoding instead of free-form rows.
  var isLaw5 = false

  static let law5ID = UUID(uuidString: "5A1A0000-0000-4000-8000-000000000005")!
  static let demoID = UUID(uuidString: "5A1A0000-0000-4000-8000-0000000000D3")!

  static let law5 = DataTable(id: law5ID, name: "Law 5 Referee (default)", rows: [], isBuiltIn: true, isLaw5: true)

  /// Shows the variety of data a table can carry: two timers, then text of several kinds.
  static let demo = DataTable(id: demoID, name: "Demo: variety of data", rows: [
    TableRow(label: "Clock", kind: .countDown, lengthMin: 20),
    TableRow(label: "Since goal", kind: .countUp),
    TableRow(label: "Home", value: "Eagles"),
    TableRow(label: "Away", value: "Hawks"),
    TableRow(label: "Score", value: "2-1"),
    TableRow(label: "Field", value: "North 3"),
    TableRow(label: "Referee", value: "R. Smith"),
    TableRow(label: "Weather", value: "Sunny 82°F"),
  ], isBuiltIn: true)

  static let builtIns = [law5, demo]

  /// Rows ready to transmit. Timers start running at `nowMs` (this watch's clock) when sent.
  func resolve(nowMs: Double) -> [Law5Row] {
    rows.filter { !$0.isBlank }.map { r in
      let label = r.label.trimmingCharacters(in: .whitespaces)
      switch r.kind {
      case .text: return Law5Row(label: label, value: .text(r.value.trimmingCharacters(in: .whitespaces)))
      case .countUp, .countDown:
        return Law5Row(label: label, value: .timer(Law5TimerValue(
          countDown: r.kind == .countDown, lengthSec: max(0, r.lengthMin) * 60, running: true, accumMs: 0, runStartMs: Int64(nowMs))))
      }
    }
  }

  struct Estimate {
    var payloadBytes: Int
    var secondsPerCopy: Double
    var tooLarge: Bool
    var tooManyRows: Bool
  }

  /// Size and on-air time per copy at the given modem settings.
  func estimate(config: Law5ModemConfig = Law5ModemConfig()) -> Estimate {
    let r = resolve(nowMs: 0)
    let bytes = Law5TablePacket(counter: 0, rows: r).serialize().count
    let air = config.airtimeSeconds(forFrameBytes: bytes + 3) + (config.r2Style ? 0.24 : 0)
    return Estimate(payloadBytes: bytes, secondsPerCopy: air,
                    tooLarge: bytes > Law5Framing.maxPayload, tooManyRows: r.count > Law5TablePacket.maxRows)
  }
}
