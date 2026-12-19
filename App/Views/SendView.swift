import SwiftUI

struct SendView: View {
  @Binding var path: [Route]
  @Environment(AppSettings.self) private var settings
  @Environment(MatchTimer.self) private var timer
  @Environment(AttemptLog.self) private var log
  @Environment(Transmitter.self) private var tx
  @Environment(Receiver.self) private var rx
  @Environment(ScaleTone.self) private var tone
  @Environment(TableStore.self) private var store

  @AppStorage("tableID") private var tableID = DataTable.law5ID.uuidString
  @AppStorage("scenario") private var scenarioRaw = Scenario.full.rawValue
  @AppStorage("formatID") private var formatID = 0
  @AppStorage("pausedStoppage") private var pausedStoppage = false
  @AppStorage("demoDelta") private var demoDelta = false
  @State private var sentPacket: Law5Packet?
  @State private var sendTask: Task<Void, Never>?
  @State private var sending = false
  @State private var entered = false        // false until this visit's fresh session has been set up

  private var scenario: Scenario { Scenario(rawValue: scenarioRaw) ?? .full }
  private var table: DataTable { store.table(id: tableID) }
  private var estimate: DataTable.Estimate { table.estimate(config: settings.config) }
  private var tableBlocked: Bool { !table.isLaw5 && (estimate.tooLarge || estimate.tooManyRows || table.resolve(nowMs: 0).isEmpty) }
  private var busy: Bool { tx.status == .preparing || tx.status == .playing }

  var body: some View {
    List {
      Section {
        if sending {
          Button("Stop Sending", systemImage: "stop.fill", role: .destructive) { stopSending() }
        } else {
          Button(busy ? "Transmitting…" : "Transmit", systemImage: "waveform") { transmit() }
            .disabled(busy || tone.playing || tableBlocked || (table.isLaw5 && scenario == .live && !timer.active))
        }
        if sending || tx.status != .idle { activityCard }
        if timer.active {
          Button("Open Timer", systemImage: "timer") { path.append(.timer) }
        }
        if tx.status != .idle { statusRows }
      }
      WarningsView(showSilentNote: true)
      Section("Data") {
        Picker("Table", selection: $tableID) {
          ForEach(store.all) { Text($0.name).tag($0.id.uuidString) }
        }
        if !table.isLaw5 { tableInfo }
      }
      if table.isLaw5 { Section("Scenario") {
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
      } }
    }
    .navigationTitle(statusText)      // sits right of the back button
    .task {
      // Tapping Send on the home screen always starts a new session; nothing from the last one is kept.
      if !entered { entered = true; sendTask?.cancel(); sending = false; tx.cancel(); rx.resetSession() }
    }
    .onChange(of: rx.ackConfirmed) { _, confirmed in
      // Confirmation heard: this watch's timer is already running from what it sent, so show it.
      if confirmed == true, timer.active, path.last != .timer { path.append(.timer) }
    }
    .onDisappear { sendTask?.cancel(); sending = false; tx.cancel(); rx.leave(); tone.stop() }
  }

  @ViewBuilder private var tableInfo: some View {
    let e = estimate
    Text("\(table.resolve(nowMs: 0).count) rows · \(e.payloadBytes) bytes · about \(Int(e.secondsPerCopy.rounded())) s per copy")
      .font(.footnote).foregroundStyle(e.tooLarge ? .red : .secondary)
    if e.tooLarge { Text("Too large (max \(Law5Framing.maxPayload) bytes). Shorten it on the iPhone.").font(.footnote).foregroundStyle(.red) }
    else if e.tooManyRows { Text("Too many rows (max \(Law5TablePacket.maxRows)).").font(.footnote).foregroundStyle(.red) }
    else if table.resolve(nowMs: 0).isEmpty { Text("This table has no rows.").font(.footnote).foregroundStyle(.secondary) }
    if store.userTables.isEmpty {
      Text("Tables you create in the iPhone app appear here.").font(.caption2).foregroundStyle(.secondary)
    }
  }

  /// Equalizer and x / y progress: the speaker while sending, the microphone while waiting for the reply.
  @ViewBuilder private var activityCard: some View {
    let transmitting = tx.status == .preparing || tx.status == .playing
    let listening = !transmitting && (sending || rx.finalizing)
    ActivityCard(caption: listening ? "Reply" : "Sending",
                 bands: listening ? rx.bands : tx.bands,
                 done: listening ? rx.rxBytes : tx.bytesSent,
                 total: listening ? rx.rxTotalBytes : tx.totalBytes)
  }

  private var statusText: String {
    if case .failed = tx.status { return "Error" }
    if rx.errorText != nil { return "Error" }
    if rx.ackConfirmed == true { return rx.finalizing ? "Confirming" : "Done" }
    if rx.ackConfirmed == false { return "No reply" }
    if tx.status == .preparing || tx.status == .playing { return "Sending" }
    if sending { return "Getting reply" }
    return "Ready"
  }


