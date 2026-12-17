import SwiftUI

enum Route: Hashable { case send, listen, settings, log, accept, timer }

struct ContentView: View {
  @State private var path: [Route] = []
  @Environment(MatchTimer.self) private var timer

  private static var versionString: String {
    let info = Bundle.main.infoDictionary
    let v = info?["CFBundleShortVersionString"] as? String ?? "?"
    let b = info?["CFBundleVersion"] as? String ?? "?"
    return "\(v) (\(b))"
  }

  var body: some View {
    NavigationStack(path: $path) {
      List {
        Text("v\(Self.versionString)")
          .font(.caption2).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity)
          .listRowBackground(Color.clear)
          .listRowInsets(EdgeInsets())
          .accessibilityLabel("Version \(Self.versionString)")
        NavigationLink(value: Route.send) { Label("Send", systemImage: "speaker.wave.3.fill") }
        NavigationLink(value: Route.listen) { Label("Listen", systemImage: "mic.fill") }
        NavigationLink(value: Route.settings) { Label("Settings", systemImage: "slider.horizontal.3") }
        NavigationLink(value: Route.log) { Label("Log", systemImage: "list.bullet.rectangle") }
        if timer.active {
          NavigationLink(value: Route.timer) { Label("Match Timer", systemImage: "timer") }
        }
      }
      .environment(\.defaultMinListRowHeight, 0)
      .navigationTitle("AudioSynch")
      .navigationDestination(for: Route.self) { route in
        switch route {
        case .send: SendView(path: $path)
        case .listen: ListenView(path: $path)
        case .settings: SettingsView()
        case .log: LogView()
        case .accept: AcceptView(path: $path)
        case .timer: TimerView(path: $path)
        }
      }
    }
  }
}
