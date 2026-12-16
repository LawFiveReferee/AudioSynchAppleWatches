import SwiftUI

struct AcceptView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(MatchTimer.self) private var timer
  @Environment(Receiver.self) private var rx

  var body: some View {
    List {
      if let p = rx.lastPacket, let f = Law5Format.format(id: p.formatID) {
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
          Text(String(format: "Offset %+.0f ms (%@)", rx.lastRawOffsetMs ?? 0, settings.calibrationEnabled ? "applied" : "not applied"))
            .font(.footnote).monospacedDigit()
        }
        Section {
          Button("Accept", systemImage: "checkmark") {
            timer.load(packet: p, offsetMs: rx.appliedOffsetMs)
            path = [.timer]
          }.tint(.green)
          Button("Decline", systemImage: "xmark", role: .cancel) { path = [] }
        }
      } else { Text("Nothing received") }
    }
    .navigationTitle("Accept?")
  }
}
