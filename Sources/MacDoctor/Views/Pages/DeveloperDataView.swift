import MacDoctorCore
import SwiftUI

/// The page that lists old Xcode and device data. Backups are only listed, never removed,
/// and nothing is preselected.
struct DeveloperDataView: View {
    let store: DeveloperStore
    @State private var selection: Set<DeveloperItem.ID> = []
    @State private var query = ""
    @State private var pending: Reclaim?
    @State private var kind: DeveloperDataKind?

    /// Skips the confirmation because the Trash already lets the user undo the move.
    private func trashSelection() {
        let ids = selection
        selection = []
        Task { await store.trash(ids) }
    }

    private var shown: [DeveloperItem] {
        store.rows.filter {
            kind == nil || $0.kind == kind || (kind == .buildFolders && $0.kind == .packageCaches)
        }
        .matching(query) { [$0.path, $0.detail ?? ""] }
    }

    /// The selection that can go to the Trash, which leaves out backups.
    private var removable: [DeveloperItem] {
        store.rows.filter { selection.contains($0.id) && $0.movesToTrash }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: removable.count, size: formatBytes(removable.reduce(0) { $0 + $1.bytes })))
    }

    /// A removal that goes through a tool and cannot be undone.
    private enum Reclaim: Identifiable {
        case simulators
        case runtime(SimulatorRuntime)
        case dockerCache
        case dockerImages

        var id: String {
            switch self {
            case .simulators: "simulators"
            case .runtime(let runtime): runtime.id
            case .dockerCache: "dockerCache"
            case .dockerImages: "dockerImages"
            }
        }
    }

    private func wording(for reclaim: Reclaim) -> RemovalWording {
        switch reclaim {
        case .simulators:
            RemovalWording(
                .delete,
                subject: RemovalWording.subject(
                    count: store.unavailableSimulators, singular: "simulator",
                    plural: "simulators"))
        case .runtime(let runtime):
            RemovalWording(
                .delete, subject: "the \(runtime.name) simulator (\(formatBytes(runtime.bytes)))")
        case .dockerCache:
            RemovalWording(
                .delete,
                subject: "the Docker build cache (up to \(formatBytes(store.dockerBuildCache)))")
        case .dockerImages:
            RemovalWording(
                .delete,
                subject:
                    "dangling Docker images (up to \(formatBytes(store.dockerDanglingImages)))")
        }
    }

    private func details(for reclaim: Reclaim) -> String {
        switch reclaim {
        case .simulators: "They do not work with the Xcode you have selected."
        case .runtime:
            "Simulators that use it stop working. Xcode can download it again."
        case .dockerCache: "Docker rebuilds it when needed. Containers and volumes are not touched."
        case .dockerImages: "Images that no tag points to. Containers and volumes are not touched."
        }
    }

    private func run(_ reclaim: Reclaim) {
        Task {
            switch reclaim {
            case .simulators: await store.deleteUnavailableSimulators()
            case .runtime(let runtime): await store.delete(runtime)
            case .dockerCache: await store.prune(.buildCache)
            case .dockerImages: await store.prune(.images)
            }
        }
    }

    private var hasReclaim: Bool {
        store.unavailableSimulators > 0 || !store.unusedRuntimes.isEmpty
            || store.dockerBuildCache > 0
            || store.dockerDanglingImages > 0
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.scannedAt == nil {
                ProgressView("Looking for old developer data…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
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
                destructive: removable.isEmpty ? nil : { trashSelection() })
        )
        .removalDialog(
            pending.map(wording(for:)) ?? RemovalWording(.delete, subject: "item"),
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            details: pending.map(details(for:)) ?? ""
        ) {
            if let pending { run(pending) }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Kind", selection: $kind) {
                    Text("All").tag(DeveloperDataKind?.none)
                    ForEach(
                        [DeveloperDataKind.deviceSupport, .archives, .buildFolders, .backups],
                        id: \.self
                    ) {
                        Text($0.shortName).tag(DeveloperDataKind?.some($0))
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
            TableColumn("Kind") { Text($0.kind.rawValue).foregroundStyle(.secondary) }.width(120)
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
                    "Select items to trash. iPhone backups are only listed: remove them in Finder under Manage Backups.",
                result: store.message)
            Spacer()
            if hasReclaim {
                Menu("Tools") {
                    if store.unavailableSimulators > 0 {
                        Button(wording(for: .simulators).button) { pending = .simulators }
                    }

                    ForEach(store.unusedRuntimes) { runtime in
                        Button(wording(for: .runtime(runtime)).button) {
                            pending = .runtime(runtime)
                        }
                    }

                    if store.dockerBuildCache > 0 {
                        Button(wording(for: .dockerCache).button) { pending = .dockerCache }
                    }

                    if store.dockerDanglingImages > 0 {
                        Button(wording(for: .dockerImages).button) { pending = .dockerImages }
                    }
                }
                .fixedSize()
            }

            Button(removable.isEmpty ? "Move to Trash…" : wording.button) { trashSelection() }
                .removalStyle(.trash)
                .disabled(removable.isEmpty)
        }
        .glassBar()
    }
}

extension DeveloperDataKind {
    /// The short name that fits five toolbar segments at the minimum window width.
    fileprivate var shortName: String {
        switch self {
        case .deviceSupport: "Devices"
        case .buildFolders: "Caches"
        case .backups: "Backups"
        default: rawValue
        }
    }
}

#Preview("Developer Data") {
    let store = DeveloperStore()
    store.rows = [
        DeveloperItem(
            path: "/Users/example/Library/Developer/Xcode/DerivedData/Example-abc",
            kind: .buildFolders, bytes: 6_000_000_000, modified: Date() - 3_000_000,
            detail: "DerivedData"),
        DeveloperItem(
            path: "/Users/example/Library/Developer/Xcode/Archives/Example.xcarchive",
            kind: .archives, bytes: 900_000_000, modified: Date() - 26_000_000, detail: nil),
    ]
    store.dockerBuildCache = 3_000_000_000
    store.scannedAt = Date()

    return DeveloperDataView(store: store)
}
