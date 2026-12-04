import MacDoctorCore
import SwiftUI

/// Settings, caches and data in ~/Library named after apps that can no longer be found.
struct LeftoversView: View {
    let store: LeftoversStore
    @State private var selection: Set<LeftoverItem.ID> = []
    @State private var query = ""
    /// Nil shows every kind.
    @State private var kind: String?

    private var kinds: [String] {
        Array(Set(store.rows.map(\.kind))).sorted()
    }

    private var wording: RemovalWording {
        let size = store.rows.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.bytes }
        return RemovalWording(
            .trash,
            subject: RemovalWording.subject(count: selection.count, size: formatBytes(size)))
    }

    /// Moves the selection to the Trash at once: the Trash is the undo, so no alert asks first.
    private func trashSelection() {
        let ids = selection
        selection = []
        Task { await store.trash(ids) }
    }

    private var shown: [LeftoverItem] {
        store.rows.filter { kind == nil || $0.kind == kind }
            .matching(query) { [$0.path, $0.bundleID] }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.scannedAt == nil {
                ScanPromptView(
                    icon: "tray.full",
                    title: store.isScanning ? "Looking for leftovers…" : "App leftovers",
                    message:
                        "Finds settings, caches and data in your Library that belong to apps that are no longer installed.",
                    isScanning: store.isScanning,
                    actionTitle: "Scan for Leftovers",
                    action: { Task { await store.scan() } })
            } else {
                Table(shown, selection: $selection) {
                    TableColumn("Item") { item in
                        HStack(spacing: 6) {
                            FileIconView(path: item.path, size: 16)
                            Text((item.path as NSString).lastPathComponent)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    TableColumn("Kind") { Text($0.kind).foregroundStyle(.secondary) }.width(100)
                    TableColumn("Size") { item in
                        Text(formatBytes(item.bytes)).monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(90)
                }
                .pageTable()
                .overlay {
                    if shown.isEmpty {
                        ContentUnavailableView("No leftovers found", systemImage: "checkmark.seal")
                    }
                }
                .contextMenu(forSelectionType: LeftoverItem.ID.self) { ids in
                    if let path = ids.first {
                        Button("Show in Finder") { revealInFinder(path) }
                    }
                } primaryAction: { ids in
                    if let path = ids.first { revealInFinder(path) }
                }
                bar
            }
        }
        .navigationTitle("Leftovers")
        .searchable(text: $query, prompt: "Search")
        .onChange(of: query) { selection.formIntersection(shown.map(\.id)) }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Scan for Leftovers",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selection.first.map { path in { revealInFinder(path) } },
                destructiveTitle: selection.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selection.isEmpty ? nil : { trashSelection() })
        )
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
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(store.isScanning)
            }
        }
    }

    private var bar: some View {
        let total = shown.reduce(0) { $0 + $1.bytes }
        return HStack(spacing: 16) {
            BarSummary(
                title: "\(shown.count) items · \(formatBytes(total))",
                hint: "Select items, or press ⌘A for all of them, then move them to the Trash.",
                result: store.message)
            Spacer()
            Button(selection.isEmpty ? "Move to Trash…" : wording.button) { trashSelection() }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(selection.isEmpty)
        }
        .glassBar()
    }
}
