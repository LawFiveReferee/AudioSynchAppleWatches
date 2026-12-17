import SwiftUI

struct SendView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(MatchTimer.self) private var timer
  @Environment(AttemptLog.self) private var log
  @Environment(Transmitter.self) private var tx
  @Environment(Receiver.self) private var rx
  @Environment(ScaleTone.self) private var tone

  @AppStorage("scenario") private var scenarioRaw = Scenario.full.rawValue
  @AppStorage("formatID") private var formatID = 0
  @AppStorage("pausedStoppage") private var pausedStoppage = false
  @AppStorage("demoDelta") private var demoDelta = false
  @State private var sentPacket: Law5Packet?

  private var scenario: Scenario { Scenario(rawValue: scenarioRaw) ?? .full }
  private var busy: Bool { tx.status == .preparing || tx.status == .playing }

  var body: some View {
    List {
      Section {
        Button(busy ? "Transmitting…" : "Transmit", systemImage: "waveform") { transmit() }
          .disabled(busy || tone.playing || (scenario == .live && !timer.active))
        if timer.active {
          Button("Open Timer", systemImage: "timer") { path.append(.timer) }
        }
        if tx.status != .idle { statusRows }
      }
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
    }
    .navigationTitle("Send")
    .onChange(of: rx.ackConfirmed) { _, confirmed in
      // Confirmation heard: this watch's timer is already running from what it sent, so show it.
      if confirmed == true, timer.active, path.last != .timer { path.append(.timer) }
    }
    .onDisappear { tx.cancel(); rx.leave(); tone.stop() }
  }

  @ViewBuilder private var statusRows: some View {
    switch tx.status {
    case .preparing: Text("Preparing…").foregroundStyle(.secondary)
    case .playing, .done:
      ProgressView(value: tx.progress)
      Text("\(tx.bytesSent) / \(tx.totalBytes) bytes").monospacedDigit().font(.footnote)
      Text(String(format: "Airtime %.1f s · %d×", tx.airtime, settings.config.repeats)).font(.footnote).foregroundStyle(.secondary)
      if tx.status == .done {
        Label("Sent", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        confirmationRow
      }
    case .failed(let m): Text(m).foregroundStyle(.red).font(.footnote)
    case .idle: EmptyView()
    }
  }

  @ViewBuilder private var confirmationRow: some View {
    if rx.ackConfirmed == true {
      Label("Confirmed by receiver", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
    } else if rx.ackConfirmed == false {
      Label("No confirmation. Send again.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
    } else {
      HStack { ProgressView(); Text("Listening for confirmation…").font(.footnote) }
      LevelMeter(level: rx.level)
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
    rx.cancelAll(); rx.ackConfirmed = nil
    // The sender's own timer starts from exactly what it sends.
    if scenario != .live { timer.load(formatID: fid, settings: sett, state: state) }
    let cfg = settings.config
    Task {
      await tx.transmit(config: cfg, trigger: "Transmit button (\(scenario.rawValue))") { copy, stamp in
        var p = packet; p.senderClockMs = stamp; p.copyIndex = UInt8(copy); p.copyCount = UInt8(cfg.repeats)
        return p.serialize()
      }
      // Handshake: as soon as our burst ends, listen for the receiver's checksum reply.
      if tx.status == .done {
        await rx.start(settings: settings, log: log, awaitAck: (packet.counter, tx.sentCRCs))
      }
    }
  }
}
