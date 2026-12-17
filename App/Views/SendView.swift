import SwiftUI

struct SendView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(MatchTimer.self) private var timer
  @Environment(AttemptLog.self) private var log
  @Environment(Transmitter.self) private var tx

  @AppStorage("scenario") private var scenarioRaw = Scenario.full.rawValue
  @AppStorage("formatID") private var formatID = 0
  @AppStorage("pausedStoppage") private var pausedStoppage = false
  @AppStorage("demoDelta") private var demoDelta = false
  @State private var sentPacket: Law5Packet?

  private var scenario: Scenario { Scenario(rawValue: scenarioRaw) ?? .full }
  private var busy: Bool { tx.status == .preparing || tx.status == .playing }

  var body: some View {
    List {
      WarningsView(showSilentNote: true)
      Section("Scenario") {
        Picker("Scenario", selection: $scenarioRaw) {
          ForEach(Scenario.allCases) { Text($0.rawValue).tag($0.rawValue) }
        }
        if scenario != .live {
          Picker("Format", selection: $formatID) {
            ForEach(Law5Format.all) { Text($0.name).tag($0.id) }
          }
          if scenario != .full {
            Toggle("Paused-clock stoppage", isOn: $pausedStoppage)
            Toggle("Demo settings delta", isOn: $demoDelta)
          }
        }
      }
      Section {
        Button(busy ? "Transmitting…" : "Transmit", systemImage: "waveform") { transmit() }
          .disabled(busy || (scenario == .live && !timer.active))
        if tx.status != .idle { statusRows }
      }
      if tx.status == .done, sentPacket != nil {
        Button("Open Timer", systemImage: "timer") { path.append(.timer) }
      }
    }
    .navigationTitle("Send")
    .onDisappear { tx.cancel() }
  }

  @ViewBuilder private var statusRows: some View {
    switch tx.status {
    case .preparing: Text("Preparing…").foregroundStyle(.secondary)
    case .playing, .done:
      ProgressView(value: tx.progress)
      Text("\(tx.bytesSent) / \(tx.totalBytes) bytes").monospacedDigit().font(.footnote)
      Text(String(format: "Airtime %.1f s · %d×", tx.airtime, settings.config.repeats)).font(.footnote).foregroundStyle(.secondary)
      if tx.status == .done { Label("Sent", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
    case .failed(let m): Text(m).foregroundStyle(.red).font(.footnote)
    case .idle: EmptyView()
    }
  }

  private func transmit() {
    var s = (Law5Format.format(id: formatID) ?? Law5Format.all[0]).defaults
    s.stoppageMode = pausedStoppage ? .pausedClock : .runningClock
    if demoDelta { s.halfLengthMin += 5; s.breakType = .hydration; s.breakIntervalMin = 20; s.mustEndByMinutes = 21 * 60 + 30 }
    let fid = scenario == .live ? timer.formatID : formatID
    let (sett, state) = scenario.build(formatID: fid, settings: s, timer: timer, nowMs: Clock.nowMs)
    let packet = Law5Packet(counter: settings.nextCounter(), formatID: fid, settings: sett, state: state)
    sentPacket = packet
    // The sender's own timer starts from exactly what it sends.
    if scenario != .live { timer.load(formatID: fid, settings: sett, state: state) }
    Task { await tx.transmit(packet: packet, config: settings.config, log: log) }
  }
}
