import SwiftUI

struct TableEditorView: View {
  let tableID: UUID
  @Binding var path: [UUID]
  @Environment(TableLibrary.self) private var library

  private var index: Int? { library.userTables.firstIndex { $0.id == tableID } }

  var body: some View {
    if let i = index {
      editor(Bindable(library).userTables[i])
    } else if let t = library.table(tableID) {
      readOnly(t)
    } else {
      ContentUnavailableView("Table not found", systemImage: "tablecells")
    }
  }

  // MARK: Editable table

  private func editor(_ table: Binding<DataTable>) -> some View {
    List {
      Section("Name") { TextField("Table name", text: table.name) }

      Section {
        HStack {
          Text("Label").frame(maxWidth: .infinity, alignment: .leading)
          Text("Value").frame(maxWidth: .infinity, alignment: .leading)
          Color.clear.frame(width: 28, height: 1)
        }
        .font(.caption.bold()).foregroundStyle(.secondary)
        .listRowBackground(Color.clear)
        ForEach(table.rows) { $row in RowEditor(row: $row) }
          .onDelete { table.wrappedValue.rows.remove(atOffsets: $0) }
          .onMove { table.wrappedValue.rows.move(fromOffsets: $0, toOffset: $1) }
        Button("Add Row", systemImage: "plus.circle.fill") { table.wrappedValue.rows.append(TableRow()) }
      } header: { Text("Rows") } footer: {
        Text("Timer rows always go first. The first timer is the main clock on the watch and the second is the secondary clock. With no timer, the watch shows the time of day and the date. Tap the icon on a row to change its type.")
      }

      Section("Size") { SizeSummary(table: table.wrappedValue) }

      Section {
        Button("Duplicate", systemImage: "plus.square.on.square") { path = [library.duplicate(table.wrappedValue).id] }
        Button("Delete Table", systemImage: "trash", role: .destructive) { path = []; library.delete(tableID) }
      }
    }
    .navigationTitle(table.wrappedValue.name.isEmpty ? "Table" : table.wrappedValue.name)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement: .primaryAction) { EditButton() } }
  }

  // MARK: Built-in table

  private func readOnly(_ t: DataTable) -> some View {
    List {
      if t.isLaw5 {
        Section {
          Text("This is the default. It sends the Law 5 settings and match state. Choose the format and scenario on the watch's Send screen.")
        }
      } else {
        Section("Rows") {
          ForEach(t.rows) { r in
            LabeledContent(r.label) {
              Text(r.kind == .text ? r.value : timerText(r))
            }
          }
        }
        Section("Size") { SizeSummary(table: t) }
      }
      Section {
        Button("Duplicate to Edit", systemImage: "plus.square.on.square") {
          if t.isLaw5 { path = [library.addTable().id] } else { path = [library.duplicate(t).id] }
        }
      } footer: { Text("Built-in tables can't be changed.") }
    }
    .navigationTitle(t.name)
    .navigationBarTitleDisplayMode(.inline)
  }

  private func timerText(_ r: TableRow) -> String {
    (r.kind == .countDown ? "Count down " : "Count up ") + (r.lengthMin > 0 ? "\(r.lengthMin) min" : "(no length)")
  }
}

private struct RowEditor: View {
  @Binding var row: TableRow

  var body: some View {
    HStack(spacing: 8) {
      TextField("Label", text: $row.label)
        .frame(maxWidth: .infinity, alignment: .leading)
      Group {
        if row.kind == .text {
          TextField("Value", text: $row.value)
        } else {
          Stepper(value: $row.lengthMin, in: 0...600) {
            Text(row.lengthMin == 0 ? "No length" : "\(row.lengthMin) min").font(.subheadline)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Menu {
        Picker("Type", selection: $row.kind) {
          ForEach(TableRow.Kind.allCases) { Text($0.rawValue).tag($0) }
        }
      } label: {
        Image(systemName: row.kind == .text ? "textformat" : "timer").frame(width: 28)
      }
      .accessibilityLabel("Row type: \(row.kind.rawValue)")
    }
  }
}

private struct SizeSummary: View {
  let table: DataTable
  var body: some View {
    let e = table.estimate()
    VStack(alignment: .leading, spacing: 4) {
      Text("\(table.resolve(nowMs: 0).count) rows · \(e.payloadBytes) of \(Law5Framing.maxPayload) bytes")
      Text("About \(Int(e.secondsPerCopy.rounded())) seconds per copy at the default speed. The watch sends each table twice.")
        .font(.footnote).foregroundStyle(.secondary)
      if e.tooLarge { Label("Too large to send. Shorten labels or values, or remove rows.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.footnote) }
      else if e.tooManyRows { Label("Too many rows (max \(Law5TablePacket.maxRows)).", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.footnote) }
      else if e.secondsPerCopy > 20 { Label("This will take a while to send. Shorter text is faster.", systemImage: "clock.badge.exclamationmark").foregroundStyle(.orange).font(.footnote) }
    }
  }
}
