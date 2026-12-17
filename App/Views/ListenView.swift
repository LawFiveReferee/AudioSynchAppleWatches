import SwiftUI

struct ListenView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(AttemptLog.self) private var log
  @Environment(Receiver.self) private var rx

  var body: some View {
    List {
      Section("Status") {
        Label(rx.status.rawValue, systemImage: icon).foregroundStyle(color)
        if let e = rx.errorText { Text(e).font(.footnote).foregroundStyle(.red) }
        if rx.ackState != .none { Label(rx.ackState.rawValue, systemImage: "arrow.left.arrow.right").font(.footnote).foregroundStyle((rx.ackState == .sent || rx.ackState == .complete) ? .green : .secondary) }
        if rx.failures > 0 { Text("Checksum failures: \(rx.failures)").font(.footnote).foregroundStyle(.secondary) }
      }
      if rx.status == .decoded, rx.hasMessage {
        Button("Review & Accept", systemImage: "checkmark.circle") { path.append(.accept) }
      }
      Section("Mic level") { LevelMeter(level: rx.level) }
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
    .navigationTitle("Listen")
    .task { if !rx.handshakeInProgress && rx.ackState == .none { await rx.start(settings: settings, log: log) } }
    .onChange(of: rx.decodedTick) { path.append(.accept) }
    .onDisappear { rx.leave() }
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
