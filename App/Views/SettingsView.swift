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
        setting(help: "Bits carried by each tone. 2 = 4 tones, 3 = 8, 4 = 16. More bits is faster but the tones are harder to tell apart.") {
          Stepper("Bits/symbol: \(s.config.bitsPerSymbol)", value: $s.config.bitsPerSymbol, in: 2...4)
        }
        setting(help: "Gap in Hz between neighbouring tones. Wider is more robust to noise but uses more of the frequency band.") {
          Stepper("Tone spacing: \(Int(s.config.toneSpacing)) Hz", value: $s.config.toneSpacing, in: 50...300, step: 10)
        }
        setting(help: "How long each tone plays. Shorter is faster; longer survives echo and noise better.") {
          Stepper("Symbol: \(Int(s.config.symbolMs)) ms", value: $s.config.symbolMs, in: 25...150, step: 5)
        }
        setting(help: "Lowest tone frequency. The other tones step up from here by the tone spacing. Keep the top of the band under about 4 kHz.") {
          Stepper("Start tone: \(Int(s.config.baseFrequency)) Hz", value: $s.config.baseFrequency, in: 800...2000, step: 100)
        }
        setting(help: "Copies of the message sent back to back. The receiver uses the first good copy. More is more reliable but takes longer.") {
          Stepper("Repeats: \(s.config.repeats)", value: $s.config.repeats, in: 1...5)
        }
        setting(help: "On: tones slide into each other with a little warble and a rising chirp after each copy, like a droid. Sound only; the data is the same.") {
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
