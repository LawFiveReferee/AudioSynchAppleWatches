import SwiftUI

/// iPhone companion: build the data tables the watches send, and carry the watch app (TestFlight).
@main
struct AudioSynchCompanionApp: App {
  @State private var library = TableLibrary()
  var body: some Scene {
    WindowGroup { TableListView().environment(library) }
  }
}
