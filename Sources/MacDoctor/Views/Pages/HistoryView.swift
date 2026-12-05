import MacDoctorCore
import SwiftUI

/// The page that lists what MacDoctor removed in the last 60 days, with a way to put Trash items
/// back.
struct HistoryView: View {
    let store: HistoryStore
    @State private var query = ""
    @State private var selection: Set<ActionEntry.ID> = []

    private func summary(_ entry: ActionEntry) -> String {
        let extra = entry.count - entry.names.count
        let names = entry.names.joined(separator: ", ")

        return extra > 0 ? "\(names) and \(extra) more" : names
    }

    private var shown: [ActionEntry] {
        store.log.entries.matching(query) { [summary($0), $0.page] }
    }

    /// The selected entries that still have something in the Trash to restore.
    private var restorable: [ActionEntry] {
        shown.filter { selection.contains($0.id) && !store.restorable($0).isEmpty }
    }

    private func putBack() {
        for entry in restorable {
            store.putBack(entry)
        }

        selection = []
    }

    var body: some View {
        VStack(spacing: 0) {
            table
            bar
        }
        .navigationTitle("History")
        .onChange(of: selection) { store.message = nil }
        .searchable(text: $query, prompt: "Search history")
        .toolbar { ScanActivityItem(isActive: false) }
    }

    private var table: some View {
        Table(shown, selection: $selection) {
            TableColumn("Name") { entry in
                Text(summary(entry)).lineLimit(1).truncationMode(.middle)
            }
            TableColumn("Page") { Text($0.page).foregroundStyle(.secondary) }.width(120)
            TableColumn("Action") { entry in
                Text(entry.kind == .trash ? "Moved to Trash" : "Deleted")
                    .foregroundStyle(.secondary)
            }
            .width(110)
            TableColumn("When") { entry in
                Text(entry.date.formatted(.relative(presentation: .named)))
                    .foregroundStyle(.secondary)
            }
            .width(120)
            TableColumn("Size") { entry in
                Text(formatBytes(entry.bytes)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(90)
        }
        .pageTable()
        .overlay {
            if shown.isEmpty {
                ContentUnavailableView("Nothing removed yet", systemImage: "clock")
            }
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: counted(shown.count, "action"),
                hint: "Select entries and put them back while the items are still in the Trash.",
                result: store.message)
            Spacer()
            Button("Put Back") { putBack() }
                .disabled(restorable.isEmpty)
        }
        .glassBar()
    }
}

#Preview("History") {
    let store = HistoryStore()
    store.log = ActionLog()
    store.log.record(
        ActionEntry(
            date: Date() - 3_600, page: "Downloads", kind: .trash, count: 2,
            bytes: 2_600_000_000, names: ["Installer.dmg", "archive.zip"]))
    store.log.record(
        ActionEntry(
            date: Date() - 90_000, page: "Clean", kind: .delete, count: 3, bytes: 2_200_000_000,
            names: ["org.example.Editor", "Example", "Helper"]))

    return HistoryView(store: store)
}
