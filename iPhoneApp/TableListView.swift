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

        watchSections

        AboutSection()
      }
      .navigationTitle("AudioSync")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button("New Table", systemImage: "plus") { path.append(library.addTable().id) }
        }
      }
      .navigationDestination(for: UUID.self) { TableEditorView(tableID: $0, path: $path) }
    }
  }

  // MARK: Apple Watches

  /// The active (paired) watch first, then every other watch that has reported in.
  private var activeWatch: WatchInfo? { sync.watches.first { $0.id == sync.activeWatchID } }
  private var otherWatches: [WatchInfo] { sync.watches.filter { $0.id != sync.activeWatchID } }

  @ViewBuilder private var watchSections: some View {
    if let w = activeWatch {
      Section { activeRows(w) } header: { watchHeader(w, badge: "Active", color: .green) }
    } else if sync.paired {
      Section {
        LabeledContent("Status", value: sync.watchAppInstalled ? "Paired, app installed" : "Paired, app not installed")
        Text("Open AudioSync on the watch once to show its name and app version here.")
          .font(.footnote).foregroundStyle(.secondary)
      } header: { watchHeader(nil, badge: "Active", color: .green) }
    }
    ForEach(otherWatches) { w in
      Section {
        LabeledContent("Status") { Text("Not paired").foregroundStyle(.orange) }
          .swipeActions { Button("Forget", role: .destructive) { sync.forget(w.id) } }
        LabeledContent("App version", value: w.versionText)
      } header: { watchHeader(w, badge: "Inactive", color: .secondary) }
    }
    if !sync.paired && sync.watches.isEmpty {
      Section("Apple Watch") { LabeledContent("Status", value: "No watch paired") }
    }
    if !sync.watches.isEmpty || sync.paired {
      Section {} footer: {
        Text("The iPhone can only see the watch that is paired now. Other watches are remembered from the last time they reported in, so their app version may be out of date. Swipe a watch that is not paired to forget it.")
      }
    }
  }

  @ViewBuilder private func activeRows(_ w: WatchInfo) -> some View {
    LabeledContent("Status") {
      Text(sync.watchAppInstalled ? "Paired, app installed" : "Paired, app not installed")
        .foregroundStyle(sync.watchAppInstalled ? Color.primary : Color.orange)
    }
    if sync.watchAppInstalled {
      LabeledContent("Connection") {
        Text(sync.reachable ? "Reachable now" : "Not reachable").foregroundStyle(sync.reachable ? .green : .secondary)
      }
    }
    LabeledContent("App version", value: w.versionText)
  }

  private func watchHeader(_ w: WatchInfo?, badge: String, color: Color) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack {
        Label(w?.title ?? "Apple Watch", systemImage: "applewatch").font(.headline).foregroundStyle(.primary)
        Spacer()
        Text(badge).font(.caption.weight(.semibold)).foregroundStyle(color)
      }
      if let w, !w.subtitle.isEmpty { Text(w.subtitle).font(.footnote).foregroundStyle(.secondary) }
    }
    .textCase(nil)
    .accessibilityElement(children: .combine)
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
      Text("AudioSync Apple Watches is an experiment that sends data between two Apple Watches using sound. Open the app on your watch to send or listen.")
    }
  }
}
