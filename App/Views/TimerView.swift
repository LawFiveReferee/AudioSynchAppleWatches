import SwiftUI

struct TimerView: View {
  @Binding var path: [Route]
  @Environment(MatchTimer.self) private var timer
  @Environment(Receiver.self) private var rx
  @Environment(Transmitter.self) private var tx
  @State private var confirmReset = false
  @State private var confirmNewSession = false

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(spacing: 4) {
          Text(timer.phase.label).font(.headline).foregroundStyle(.tint)
          TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let r = timer.reading(nowMs: Clock.nowMs)
            VStack(spacing: 2) {
              if r.inStoppage { Label("Stoppage", systemImage: "pause.circle.fill").foregroundStyle(.orange) }
              Text("Stoppage total \(formatClock(r.stoppageSeconds))").font(.footnote).monospacedDigit()
            }
          }
          Text(timer.settings.stoppageMode.label).font(.caption2).foregroundStyle(.secondary)
          if timer.appliedOffsetMs != 0 {
            Text(String(format: "offset applied %+.0f ms", timer.appliedOffsetMs)).font(.caption2).foregroundStyle(.secondary)
          }
          if timer.phase != .pregame && timer.phase != .fullTime {
            let inStoppage = timer.stoppageStartMs != nil
            Button(inStoppage ? "End Stoppage" : "Start Stoppage",
                   systemImage: inStoppage ? "play.fill" : "pause.fill") {
              if inStoppage { timer.endStoppage(nowMs: Clock.nowMs) } else { timer.startStoppage(nowMs: Clock.nowMs) }
            }.tint(inStoppage ? .green : .orange)
          }
          summary
          if timer.phase != .pregame && timer.phase != .fullTime {
            Button("Reset Timer", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
          }
          Button("New Session", systemImage: "xmark.bin", role: .destructive) { confirmNewSession = true }
        }
        .frame(maxWidth: .infinity)
      }
    }
    .navigationTitle("")
    .navigationBarTitleDisplayMode(.inline)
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

  /// Pinned: main clock with the period length beside it, as close to the top as watchOS allows.
  private var header: some View {
    TimelineView(.periodic(from: .now, by: 0.1)) { _ in
      let r = timer.reading(nowMs: Clock.nowMs)
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text(formatClock(r.clockSeconds))
          .font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit()
          .foregroundStyle(r.inStoppage ? Color.orange : Color.primary)
        if let t = r.targetSeconds {
          Text("/ \(formatClock(t, tenths: false))").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
        }
      }
      .lineLimit(1).minimumScaleFactor(0.5)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 0)
    }
  }

  /// Every setting that was sent or received.
  private var summary: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(timer.received ? "Settings received" : "Settings sent")
        .font(.caption2).bold().foregroundStyle(.secondary).padding(.top, 4)
      row("Format", Law5Format.format(id: timer.formatID)?.name ?? "?")
      ForEach(timer.settings.summaryRows, id: \.label) { row($0.label, $0.value) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 6)
  }

  private func row(_ label: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(label).foregroundStyle(.secondary)
      Spacer(minLength: 4)
      Text(value).multilineTextAlignment(.trailing)
    }.font(.caption2)
  }
}
