import SwiftUI

/// Minimal iPhone companion. It exists only so TestFlight can deliver the watch app.
@main
struct Law5CompanionApp: App {
  var body: some Scene {
    WindowGroup { SplashView() }
  }
}

struct SplashView: View {
  private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }
  private var version: String { info["CFBundleShortVersionString"] as? String ?? "?" }
  private var build: String { info["CFBundleVersion"] as? String ?? "?" }

  /// Written into the app by the "Stamp Build Date" build phase.
  private var builtAt: String {
    guard let url = Bundle.main.url(forResource: "BuildInfo", withExtension: "plist"),
          let dict = NSDictionary(contentsOf: url),
          let iso = dict["BuildDate"] as? String,
          let date = ISO8601DateFormatter().date(from: iso) else { return "unknown" }
    return date.formatted(date: .abbreviated, time: .standard)
  }

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: "applewatch.radiowaves.left.and.right").font(.system(size: 56)).foregroundStyle(.tint)
      Text("AudioSynch Apple Watches").font(.title2.bold())
      Text("This is an experiment that runs on Apple Watch. Open the app on your watch.")
        .multilineTextAlignment(.center).foregroundStyle(.secondary)
      VStack(spacing: 2) {
        Text("Version \(version) (build \(build))")
        Text("Built \(builtAt)")
      }
      .font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
      .accessibilityElement(children: .combine)
    }
    .padding()
  }
}
