import SwiftUI

struct TimerView: View {
  @Binding var path: [Route]
  @Environment(MatchTimer.self) private var timer
  @Environment(Receiver.self) private var rx
  @Environment(Transmitter.self) private var tx
  @State private var confirmReset = false
  @State private var confirmNewSession = false

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
      let now = Clock.nowMs
      let r = timer.reading(nowMs: now)
      ScrollView {
        VStack(spacing: 6) {
          Text(timer.phase.label).font(.headline).foregroundStyle(.tint)
          Text(formatClock(r.clockSeconds))
            .font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
            .minimumScaleFactor(0.6).lineLimit(1)
          if let t = r.targetSeconds { Text("of \(formatClock(t, tenths: false))").font(.footnote).foregroundStyle(.secondary) }
          if r.inStoppage {
            Label("Stoppage", systemImage: "pause.circle.fill").foregroundStyle(.orange)
          }
          Text("Stoppage total \(formatClock(r.stoppageSeconds))").font(.footnote).monospacedDigit()
          Text(timer.settings.stoppageMode.label).font(.caption2).foregroundStyle(.secondary)
          if timer.appliedOffsetMs != 0 {
            Text(String(format: "offset applied %+.0f ms", timer.appliedOffsetMs)).font(.caption2).foregroundStyle(.secondary)
          }
          if timer.phase != .pregame && timer.phase != .fullTime {
            Button(r.inStoppage ? "End Stoppage" : "Start Stoppage",
                   systemImage: r.inStoppage ? "play.fill" : "pause.fill") {
              if r.inStoppage { timer.endStoppage(nowMs: Clock.nowMs) } else { timer.startStoppage(nowMs: Clock.nowMs) }
            }.tint(r.inStoppage ? .green : .orange)
            Button("Reset Timer", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
          }
          Button("New Session", systemImage: "xmark.bin", role: .destructive) { confirmNewSession = true }
        }
        .frame(maxWidth: .infinity)
      }
    }
    .navigationTitle("Timer")
    .confirmationDialog("Restart this period at 0:00?", isPresented: $confirmReset, titleVisibility: .visible) {
      Button("Reset Timer", role: .destructive) { timer.reset(nowMs: Clock.nowMs) }
      Button("Cancel", role: .cancel) {}
    }
    .confirmationDialog("End this session?", isPresented: $confirmNewSession, titleVisibility: .visible) {
      Button("Clear and Start New", role: .destructive) {
        tx.cancel(); rx.resetSession(); timer.clear(); path = []
      }
      Button("Cancel", role: .cancel) {}
    } message: { Text("Clears the timer and everything received. Settings and the log stay.") }
  }
}
