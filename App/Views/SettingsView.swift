import SwiftUI

struct SettingsView: View {
  @Environment(AppSettings.self) private var settings

  var body: some View {
    @Bindable var s = settings
    Form {
      Section("Clock sync") {
        Toggle("Calibrate clock offset", isOn: $s.calibrationEnabled)
      }
      Section("Modem") {
        Stepper("Bits/symbol: \(s.config.bitsPerSymbol)", value: $s.config.bitsPerSymbol, in: 2...4)
        Stepper("Tone spacing: \(Int(s.config.toneSpacing)) Hz", value: $s.config.toneSpacing, in: 50...300, step: 10)
        Stepper("Symbol: \(Int(s.config.symbolMs)) ms", value: $s.config.symbolMs, in: 25...150, step: 5)
        Stepper("Start tone: \(Int(s.config.baseFrequency)) Hz", value: $s.config.baseFrequency, in: 800...2000, step: 100)
        Stepper("Repeats: \(s.config.repeats)", value: $s.config.repeats, in: 1...5)
        Slider(value: $s.config.volume, in: 0.1...1) { Text("Volume") }
          minimumValueLabel: { Image(systemName: "speaker") } maximumValueLabel: { Image(systemName: "speaker.wave.3") }
        Text("Amplitude \(Int(s.config.volume * 100))%. Also raise the watch volume.").font(.caption2).foregroundStyle(.secondary)
      }
      Section("Summary") {
        let c = s.config
        Text(String(format: "Net rate ≈ %.0f bit/s", c.netBitsPerSecond))
        Text("Band \(Int(c.baseFrequency))–\(Int(c.topFrequency)) Hz")
          .foregroundStyle(c.topFrequency > 4500 ? .red : .primary)
        Text(String(format: "≈ %.1f s per copy (45 B)", c.airtimeSeconds(forFrameBytes: 45)))
      }.font(.footnote)
      Button("Reset to defaults", role: .destructive) { s.resetModem() }
    }
    .navigationTitle("Settings")
  }
}
