import SwiftUI

struct AcceptView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(MatchTimer.self) private var timer
  @Environment(Receiver.self) private var rx

  var body: some View {
    List {
      Text("Accept?")
        .font(.headline).foregroundStyle(.tint)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 12)
        .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: -28, leading: 0, bottom: 0, trailing: 0))
        .accessibilityAddTraits(.isHeader)
      if let p = rx.lastPacket, let f = Law5Format.format(id: p.formatID) {
        buttons { timer.load(packet: p, offsetMs: rx.appliedOffsetMs) }
        law5Details(p, f)
      } else if let t = rx.lastTable {
        buttons { timer.loadTable(rows: t.rows(applyingOffset: rx.appliedOffsetMs), offsetMs: rx.appliedOffsetMs, received: true) }
        tableDetails(t)
      } else { Text("Nothing received") }
    }
    .navigationTitle("")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func buttons(accept: @escaping () -> Void) -> some View {
    Section {
      Button("Accept", systemImage: "checkmark") { accept(); path = [.timer] }.tint(.green)
      Button("Decline", systemImage: "xmark", role: .cancel) { path = [] }
    }
  }

  @ViewBuilder private func law5Details(_ p: Law5Packet, _ f: Law5Format) -> some View {
    Section("Format") { Text(f.name).font(.headline) }
    let diffs = p.settings.differences(from: f.defaults)
    Section("Changed settings") {
      if diffs.isEmpty { Text("None (format defaults)").foregroundStyle(.secondary) }
      ForEach(diffs, id: \.self) { Text($0).font(.footnote) }
    }
    Section("Match state") {
      if let s = p.state {
        Text(s.phase.label).font(.headline)
        Text("Stoppage: \(p.settings.stoppageMode.label)").font(.footnote)
        Text(s.stoppageStartMs != nil ? "In stoppage now" : "Not in stoppage").font(.footnote)
        Text("Stoppage so far \(formatClock(Double(s.stoppageAccumMs) / 1000))").font(.footnote).monospacedDigit()
      } else { Text("Pregame — no clock").foregroundStyle(.secondary) }
      offsetText
    }
  }

  @ViewBuilder private func tableDetails(_ t: Law5TablePacket) -> some View {
    Section("Table · \(t.rows.count) rows") {
      ForEach(Array(Law5TablePacket.ordered(t.rows).enumerated()), id: \.offset) { _, r in
        VStack(alignment: .leading, spacing: 0) {
          Text(r.label).font(.caption2).foregroundStyle(.secondary)
          Text(Self.describe(r.value)).font(.footnote)
        }
      }
      offsetText
    }
  }

  private var offsetText: some View {
    Text(String(format: "Offset %+.0f ms (%@)", rx.lastRawOffsetMs ?? 0, settings.calibrationEnabled ? "applied" : "not applied"))
      .font(.footnote).monospacedDigit()
  }

  static func describe(_ v: Law5RowValue) -> String {
    switch v {
    case .text(let s): return s.isEmpty ? "—" : s
    case .timer(let t):
      let len = t.lengthSec > 0 ? formatClock(Double(t.lengthSec), tenths: false) : "no length"
      return (t.countDown ? "Count-down from " : "Count-up, ") + len
    }
  }
}
