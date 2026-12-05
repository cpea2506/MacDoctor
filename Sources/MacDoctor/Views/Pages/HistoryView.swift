import MacDoctorCore
import SwiftUI

/// What MacDoctor removed in the last 60 days, with a way to put Trash items back.
struct HistoryView: View {
    let store: HistoryStore

    private func summary(_ entry: ActionEntry) -> String {
        let extra = entry.count - entry.names.count
        let names = entry.names.joined(separator: ", ")

        return extra > 0 ? "\(names) and \(extra) more" : names
    }

    var body: some View {
        VStack(spacing: 0) {
            List(store.log.entries) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(summary(entry)).lineLimit(1).truncationMode(.middle)
                        Text(
                            "\(entry.page) · \(entry.kind == .trash ? "Moved to the Trash" : "Deleted") · "
                                + "\(formatBytes(entry.bytes)) · "
                                + entry.date.formatted(date: .abbreviated, time: .shortened)
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !store.restorable(entry).isEmpty {
                        Button("Put Back") { store.putBack(entry) }
                    }
                }
            }
            .overlay {
                if store.log.entries.isEmpty {
                    ContentUnavailableView("Nothing removed yet", systemImage: "clock")
                }
            }
            HStack {
                BarSummary(
                    title: counted(store.log.entries.count, "action"),
                    hint: "Put Back works while the item is still in the Trash.",
                    result: store.message)
                Spacer()
            }
            .glassBar()
        }
        .navigationTitle("History")
        .toolbar { ScanActivityItem(isActive: false) }
    }
}
