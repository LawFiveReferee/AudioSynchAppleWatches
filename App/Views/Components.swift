import SwiftUI

struct WarningsView: View {
  @Environment(AudioHealth.self) private var health
  var showSilentNote = false
  var body: some View {
    Group {
      ForEach(health.warnings, id: \.self) { w in
        Label(w, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.yellow)
      }
      if showSilentNote {
        Label("Silent Mode can't be detected. Make sure it is off.", systemImage: "bell.slash").font(.footnote).foregroundStyle(.secondary)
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
