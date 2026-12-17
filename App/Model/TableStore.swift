import SwiftUI

/// The tables this watch can send: the built-in ones plus whatever the iPhone last synced.
@Observable final class TableStore {
  var userTables: [DataTable] = [] { didSet { save() } }
  var all: [DataTable] { DataTable.builtIns + userTables }

  init() {
    if let d = UserDefaults.standard.data(forKey: "userTables"),
       let t = try? JSONDecoder().decode([DataTable].self, from: d) { userTables = t }
    TableSync.shared.onTables = { [weak self] tables in self?.userTables = tables }
    TableSync.shared.start()
  }

  func table(id: String) -> DataTable {
    all.first { $0.id.uuidString == id } ?? .law5
  }

  private func save() {
    if let d = try? JSONEncoder().encode(userTables) { UserDefaults.standard.set(d, forKey: "userTables") }
  }
}
