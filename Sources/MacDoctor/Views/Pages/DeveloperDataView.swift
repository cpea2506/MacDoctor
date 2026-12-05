import MacDoctorCore
import SwiftUI

/// Old Xcode and device data: device support and archives that can be moved to the Trash,
/// unavailable simulators that can be deleted, and iPhone backups, which are only listed. Nothing is preselected.
struct DeveloperDataView: View {
    let store: DeveloperStore
    @State private var selection: Set<DeveloperItem.ID> = []
    @State private var query = ""
    @State private var confirmSimulators = false
    @State private var kind: DeveloperDataKind?

    /// Moves the selection to the Trash at once: the Trash is the undo, so no alert asks first.
    private func trashSelection() {
        let ids = selection
        selection = []
        Task { await store.trash(ids) }
    }

    private var shown: [DeveloperItem] {
        store.rows
            .filter {
                kind == nil || $0.kind == kind
                    || (kind == .buildFolders && $0.kind == .packageCaches)
            }
            .matching(query) { [$0.path, $0.detail ?? ""] }
    }

    /// The selection that can go to the Trash. Backups in the selection are ignored.
    private var removable: [DeveloperItem] {
        store.rows.filter { selection.contains($0.id) && $0.movesToTrash }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: removable.count,
                size: formatBytes(removable.reduce(0) { $0 + $1.bytes })
            )
        )
    }

    private var simulatorWording: RemovalWording {
        RemovalWording(
            .delete,
            subject: RemovalWording.subject(
                count: store.unavailableSimulators,
                singular: "simulator",
                plural: "simulators"
            )
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.scannedAt == nil {
                ProgressView("Looking for old developer data…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            else {
                table
                bar
            }
        }
        .navigationTitle("Developer Data")
        .searchable(text: $query, prompt: "Search developer data")
        .onChange(of: query) { selection.formIntersection(shown.map(\.id)) }
        .task { if store.scannedAt == nil { await store.scan() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Developer Data",
                scan: store.isScanning
                    ? nil : { Task { await store.scan() } },
                showInFinder: selection.first.map { path in { revealInFinder(path) } },
                destructiveTitle: removable.isEmpty ? "Move to Trash…" : wording.button,
                destructive: removable.isEmpty ? nil : { trashSelection() }
            )
        )
        .removalDialog(
            simulatorWording,
            isPresented: $confirmSimulators,
            details: "They do not work with the Xcode you have selected."
        ) {
            Task { await store.deleteUnavailableSimulators() }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Kind", selection: $kind) {
                    Text("All").tag(DeveloperDataKind?.none)
                    ForEach(
                        [
                            DeveloperDataKind.deviceSupport, .archives, .buildFolders,
                            .backups,
                        ],
                        id: \.self
                    ) {
                        Text($0.shortName).tag(DeveloperDataKind?.some($0))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                if store.isScanning {
                    ProgressView().controlSize(.small)
                }
            }
        }
    }

    private var table: some View {
        Table(shown, selection: $selection) {
            TableColumn("Name") { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(
                            item.kind == .backups
                                ? (item.detail ?? "Backup")
                                : (item.path as NSString).lastPathComponent
                        )
                        .lineLimit(1)
                        .truncationMode(.middle)
                        if item.kind != .backups, let detail = item.detail {
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            TableColumn("Kind") { Text($0.kind.rawValue).foregroundStyle(.secondary) }
                .width(120)
            TableColumn("Last Modified") { item in
                Text(item.modified?.formatted(.relative(presentation: .named)) ?? "—")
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
                ContentUnavailableView("Nothing to review", systemImage: "checkmark.seal")
            }
        }
        .contextMenu(forSelectionType: DeveloperItem.ID.self) { ids in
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
                title:
                    "\(shown.count) items · \(formatBytes(shown.reduce(0) { $0 + $1.bytes }))",
                hint:
                    "Select items to trash. iPhone backups are only listed: remove them in Finder under Manage Backups.",
                result: store.message
            )
            Spacer()
            if store.unavailableSimulators > 0 {
                Button(simulatorWording.button) { confirmSimulators = true }
                    .tint(.red)
            }
            Button(removable.isEmpty ? "Move to Trash…" : wording.button) {
                trashSelection()
            }
            .removalStyle(.trash)
            .disabled(removable.isEmpty)
        }
        .glassBar()
    }
}

extension DeveloperDataKind {
    /// Short enough for five segments in the toolbar at the minimum window width.
    fileprivate var shortName: String {
        switch self {
        case .deviceSupport: "Devices"
        case .buildFolders: "Caches"
        case .backups: "Backups"
        default: rawValue
        }
    }
}