  @ViewBuilder private var statusRows: some View {
    switch tx.status {
    case .preparing: Text("Preparing…").foregroundStyle(.secondary)
    case .playing, .done:
      Text(String(format: "Airtime %.1f s · %d×", tx.airtime, settings.config.repeats)).font(.footnote).foregroundStyle(.secondary)
      if rx.sendAttempt > 1 { Text("Attempt \(rx.sendAttempt) of \(rx.sendAttemptsMax)").font(.footnote).foregroundStyle(.orange) }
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
      Label("No confirmation after \(rx.sendAttempt) attempt\(rx.sendAttempt == 1 ? "" : "s"). Send again.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
      if !rx.lastAttemptNote.isEmpty { Text("Last attempt: \(rx.lastAttemptNote)").font(.footnote).foregroundStyle(.secondary) }
    } else {
      HStack { ProgressView(); Text(rx.ackAttemptFailed ? "Sending again…" : "Listening for confirmation…").font(.footnote) }
      LevelMeter(level: rx.level)
    }
  }

  private func transmit() {
    if table.isLaw5 { transmitLaw5() } else { transmitTable() }
  }

  private func transmitTable() {
    let now = Clock.nowMs
    let rows = table.resolve(nowMs: now)
    guard !rows.isEmpty else { return }
    let packet = Law5TablePacket(counter: settings.nextCounter(), rows: rows)
    rx.cancelAll(); rx.ackConfirmed = nil
    // The sender's own timers start from exactly what it sends.
    timer.loadTable(rows: rows, offsetMs: 0, received: false)
    let name = table.name
    // et for the main timer at any stamp: its elapsed time then.
    let mainTimer = Law5TablePacket.ordered(rows).first(where: \.isTimer)
    let etAtStamp: (Int64) -> Double? = { stamp in
      guard case .timer(let t)? = mainTimer?.value else { return nil }
      return Double(t.accumMs) + (t.running ? Double(stamp - t.runStartMs) : 0)
    }
    startAttempts(counter: packet.counter, trigger: "Transmit button (table: \(name))", etAtStamp: etAtStamp) { copy, stamp in
      var p = packet; p.senderClockMs = stamp; p.copyIndex = UInt8(copy); p.copyCount = UInt8(settings.config.repeats)
      return p.serialize()
    }
  }

  private func transmitLaw5() {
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
    let scenarioName = scenario.rawValue
    let etAtStamp: (Int64) -> Double? = { stamp in state.map { Double(stamp - $0.periodStartMs) } }
    startAttempts(counter: packet.counter, trigger: "Transmit button (\(scenarioName))", etAtStamp: etAtStamp) { copy, stamp in
      var p = packet; p.senderClockMs = stamp; p.copyIndex = UInt8(copy); p.copyCount = UInt8(settings.config.repeats)
      return p.serialize()
    }
  }

  /// Sends the message, listens for the receiver's reply, and sends again (up to the attempt limit) when the
  /// reply is an error report or does not arrive. A confirmed message is never sent again.
  private func startAttempts(counter: UInt8, trigger: String, etAtStamp: @escaping (Int64) -> Double?,
                             build: @escaping (Int, Int64) -> [UInt8]) {
    sendTask?.cancel()
    let cfg = settings.config
    let maxAttempts = max(1, settings.maxAttempts)
    rx.sendAttemptsMax = maxAttempts; rx.sendAttempt = 0; rx.lastAttemptNote = ""; rx.ackAttemptFailed = false
    sending = true
    sendTask = Task {
      var crcs = Set<UInt16>()          // every copy's checksum, so a late reply to an earlier attempt still counts
      var confirmed = false
      for attempt in 1...maxAttempts {
        rx.sendAttempt = attempt
        await tx.transmit(config: cfg, trigger: attempt == 1 ? trigger : "\(trigger), attempt \(attempt)", build: build)
        guard tx.status == .done, !Task.isCancelled else { break }
        crcs.formUnion(tx.sentCRCs)
        // Remember st (the sender's clock when the sound started) and et (the main timer's elapsed time then).
        timer.sync = SyncInfo(sent: true, stMs: Double(tx.firstStampMs), etMs: etAtStamp(tx.firstStampMs))
        // Handshake: as soon as our burst ends, listen for the receiver's checksum reply.
        await rx.start(settings: settings, log: log, awaitAck: (counter, crcs), ackTimeout: cfg.repeats > 1 ? 14 : 9)
        if rx.errorText != nil { break }
        while rx.ackConfirmed == nil && !rx.ackAttemptFailed && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        if rx.ackConfirmed == true { confirmed = true; break }
        if Task.isCancelled { break }
        log.add(LogEntry(kind: "Attempt failed", bytes: 0, checksumOK: false, note: "attempt \(attempt) of \(maxAttempts): \(rx.lastAttemptNote)"))
      }
      if !confirmed && !Task.isCancelled && tx.status == .done && rx.errorText == nil { rx.ackConfirmed = false; rx.stop() }
      sending = false
    }
  }

  private func stopSending() {
    sendTask?.cancel(); sending = false
    tx.cancel(); rx.cancelAll(); rx.sendAttempt = 0
  }
}
