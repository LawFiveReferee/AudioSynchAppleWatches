import SwiftUI

struct LogEntry: Identifiable, Codable {
  var id = UUID()
  var date = Date()
  var kind: String                // "Send" / "Receive"
  var bytes: Int
  var decodeMs: Double?
  var airtimeSec: Double?
  var checksumOK: Bool?
  var qualityPct: Double?
  var snrDb: Double?
  var corrections: Int?
  var offsetBeforeMs: Double?     // raw clock offset (receiver − sender)
  var offsetAfterMs: Double?      // residual after applying calibration
  var jitterMs: Double?           // raw offset change vs previous message
  var note: String = ""

  var summary: String {
    var p = ["\(date.formatted(date: .omitted, time: .standard)) \(kind) \(bytes)B"]
    if let c = checksumOK { p.append("CRC \(c ? "OK" : "FAIL")") }
    if let d = decodeMs { p.append(String(format: "dec %.0fms", d)) }
    if let a = airtimeSec { p.append(String(format: "air %.1fs", a)) }
    if let q = qualityPct { p.append(String(format: "Q %.0f%%", q)) }
    if let s = snrDb { p.append(String(format: "SNR %.1fdB", s)) }
    if let c = corrections { p.append("FEC \(c)") }
    if let o = offsetBeforeMs { p.append(String(format: "off %.0fms", o)) }
    if let o = offsetAfterMs { p.append(String(format: "→ %.0fms", o)) }
    if let j = jitterMs { p.append(String(format: "jit %.0fms", j)) }
    if !note.isEmpty { p.append(note) }
    return p.joined(separator: " · ")
  }
}

@Observable final class AttemptLog {
  var entries: [LogEntry] = []
  init() {
    if let d = UserDefaults.standard.data(forKey: "attemptLog"),
       let e = try? JSONDecoder().decode([LogEntry].self, from: d) { entries = e }
  }
  func add(_ e: LogEntry) {
    entries.insert(e, at: 0)
    if entries.count > 40 { entries = Array(entries.prefix(40)) }
    if let d = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(d, forKey: "attemptLog") }
  }
  func clear() { entries = []; UserDefaults.standard.removeObject(forKey: "attemptLog") }
  var text: String {
    "AudioSynch Apple Watches log (\(entries.count))\n" + entries.map(\.summary).joined(separator: "\n")
  }
}
