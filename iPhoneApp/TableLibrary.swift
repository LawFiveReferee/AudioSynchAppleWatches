import SwiftUI

/// The user's tables on the iPhone. Every change is saved and sent to the paired watch.
@Observable final class TableLibrary {
  var userTables: [DataTable] = [] {
    didSet { save(); TableSync.shared.push(userTables) }
  }
  var all: [DataTable] { DataTable.builtIns + userTables }

  init() {
    if let d = UserDefaults.standard.data(forKey: "userTables"),
       let t = try? JSONDecoder().decode([DataTable].self, from: d) { userTables = t }
    TableSync.shared.start()
    TableSync.shared.push(userTables)
  }

  func table(_ id: UUID) -> DataTable? { all.first { $0.id == id } }

  @discardableResult
  func addTable() -> DataTable {
    let t = DataTable(name: "New table", rows: [
      TableRow(label: "Clock", kind: .countUp),
      TableRow(label: "Note", value: ""),
    ])
    userTables.append(t); return t
  }

  @discardableResult
  func duplicate(_ source: DataTable) -> DataTable {
    var t = source
    t.id = UUID(); t.name = "Copy of \(source.name)"; t.isBuiltIn = false; t.isLaw5 = false
    t.rows = source.rows.map { var r = $0; r.id = UUID(); return r }
    userTables.append(t); return t
  }

  func delete(_ id: UUID) { userTables.removeAll { $0.id == id } }

  private func save() {
    if let d = try? JSONEncoder().encode(userTables) { UserDefaults.standard.set(d, forKey: "userTables") }
  }
}
