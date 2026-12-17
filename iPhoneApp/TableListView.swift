import SwiftUI

struct TableListView: View {
  @Environment(TableLibrary.self) private var library
  @State private var sync = TableSync.shared
  @State private var path: [UUID] = []

  var body: some View {
    NavigationStack(path: $path) {
      List {
        Section {
          ForEach(library.all) { t in
            NavigationLink(value: t.id) {
              VStack(alignment: .leading, spacing: 2) {
                Text(t.name)
                Text(subtitle(t)).font(.footnote).foregroundStyle(.secondary)
              }
            }
            .deleteDisabled(t.isBuiltIn)
          }
          .onDelete { offsets in
            let all = library.all
            for i in offsets where !all[i].isBuiltIn { library.delete(all[i].id) }
          }
        } header: { Text("Tables") } footer: {
          Text("The watch sends the table you pick on its Send screen, and the receiving watch shows your labels and values.")
        }

        Section("Apple Watch") {
          LabeledContent("Paired", value: sync.paired ? "Yes" : "No")
          LabeledContent("Watch app installed", value: sync.watchAppInstalled ? "Yes" : "No")
          LabeledContent("Tables last sent", value: sync.lastPushed.map { $0.formatted(date: .omitted, time: .standard) } ?? "Not yet")
          if let e = sync.lastError { Text(e).font(.footnote).foregroundStyle(.red) }
        }

        AboutSection()
      }
      .navigationTitle("AudioSynch")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button("New Table", systemImage: "plus") { path.append(library.addTable().id) }
        }
      }
      .navigationDestination(for: UUID.self) { TableEditorView(tableID: $0, path: $path) }
    }
  }

  private func subtitle(_ t: DataTable) -> String {
    if t.isLaw5 { return "Built in · Law 5 settings and match state" }
    let n = t.rows.filter { !$0.isBlank }.count
    return (t.isBuiltIn ? "Built in · " : "") + "\(n) row\(n == 1 ? "" : "s")"
  }
}

struct AboutSection: View {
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
    Section {
      LabeledContent("Version", value: "\(version) (build \(build))")
      LabeledContent("Built", value: builtAt)
    } header: { Text("About") } footer: {
      Text("AudioSynch Apple Watches is an experiment that sends data between two Apple Watches using sound. Open the app on your watch to send or listen.")
    }
  }
}
