import MacDoctorCore
import SwiftUI

/// The page that lists what MacDoctor removed in the last 60 days, with a way to put Trash items
/// back.
struct HistoryView: View {
    let store: HistoryStore
    @State private var query = ""

    private func summary(_ entry: ActionEntry) -> String {
        let extra = entry.count - entry.names.count
        let names = entry.names.joined(separator: ", ")

        return extra > 0 ? "\(names) and \(extra) more" : names
    }

    private var shown: [ActionEntry] {
        store.log.entries.matching(query) { [summary($0), $0.page] }
    }

    var body: some View {
        VStack(spacing: 0) {
            table
            bar
        }
        .navigationTitle("History")
        .searchable(text: $query, prompt: "Search history")
        .toolbar { ScanActivityItem(isActive: false) }
    }

    private var table: some View {
        Table(shown) {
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
            TableColumn("") { entry in
                if !store.restorable(entry).isEmpty {
                    Button("Put Back") { store.putBack(entry) }
                }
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
                hint: "Put Back works while the item is still in the Trash.",
                result: store.message)
            Spacer()
        }
        .glassBar()
    }
}
