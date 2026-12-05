import MacDoctorCore
import SwiftUI

struct CleanView: View {
    /// What a clean can touch. One sentence, reused by the prompt and the scan.
    static let scope =
        "logs, caches of apps that are not running, Xcode build caches while Xcode is closed, and system-wide caches."

    let store: CleanStore
    @State private var showConfirm = false
    @State private var selection: Set<CleanTarget.ID> = []
    @State private var query = ""
    /// Nil shows every kind.
    @State private var kind: String?

    private var kinds: [String] {
        Array(Set(store.targets.map(\.kind))).sorted()
    }

    private var shown: [CleanTarget] {
        store.targets.filter { kind == nil || $0.kind == kind }
            .matching(query) { [$0.path.path] }
    }

    private var selected: [CleanTarget] {
        store.targets.filter { selection.contains($0.id) }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .delete,
            subject: RemovalWording.subject(
                count: selected.count, size: formatBytes(selected.reduce(0) { $0 + $1.bytes })))
    }

    private var showsScanPrompt: Bool {
        store.targets.isEmpty && (store.isScanning || store.scannedAt == nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.targets.isEmpty {
                emptyState
            } else {
                table
            }
            if !showsScanPrompt {
                footer
            }
        }
        .navigationTitle("Clean")
        .searchable(text: $query, prompt: "Search caches and logs")
        .onChange(of: query) { selection.formIntersection(shown.map(\.id)) }
        .onChange(of: kind) { selection.formIntersection(shown.map(\.id)) }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Scan for Caches",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selection.first.map { id in { reveal([id]) } },
                destructiveTitle: selection.isEmpty ? "Delete…" : wording.button,
                destructive: selection.isEmpty || store.isScanning
                    ? nil : { showConfirm = true })
        )
        .onChange(of: selection) { store.message = nil }
        .toolbar {
            if store.scannedAt != nil, kinds.count > 1 {
                ToolbarItem(placement: .principal) {
                    Picker("Kind", selection: $kind) {
                        Text("All").tag(String?.none)
                        ForEach(kinds, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.scan() }
                } label: {
                    if store.isScanning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(store.isScanning)
            }
        }
        .removalDialog(
            wording, isPresented: $showConfirm,
            details: "Apps rebuild caches as needed. System caches ask for your password."
        ) {
            let ids = selection
            selection = []
            Task { await store.clean(ids) }
        }
    }

    private var table: some View {
        Table(shown, selection: $selection) {
            TableColumn("Target") { target in
                HStack(spacing: 6) {
                    FileIconView(path: target.path.path, size: 14)
                    Text((target.path.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            TableColumn("Kind") { target in
                Text(target.kind).foregroundStyle(.secondary)
            }
            .width(110)
            TableColumn("Size") { target in
                Text(target.sizeText)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(100)
        }
        .pageTable()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: CleanTarget.ID.self) { ids in
            Button("Show in Finder") {
                reveal(ids)
            }
        } primaryAction: { ids in
            reveal(ids)
        }
    }

    @ViewBuilder private var emptyState: some View {
        if store.isScanning {
            ScanPromptView(
                icon: "trash",
                title: "Scanning…",
                message: "Measuring \(CleanView.scope)",
                isScanning: true,
                actionTitle: "Scan Now",
                action: {}
            )
        } else if store.scannedAt == nil {
            ScanPromptView(
                icon: "trash",
                title: "No scan yet",
                message:
                    "Finds \(CleanView.scope)",
                isScanning: false,
                actionTitle: "Scan Now",
                action: { Task { await store.scan() } }
            )
        } else {
            ContentUnavailableView("Nothing to clean", systemImage: "checkmark.seal")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func reveal(_ ids: Set<CleanTarget.ID>) {
        guard let id = ids.first, let target = store.targets.first(where: { $0.id == id })
        else {
            return
        }
        revealInFinder(target.path.path)
    }

    /// The one place to act: what is selected, and a clearly labelled button to delete it.
    private var footer: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: "\(shown.count) items · \(formatBytes(shown.reduce(0) { $0 + $1.bytes }))",
                hint:
                    "Select what to clear, or press ⌘A for all of it. Deleting is permanent. System caches ask for your password.",
                result: store.message)
            Spacer()
            if store.failedCount > 0 {
                StatusLabel(
                    "\(store.failedCount) could not be deleted",
                    symbol: "exclamationmark.triangle", tint: .orange
                )
                .font(.callout)
                .help("They are in use or protected. Quit the app that owns them and scan again.")
            }
            if let freed = store.freedMB {
                Label("Freed \(freed) MB", systemImage: "sparkles")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Button {
                showConfirm = true
            } label: {
                Label(selection.isEmpty ? "Delete…" : wording.button, systemImage: "trash")
            }
            .removalStyle(.delete)
            .disabled(selection.isEmpty || store.isScanning)
        }
        .glassBar()
    }
}
