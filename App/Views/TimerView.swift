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
      if timer.tableMode { tableHeader } else { law5Header }
      ScrollView {
        VStack(spacing: 4) {
          if timer.tableMode { tableTop } else { law5Top }
          if timer.tableMode { tableSummary } else { law5Controls; law5Summary }
          syncSummary
          if timer.tableMode ? !timer.tableTimers.isEmpty : (timer.phase != .pregame && timer.phase != .fullTime) {
            Button("Reset Timer", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
          }
          Button("New Session", systemImage: "xmark.bin", role: .destructive) { confirmNewSession = true }
        }
        .frame(maxWidth: .infinity)
      }
    }
    .navigationTitle("")
    .navigationBarTitleDisplayMode(.inline)
    .confirmationDialog(timer.tableMode ? "Restart all timers at 0:00?" : "Restart this period at 0:00?",
                        isPresented: $confirmReset, titleVisibility: .visible) {
      Button("Reset Timer", role: .destructive) {
        if timer.tableMode { timer.resetTable(nowMs: Clock.nowMs) } else { timer.reset(nowMs: Clock.nowMs) }
      }
      Button("Cancel", role: .cancel) {}
    }
    .confirmationDialog("End this session?", isPresented: $confirmNewSession, titleVisibility: .visible) {
      Button("Clear and Start New", role: .destructive) {
        tx.cancel(); rx.resetSession(); timer.clear(); path = []
      }
      Button("Cancel", role: .cancel) {}
    } message: { Text("Clears the timer and everything received. Settings and the log stay.") }
  }

  // MARK: Law 5 timer

  /// Pinned: main clock with the period length beside it, as close to the top as watchOS allows.
  private var law5Header: some View {
    TimelineView(.periodic(from: .now, by: 0.1)) { _ in
      let r = timer.reading(nowMs: Clock.nowMs)
      bigClock(formatClock(r.clockSeconds), of: r.targetSeconds.map { formatClock($0, tenths: false) }, color: r.inStoppage ? .orange : .primary)
    }
  }

  @ViewBuilder private var law5Top: some View {
    Text(timer.phase.label).font(.headline).foregroundStyle(.tint)
    TimelineView(.periodic(from: .now, by: 0.1)) { _ in
      let r = timer.reading(nowMs: Clock.nowMs)
      VStack(spacing: 2) {
        if r.inStoppage { Label("Stoppage", systemImage: "pause.circle.fill").foregroundStyle(.orange) }
        Text("Stoppage total \(formatClock(r.stoppageSeconds))").font(.footnote).monospacedDigit()
      }
    }
    Text(timer.settings.stoppageMode.label).font(.caption2).foregroundStyle(.secondary)
    offsetNote
  }

  /// What the sync measured and whether it was used (received data only).
  @ViewBuilder private var offsetNote: some View {
    if timer.received, let raw = rx.lastRawOffsetMs {
      let text = rx.offsetIgnored ? String(format: "offset %+.1f s ignored (over limit)", raw / 1000)
               : timer.appliedOffsetMs != 0 ? String(format: "offset applied %+.0f ms", timer.appliedOffsetMs)
               : String(format: "offset %+.0f ms, not applied", raw)
      Text(text).font(.caption2).foregroundStyle(rx.offsetIgnored ? Color.orange : Color.secondary)
    }
  }

  @ViewBuilder private var law5Controls: some View {
    if timer.phase != .pregame && timer.phase != .fullTime {
      let inStoppage = timer.stoppageStartMs != nil
      Button(inStoppage ? "End Stoppage" : "Start Stoppage",
             systemImage: inStoppage ? "play.fill" : "pause.fill") {
        if inStoppage { timer.endStoppage(nowMs: Clock.nowMs) } else { timer.startStoppage(nowMs: Clock.nowMs) }
      }.tint(inStoppage ? .green : .orange)
    }
  }

  /// Every setting that was sent or received.
  private var law5Summary: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(timer.received ? "Settings received" : "Settings sent")
        .font(.caption2).bold().foregroundStyle(.secondary).padding(.top, 4)
      row("Format", Law5Format.format(id: timer.formatID)?.name ?? "?")
      ForEach(timer.settings.summaryRows, id: \.label) { row($0.label, $0.value) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 6)
  }

  // MARK: Sync values

  private static let clockFormat: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
  }()
  private static func clockText(_ ms: Double) -> String { clockFormat.string(from: Date(timeIntervalSince1970: ms / 1000)) }

  /// The values behind the sync on both watches: elapsed now = et + (now - base).
  @ViewBuilder private var syncSummary: some View {
    if let s = timer.sync {
      TimelineView(.periodic(from: .now, by: 0.1)) { _ in
        let now = Clock.nowMs
        VStack(alignment: .leading, spacing: 1) {
          Text(s.sent ? "Sync values sent" : "Sync values received")
            .font(.caption2).bold().foregroundStyle(.secondary).padding(.top, 4)
          row("st · sender clock", Self.clockText(s.stMs))
          if let a = s.arrivalMs {
            row("Arrived · my clock", Self.clockText(a))
            row("Arrived − st", String(format: "%+.0f ms", a - s.stMs))
          }
          row("et · elapsed at st", s.etMs.map { formatClock($0 / 1000) } ?? "none")
          if !s.sent { row("Base", s.calibrated ? "arrival time" : "st (clocks equal)") }
          row("Now − base", formatClock((now - s.baseMs) / 1000))
          row("et + (now − base)", s.elapsedMs(nowMs: now).map { formatClock($0 / 1000) } ?? "none")
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
      }
    }
  }

  // MARK: Table timer

  /// Pinned: the first timer row, or the time of day when the table has no timer.
  private var tableHeader: some View {
    TimelineView(.periodic(from: .now, by: 0.1)) { _ in
      let now = Clock.nowMs
      if let t = timer.tableTimers.first?.timer {
        let secs = t.displaySeconds(nowMs: now)
        bigClock(formatClock(secs), of: t.lengthSec > 0 ? formatClock(Double(t.lengthSec), tenths: false) : nil,
                 color: t.isExpired(nowMs: now) ? .red : .primary)
      } else {
        bigClock(Date().formatted(date: .omitted, time: .standard), of: nil, color: .primary)
      }
    }
  }

  /// Name of the main clock, then the second timer row, or today's date when there is none.
  @ViewBuilder private var tableTop: some View {
    Text(timer.tableTimers.first?.label ?? "Time of day").font(.headline).foregroundStyle(.tint)
    TimelineView(.periodic(from: .now, by: 0.1)) { _ in
      let now = Clock.nowMs
      if timer.tableTimers.count > 1 {
        let s = timer.tableTimers[1]
        HStack(alignment: .firstTextBaseline) {
          Text(s.label).foregroundStyle(.secondary)
          Spacer(minLength: 4)
          Text(formatClock(s.timer.displaySeconds(nowMs: now))).monospacedDigit()
            .foregroundStyle(s.timer.isExpired(nowMs: now) ? Color.red : Color.primary)
        }.font(.footnote).padding(.horizontal, 6)
      } else {
        Text(Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).font(.footnote)
      }
    }
    offsetNote
  }

  /// Every other row that was sent or received; extra timers keep running.
  private var tableSummary: some View {
    let rows = Array(timer.tableRows.filter { !$0.isTimer }.enumerated())
    let extra = Array(timer.tableTimers.dropFirst(2).enumerated())
    return VStack(alignment: .leading, spacing: 1) {
      Text(timer.received ? "Data received" : "Data sent")
        .font(.caption2).bold().foregroundStyle(.secondary).padding(.top, 4)
      if rows.isEmpty && extra.isEmpty { Text("No other rows").font(.caption2).foregroundStyle(.secondary) }
      ForEach(rows, id: \.offset) { _, r in
        if case .text(let v) = r.value { row(r.label, v.isEmpty ? "—" : v) }
      }
      ForEach(extra, id: \.offset) { _, t in
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
          row(t.label, formatClock(t.timer.displaySeconds(nowMs: Clock.nowMs)))
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 6)
  }

  // MARK: Shared pieces

  private func bigClock(_ text: String, of target: String?, color: Color) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Text(text)
        .font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit()
        .foregroundStyle(color)
      if let target { Text("/ \(target)").font(.caption2).foregroundStyle(.secondary).monospacedDigit() }
    }
    .lineLimit(1).minimumScaleFactor(0.5)
    .frame(maxWidth: .infinity)
  }

  private func row(_ label: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(label).foregroundStyle(.secondary)
      Spacer(minLength: 4)
      Text(value).multilineTextAlignment(.trailing)
    }.font(.caption2)
  }
}
