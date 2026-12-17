import SwiftUI

struct LogView: View {
  @Environment(AttemptLog.self) private var log
  @Environment(AppSettings.self) private var settings

  var body: some View {
    List {
      Section {
        ShareLink(item: log.text) { Label("Share / Copy Summary", systemImage: "square.and.arrow.up") }
        Button("Clear", systemImage: "trash", role: .destructive) { log.clear() }
      } footer: { Text("watchOS has no clipboard; share to Messages, Mail or Notes to copy.") }
      Text("Calibration: \(settings.calibrationEnabled ? "ON" : "OFF")").font(.footnote)
      ForEach(log.entries) { e in
        VStack(alignment: .leading, spacing: 2) {
          Text("\(e.kind) · \(e.date.formatted(date: .omitted, time: .standard))").font(.footnote).bold()
          Text("\(e.bytes > 0 ? "\(e.bytes) bytes" : "")\(e.checksumOK.map { $0 ? " · CRC OK" : " · CRC FAIL" } ?? "")")
          if let d = e.decodeMs { Text(String(format: "Decode %.0f ms", d)) }
          if let a = e.airtimeSec { Text(String(format: "Airtime %.1f s", a)) }
          if let q = e.qualityPct, let s = e.snrDb { Text(String(format: "Quality %.0f%% · SNR %.1f dB", q, s)) }
          if let c = e.corrections { Text("FEC fixes: \(c)") }
          if let b = e.offsetBeforeMs { Text(String(format: "Offset before %+.0f ms", b)) }
          if let a = e.offsetAfterMs { Text(String(format: "After calibration %+.0f ms", a)) }
          if let j = e.jitterMs { Text(String(format: "Δ vs last %+.0f ms", j)) }
          if !e.note.isEmpty { Text(e.note).foregroundStyle(.secondary) }
        }.font(.caption2).monospacedDigit()
      }
    }
    .navigationTitle("Log")
  }
}
