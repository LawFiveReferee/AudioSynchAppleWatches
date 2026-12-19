import SwiftUI

struct ListenView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(AttemptLog.self) private var log
  @Environment(Receiver.self) private var rx
  @Environment(MatchTimer.self) private var timer
  @State private var entered = false        // false until this visit's fresh session has started

  var body: some View {
    List {
      Section {
        ActivityCard(caption: "Receiving", bands: rx.bands, done: rx.rxBytes, total: rx.rxTotalBytes,
                     micLevel: rx.level)
      }
      Section("Status") {
        Label(rx.status.rawValue, systemImage: icon).foregroundStyle(color)
        if let e = rx.errorText { Text(e).font(.footnote).foregroundStyle(.red) }
        if rx.ackState != .none { Label(rx.ackState.rawValue, systemImage: "arrow.left.arrow.right").font(.footnote).foregroundStyle((rx.ackState == .sent || rx.ackState == .complete) ? .green : .secondary) }
        if rx.failures > 0 { Text("Checksum failures: \(rx.failures)").font(.footnote).foregroundStyle(.secondary) }
      }
      if rx.status == .decoded, rx.hasMessage {
        Section("Result") {
          Text("\(rx.lastSummary)\(rx.lastPacket.map { " · \($0.state?.phase.label ?? "Format only")" } ?? "")").font(.footnote)
          if let q = rx.lastFrameSignal { Text(String(format: "Quality %.0f%% · SNR %.1f dB", q.quality, q.snr)).font(.footnote) }
          if let o = rx.lastRawOffsetMs { Text(String(format: "Clock offset %+.0f ms", o)).font(.footnote).monospacedDigit() }
        }
      }
      WarningsView()
      Button(rx.status == .idle || rx.status == .decoded ? "Listen Again" : "Stop", systemImage: "mic") {
        if rx.status == .idle || rx.status == .decoded { Task { await rx.start(settings: settings, log: log) } } else { rx.stop() }
      }
    }
    .navigationTitle(statusText)      // sits right of the back button
    .task {
      if !entered {
        // Tapping Listen on the home screen always starts a new session; nothing from the last one is kept.
        entered = true
        rx.resetSession()
        await rx.start(settings: settings, log: log)
      } else if !rx.handshakeInProgress && rx.ackState == .none {
        await rx.start(settings: settings, log: log)
      }
    }
    .onChange(of: rx.decodedTick) { showReceived() }
    .onDisappear { rx.leave() }
  }

  /// The message arrived intact: load it into the timer and show it. The confirmation handshake carries on
  /// in the background.
  private func showReceived() {
    if let p = rx.lastPacket {
      timer.load(packet: p, offsetMs: rx.appliedOffsetMs)
    } else if let t = rx.lastTable {
      timer.loadTable(rows: t.rows(applyingOffset: rx.appliedOffsetMs), offsetMs: rx.appliedOffsetMs, received: true)
    } else { return }
    timer.sync = rx.lastSync
    path = [.timer]
  }

  private var statusText: String {
    if rx.errorText != nil { return "Error" }
    switch rx.ackState {
    case .complete, .sent: return "Done"
    case .sending: return "Replying"
    case .awaitingFinal: return "Confirming"
    case .failed: return "Error"
    case .scheduled: return "Receiving"
    case .reportedError, .none: break
    }
    switch rx.status {
    case .receiving: return "Receiving"
    case .checksumFailed: return "Error"
    case .decoded: return "Receiving"
    case .idle: return entered ? "Stopped" : "Ready"
    case .waiting: return "Ready"
    }
  }


  private var icon: String {
    switch rx.status {
    case .idle: "mic.slash"; case .waiting: "ear"; case .receiving: "waveform"
    case .decoded: "checkmark.circle.fill"; case .checksumFailed: "xmark.octagon.fill"
    }
  }
  private var color: Color {
    switch rx.status { case .decoded: .green; case .checksumFailed: .red; case .receiving: .orange; default: .primary }
  }
}
