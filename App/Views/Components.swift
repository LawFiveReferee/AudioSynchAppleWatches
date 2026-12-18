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
        Button { tone.play(config: settings.config) } label: {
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

/// HUD-style equalizer: one capsule per frequency band.
struct EqualizerView: View {
  var bands: [Double]
  var tint: Color = .green
  var height: CGFloat = 34
  var body: some View {
    HStack(alignment: .center, spacing: 2) {
      ForEach(bands.indices, id: \.self) { i in
        Capsule().fill(tint.gradient).frame(maxWidth: .infinity).frame(height: max(3, height * bands[i]))
      }
    }
    .frame(height: height)
    .animation(.spring(duration: 0.12), value: bands)
    .accessibilityHidden(true)
  }
}

/// Equalizer plus an x / y progress line (and optionally the microphone level) in one card.
struct ActivityCard: View {
  var caption: String          // e.g. "Sending", "Receiving", "Reply"
  var bands: [Double]
  var done: Int
  var total: Int               // 0 = size not known yet
  var tint: Color = .green
  var micLevel: Double?        // shows the microphone meter inside the card when set

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      EqualizerView(bands: bands, tint: tint)
      if total > 0 {
        ProgressView(value: Double(min(done, total)), total: Double(total)).tint(tint)
        HStack {
          Text(caption).foregroundStyle(.secondary)
          Spacer()
          Text("\(done) / \(total) bytes").monospacedDigit()
        }.font(.caption2)
      } else {
        Text("\(caption) \u{2014} / \u{2014} bytes").font(.caption2).foregroundStyle(.secondary)
      }
      if let micLevel {
        HStack(spacing: 4) {
          Image(systemName: "mic.fill").font(.caption2).foregroundStyle(.secondary)
          LevelMeter(level: micLevel)
        }
      }
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(caption): \(total > 0 ? "\(done) of \(total) bytes" : "waiting")")
  }
}
