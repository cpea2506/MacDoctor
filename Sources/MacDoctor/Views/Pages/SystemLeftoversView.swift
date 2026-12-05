import MacDoctorCore
import SwiftUI

/// The page that lists kernel extensions and privileged helpers whose app is gone. Anything
/// that shares a vendor with an installed or running app is left out.
struct SystemLeftoversView: View {
    let store: SystemLeftoversStore
    @State private var selection: Set<SystemLeftover.ID> = []
    @State private var query = ""

    /// Skips the confirmation because the administrator password prompt already confirms.
    private func removeSelection() {
        let ids = selection
        selection = []
        Task { await store.remove(ids) }
    }

    private var rows: [SystemLeftover] {
        store.rows.matching(query) { [$0.path, $0.bundleID] }
    }

    private var selected: [SystemLeftover] {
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
                ProgressView("Looking through system folders…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("System Leftovers")
        .searchable(text: $query, prompt: "Search system leftovers")
        .onChange(of: query) { selection.formIntersection(rows.map(\.id)) }
        .task { if store.scannedAt == nil { await store.scan() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan System Folders",
                scan: store.isScanning
                    ? nil : { Task { await store.scan() } },
                showInFinder: selected.first.map { item in { revealInFinder(item.path) } },
                destructiveTitle: selected.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selected.isEmpty ? nil : { removeSelection() })
        )
        .toolbar {
            ScanActivityItem(isActive: store.isScanning)
        }
    }

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn("Item") { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text((item.path as NSString).lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(item.bundleID).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            TableColumn("Kind") { Text($0.kind.rawValue).foregroundStyle(.secondary) }.width(130)
            TableColumn("Size") { item in
                Text(formatBytes(item.bytes)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(90)
        }
        .pageTable()
        .overlay {
            if store.rows.isEmpty {
                ContentUnavailableView("No system leftovers found", systemImage: "checkmark.seal")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
            }
        }
        .contextMenu(forSelectionType: SystemLeftover.ID.self) { ids in
            if let path = ids.first {
                ShowInFinderButton(path: path)
            }
        } primaryAction: { ids in
            if let path = ids.first { revealInFinder(path) }
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: "\(store.rows.count) items",
                hint:
                    "Select an item, then move it to the Trash. Only items with no installed or running app are listed.",
                result: store.message)
            Spacer()
            Button(selected.isEmpty ? "Move to Trash…" : wording.button) { removeSelection() }
                .removalStyle(.trash)
                .disabled(selected.isEmpty)
        }
        .glassBar()
    }
}

#Preview("System Leftovers") {
    let store = SystemLeftoversStore()
    store.rows = [
        SystemLeftover(
            path: "/Library/PrivilegedHelperTools/org.example.helper", kind: .privilegedHelper,
            bundleID: "org.example.helper", bytes: 2_000_000,
            launchDaemonPlist: "/Library/LaunchDaemons/org.example.helper.plist")
    ]
    store.scannedAt = Date()

    return SystemLeftoversView(store: store)
}
