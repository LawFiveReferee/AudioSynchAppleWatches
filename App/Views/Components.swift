import SwiftUI

struct WarningsView: View {
  @Environment(AudioHealth.self) private var health
  @Environment(AppSettings.self) private var settings
  @Environment(Transmitter.self) private var tx
  @Environment(Receiver.self) private var rx
  @Environment(ScaleTone.self) private var tone
  var showSilentNote = false
  private var soundBusy: Bool {
    tx.status == .preparing || tx.status == .playing || rx.status == .waiting || rx.status == .receiving
  }
  var body: some View {
    Group {
      ForEach(health.warnings, id: \.self) { w in
        Label(w, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.yellow)
      }
      if showSilentNote {
        Button { tone.play(volume: settings.config.volume) } label: {
          Label(tone.playing ? "Playing do-re-mi…" : "Silent mode can't be detected. Tap and listen.",
                systemImage: tone.playing ? "speaker.wave.3.fill" : "bell.slash").font(.footnote)
        }
        .disabled(tone.playing || soundBusy)
      }
    }
    .task { while !Task.isCancelled { health.refresh(); try? await Task.sleep(for: .seconds(1)) } }
  }
}

struct LevelMeter: View {
  var level: Double
  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .leading) {
        Capsule().fill(.quaternary)
        Capsule().fill(level > 0.9 ? Color.red : Color.green).frame(width: max(4, g.size.width * level))
      }
    }
    .frame(height: 10)
    .animation(.spring(duration: 0.15), value: level)
    .accessibilityLabel("Microphone level").accessibilityValue("\(Int(level * 100)) percent")
  }
}
