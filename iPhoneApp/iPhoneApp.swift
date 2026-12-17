import SwiftUI

/// Minimal iPhone companion. It exists only so TestFlight can deliver the watch app.
@main
struct Law5CompanionApp: App {
  var body: some Scene {
    WindowGroup {
      VStack(spacing: 12) {
        Image(systemName: "applewatch.radiowaves.left.and.right").font(.system(size: 56)).foregroundStyle(.tint)
        Text("Law5 Audio Sync").font(.title2.bold())
        Text("This is an experiment that runs on Apple Watch. Open the app on your watch.")
          .multilineTextAlignment(.center).foregroundStyle(.secondary)
      }
      .padding()
    }
  }
}
