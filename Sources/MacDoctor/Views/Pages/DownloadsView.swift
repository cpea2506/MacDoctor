import MacDoctorCore
import SwiftUI

/// The page that lists files in Downloads untouched for 90 days, with nothing preselected.
struct DownloadsView: View {
    let store: DownloadsStore
    @State private var selection: Set<DownloadItem.ID> = []
    @State private var query = ""
    @State private var kind: DownloadKind?

    /// Skips the confirmation because the Trash already lets the user undo the move.
    private func trashSelection() {
        let ids = selection
        selection = []
        Task { await store.trash(ids) }
    }

    private var shown: [DownloadItem] {
        store.rows.filter { kind == nil || $0.kind == kind }.matching(query) { [$0.path] }
    }

    private var selected: [DownloadItem] {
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
                ProgressView("Looking through Downloads…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Downloads")
        .searchable(text: $query, prompt: "Search downloads")
        .onChange(of: query) { selection.formIntersection(shown.map(\.id)) }
        .task { if store.scannedAt == nil { await store.scan() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Downloads",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selected.first.map { item in { revealInFinder(item.path) } },
                destructiveTitle: selected.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selected.isEmpty ? nil : { trashSelection() })
        )
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Kind", selection: $kind) {
                    Text("All").tag(DownloadKind?.none)
                    ForEach(DownloadKind.allCases, id: \.self) {
                        Text($0.rawValue).tag(DownloadKind?.some($0))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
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
            TableColumn("Kind") { Text($0.kind.rawValue).foregroundStyle(.secondary) }.width(90)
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
                    "Nothing older than \(DownloadsAudit.staleAfterDays) days",
                    systemImage: "checkmark.seal"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.background)
            }
        }
        .contextMenu(forSelectionType: DownloadItem.ID.self) { ids in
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
                    "Select what you no longer need. Shows files untouched for \(DownloadsAudit.staleAfterDays) days and macOS installers.",
                result: store.message)
            Spacer()
            Button(selected.isEmpty ? "Move to Trash…" : wording.button) { trashSelection() }
                .removalStyle(.trash)
                .disabled(selected.isEmpty)
        }
        .glassBar()
    }
}

#Preview("Downloads") {
    let store = DownloadsStore()
    store.rows = [
        DownloadItem(
            path: "/Users/example/Downloads/Installer.dmg", kind: .installers,
            bytes: 2_000_000_000, lastTouched: Date() - 17_000_000, lastOpened: nil),
        DownloadItem(
            path: "/Users/example/Downloads/archive.zip", kind: .archives, bytes: 600_000_000,
            lastTouched: Date() - 10_000_000, lastOpened: nil),
    ]
    store.scannedAt = Date()

    return DownloadsView(store: store)
}
