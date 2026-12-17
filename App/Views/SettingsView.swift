import SwiftUI

struct SettingsView: View {
  @Environment(AppSettings.self) private var settings

  var body: some View {
    @Bindable var s = settings
    Form {
      Section {
        setting(help: "On: the measured difference between the two watches' clocks is applied to the received times. Off: assumes both clocks already agree, so you can compare.") {
          Toggle("Calibrate clock offset", isOn: $s.calibrationEnabled)
        }
      } header: { sectionHeader("Clock sync") }

      Section {
        setting(help: "Normal: tones from 1200 Hz up. Octave lower: tones from 600 Hz with every step and the chirps halved, and symbols stretched to at least 40 ms so neighbouring tones stay distinguishable (about a third slower). Both watches must use the same pitch.") {
          Picker("Pitch", selection: Binding(
            get: { s.config.baseFrequency < 900 },
            set: { low in
              s.config.baseFrequency = low ? 600 : 1200
              s.config.toneSpacing = low ? 75 : 150
              if low { s.config.symbolMs = max(s.config.symbolMs, 40) } else if s.config.symbolMs == 40 { s.config.symbolMs = 30 }
            })) {
            Text("Normal").tag(false)
            Text("Octave lower").tag(true)
          }
        }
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
          StepRow(title: "Start tone", value: $s.config.baseFrequency, range: 400...2000, step: 100, unit: " Hz")
        }
        setting(help: "Copies of the message sent back to back. The receiver uses the first good copy. More is more reliable but takes longer.") {
          StepRow(title: "Repeats", value: Binding(get: { Double(s.config.repeats) }, set: { s.config.repeats = Int($0) }), range: 1...5, step: 1, unit: "")
        }
        setting(help: "On: tones slide into each other with a little warble and a rising chirp after each copy, like a droid. Pauses are filled with low whistles (long) and clicks (short), and a confirmed handshake ends with a happy whistle on both watches. Sound only; the data is the same.") {
          Toggle("R2-style sound", isOn: $s.config.r2Style)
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
