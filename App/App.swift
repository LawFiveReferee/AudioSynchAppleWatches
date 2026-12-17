import SwiftUI

@main
struct AppDefinition: App {
  @State private var settings = AppSettings()
  @State private var timer = MatchTimer()
  @State private var log: AttemptLog = { let l = AttemptLog(); AttemptLogHub.log = l; return l }()
  @State private var health = AudioHealth()
  @State private var receiver = Receiver()
  @State private var transmitter = Transmitter()
  @State private var scaleTone = ScaleTone()
  @State private var tables = TableStore()

  var body: some Scene {
    WindowGroup {
      ContentView()
        .environment(settings).environment(timer).environment(log)
        .environment(health).environment(receiver).environment(transmitter).environment(scaleTone).environment(tables)
    }
  }
}
