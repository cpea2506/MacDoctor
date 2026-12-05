import MacDoctorCore
import SwiftUI

/// The page that lists big files untouched for a year, with nothing preselected.
struct LargeOldView: View {
    let store: LargeOldStore
    @State private var selection: Set<LargeFile.ID> = []
    @State private var query = ""

    /// Skips the confirmation because the Trash already lets the user undo the move.
    private func trashSelection() {
        let ids = selection
        selection = []
        Task { await store.trash(ids) }
    }

    private var shown: [LargeFile] {
        store.rows.matching(query) { [$0.path] }
    }

    private var selected: [LargeFile] {
        store.rows.filter { selection.contains($0.id) }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: selected.count, size: formatBytes(selected.reduce(0) { $0 + $1.bytes })))
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.scannedAt == nil {
                ProgressView("Asking Spotlight for big files…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Large & Old")
        .searchable(text: $query, prompt: "Search files")
        .onChange(of: query) { selection.formIntersection(shown.map(\.id)) }
        .task { if store.scannedAt == nil { await store.scan() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Large & Old",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selected.first.map { item in { revealInFinder(item.path) } },
                destructiveTitle: selected.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selected.isEmpty ? nil : { trashSelection() })
        )
        .toolbar {
            ScanActivityItem(isActive: store.isScanning)
        }
    }

    private var table: some View {
        Table(shown, selection: $selection) {
            TableColumn("Name") { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 16)
                    Text((item.path as NSString).lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            TableColumn("Last Touched") { item in
                Text(item.lastTouched.formatted(.relative(presentation: .named)))
                    .foregroundStyle(.secondary)
            }
            .width(120)
            TableColumn("Size") { item in
                Text(formatBytes(item.bytes)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(90)
        }
        .pageTable()
        .overlay {
            if shown.isEmpty {
                ContentUnavailableView(
                    "No big file is older than a year",
                    systemImage: "checkmark.seal"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.background)
            }
        }
        .contextMenu(forSelectionType: LargeFile.ID.self) { ids in
            if let path = ids.first {
                ShowInFinderButton(path: path)
                NeverSuggestButton(paths: Array(ids), hide: store.hideIgnored)
            }
        } primaryAction: { ids in
            if let path = ids.first { revealInFinder(path) }
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: "\(shown.count) items · \(formatBytes(shown.reduce(0) { $0 + $1.bytes }))",
                hint:
                    "Select what you no longer need. Lists files over 100 MB untouched for a year, as Spotlight sees them.",
                result: store.message)
            Spacer()
            Button(selected.isEmpty ? "Move to Trash…" : wording.button) { trashSelection() }
                .removalStyle(.trash)
                .disabled(selected.isEmpty)
        }
        .glassBar()
    }
}

#Preview("Large & Old") {
    let store = LargeOldStore()
    store.rows = [
        LargeFile(
            path: "/Users/example/Movies/old-capture.mov", bytes: 3_000_000_000,
            lastTouched: Date() - 43_000_000),
        LargeFile(
            path: "/Users/example/Projects/backup.sparseimage", bytes: 1_200_000_000,
            lastTouched: Date() - 60_000_000),
    ]
    store.scannedAt = Date()

    return LargeOldView(store: store)
}
