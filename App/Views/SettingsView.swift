import SwiftUI

struct SettingsView: View {
  @Environment(AppSettings.self) private var settings
  @Environment(ScaleTone.self) private var tone
  @Environment(Receiver.self) private var rx

  var body: some View {
    @Bindable var s = settings
    Form {
      Section {
        setting(help: "Off (default): the receiver trusts that both watches' clocks agree and uses the sender's time (st). On: it uses the moment the sound arrived on its own clock instead, which cancels any difference between the clocks but adds the microphone's own delay. Either way the timer is et + (now − base), where et is the elapsed time the sender sent.") {
          Toggle("Calibrate clock offset", isOn: $s.calibrationEnabled)
        }
        setting(help: "A measured offset bigger than this is ignored. Watch clocks normally agree within a second, so a large measured offset means the measurement is off, not the clocks. Raise it only if one watch's clock is really wrong. The Timer screen shows what was measured.") {
          StepRow(title: "Ignore offsets over", value: $s.maxOffsetSeconds, range: 1...30, step: 1, unit: " s")
        }
      } header: { sectionHeader("Clock sync") }

      Section {
        setting(help: "Bits carried by each tone. 2 = 4 tones, 3 = 8, 4 = 16. More bits is faster but the tones are harder to tell apart.") {
          StepRow(title: "Bits/symbol", value: Binding(get: { Double(s.config.bitsPerSymbol) }, set: { s.config.bitsPerSymbol = Int($0) }), range: 2...4, step: 1, unit: "")
        }
        setting(help: "Gap in Hz between neighbouring tones. Wider is more robust to noise but uses more of the frequency band.") {
          StepRow(title: "Tone spacing", value: $s.config.toneSpacing, range: 50...300, step: 10, unit: " Hz")
        }
        setting(help: "How long each tone plays. Shorter is faster; longer survives echo and noise better.") {
          StepRow(title: "Symbol length", value: $s.config.symbolMs, range: 25...150, step: 5, unit: " ms")
        }
        setting(help: "Lowest tone frequency. The other tones step up from here by the tone spacing. Keep the top of the band under about 4 kHz.") {
          StepRow(title: "Start tone", value: $s.config.baseFrequency, range: 800...2000, step: 100, unit: " Hz")
        }
        setting(help: "Copies of the message sent back to back in each attempt. 1 is best: if the receiver reports a checksum error or does not answer, the watch simply sends again.") {
          StepRow(title: "Repeats", value: Binding(get: { Double(s.config.repeats) }, set: { s.config.repeats = Int($0) }), range: 1...5, step: 1, unit: "")
        }
        setting(help: "Most times the message is sent while waiting for the receiver to confirm it. Resending stops as soon as the confirmation arrives. Raise it if the field is noisy.") {
          StepRow(title: "Attempts", value: Binding(get: { Double(s.maxAttempts) }, set: { s.maxAttempts = Int($0) }), range: 1...8, step: 1, unit: "")
        }
        setting(help: "On: tones slide into each other with a little warble and a rising chirp after each copy, like a droid. Pauses are filled with low whistles (long) and clicks (short), and a confirmed handshake ends with a happy whistle on both watches. Sound only; the data is the same.") {
          Toggle("R2-style sound", isOn: $s.config.r2Style)
        }
        setting(help: "The sound both watches play when a handshake completes. R2 code + whistle is a burst of rapid R2-style chirps ending in a long whistle (about 2.5 s). Whistle only is the shorter swoop and chirps.") {
          Picker("Confirm sound", selection: $s.confirmSound) {
            ForEach(AppSettings.ConfirmSound.allCases) { Text($0.rawValue).tag($0) }
          }
        }
        setting(help: "Plays the confirm sound now, so you can hear it without a handshake.") {
          Button("Preview confirm sound", systemImage: "play.fill") { Task { await tone.playAndWait(settings.confirmSamples()) } }
            .disabled(tone.playing)
        }
        setting(help: "What the sending watch does while it waits for the receiver's reply, so you know it is still working. Sound plays a quiet low sound (a purr, burble or hum, each used once before any repeats). Haptic taps your wrist about every second. The sound stays below the data tones and stops as soon as the reply starts.") {
          Picker("While waiting", selection: $s.waitingMode) {
            ForEach(WaitingFeedback.Mode.allCases) { Text($0.rawValue).tag($0) }
          }
        }
        setting(help: "Tries the waiting feedback for a few seconds. Each press uses the next style.") {
          Button(rx.waiting.active ? "Stop preview" : "Preview waiting feedback", systemImage: rx.waiting.active ? "stop.fill" : "play.fill") {
            if rx.waiting.active { rx.waiting.stop() }
            else { rx.waiting.begin(mode: settings.waitingMode == .off ? .both : settings.waitingMode, config: settings.config, seconds: 6, standalone: true) }
          }
          if rx.waiting.active, !rx.waiting.styleName.isEmpty { Text(rx.waiting.styleName).font(.caption2).foregroundStyle(.secondary) }
        }
        setting(help: "Loudness of the generated sound (\(Int(s.config.volume * 100))%). The watch's own volume must also be up.") {
          Slider(value: $s.config.volume, in: 0.1...1) { Text("Volume") }
            minimumValueLabel: { Image(systemName: "speaker") } maximumValueLabel: { Image(systemName: "speaker.wave.3") }
        }
      } header: { sectionHeader("Modem") }

      Section {
        let c = s.config
        Text(String(format: "Net rate ≈ %.0f bit/s", c.netBitsPerSecond))
        Text("Band \(Int(c.baseFrequency))–\(Int(c.topFrequency)) Hz")
          .foregroundStyle(c.topFrequency > 4500 ? .red : .primary)
        Text(String(format: "≈ %.1f s per copy (42 B)", c.airtimeSeconds(forFrameBytes: 42)))
      } header: { sectionHeader("Summary") }
        .font(.footnote)

      Button("Reset to defaults", role: .destructive) { s.resetModem() }
    }
    .dynamicTypeSize(...DynamicTypeSize.small)
    .navigationTitle("Settings")
  }

  private func sectionHeader(_ t: String) -> some View {
    Text(t).font(.footnote).textCase(nil)
  }

  private func setting<C: View>(help: String, @ViewBuilder _ control: () -> C) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      control().font(.footnote)
      Text(help).font(.caption2).foregroundStyle(.secondary)
    }
  }
}

/// Compact − / + row. watchOS's own Stepper ignores font size in a Form, so this keeps text small.
struct StepRow: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  let step: Double
  let unit: String

  var body: some View {
    VStack(spacing: 2) {
      Text(title).font(.footnote)
      HStack {
        Button { value = max(range.lowerBound, value - step) } label: { Image(systemName: "minus") }
          .accessibilityLabel("Decrease \(title)")
        Spacer()
        Text("\(Int(value))\(unit)").font(.footnote.weight(.semibold)).monospacedDigit()
        Spacer()
        Button { value = min(range.upperBound, value + step) } label: { Image(systemName: "plus") }
          .accessibilityLabel("Increase \(title)")
      }
      .buttonStyle(.bordered).controlSize(.mini).labelStyle(.iconOnly)
    }
  }
}
