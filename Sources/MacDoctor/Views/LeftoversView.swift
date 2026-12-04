import MacDoctorCore
import SwiftUI

/// Settings, caches and data in ~/Library named after apps that can no longer be found.
struct LeftoversView: View {
    let model: SystemModel
    @State private var selection: Set<LeftoverItem.ID> = []
    @State private var confirmTrash = false
    /// Nil shows every kind.
    @State private var kind: String?

    private var kinds: [String] {
        Array(Set(model.leftovers.map(\.kind))).sorted()
    }

    private var shown: [LeftoverItem] {
        model.leftovers.filter { kind == nil || $0.kind == kind }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.leftoversScannedAt == nil {
                ScanPromptView(
                    icon: "tray.full",
                    title: model.isScanningLeftovers ? "Looking for leftovers…" : "App leftovers",
                    message:
                        "Finds settings, caches and data in your Library that belong to apps that are no longer installed.",
                    isScanning: model.isScanningLeftovers,
                    actionTitle: "Scan for Leftovers",
                    action: { Task { await model.scanLeftovers() } })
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
                .tableStyle(.inset(alternatesRowBackgrounds: true))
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
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Scan for Leftovers",
                scan: model.isScanningLeftovers ? nil : { Task { await model.scanLeftovers() } },
                showInFinder: selection.first.map { path in { revealInFinder(path) } },
                destructiveTitle: "Move \(selection.count) to Trash…",
                destructive: selection.isEmpty ? nil : { confirmTrash = true })
        )
        .toolbar {
            if model.leftoversScannedAt != nil, kinds.count > 1 {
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
                    Task { await model.scanLeftovers() }
                } label: {
                    if model.isScanningLeftovers {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(model.isScanningLeftovers)
            }
        }
        .confirmationDialog(
            "Move \(selection.count) items to the Trash?", isPresented: $confirmTrash,
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                let ids = selection
                selection = []
                Task { await model.trashLeftovers(ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "You can put them back from the Trash. An app that is still installed but was not found would recreate its settings."
            )
        }
    }

    private var bar: some View {
        let total = shown.reduce(0) { $0 + $1.bytes }
        return HStack(spacing: 16) {
            Text("\(shown.count) items · \(formatBytes(total))")
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(model.leftoversMessage ?? "Select items, or press ⌘A for all of them.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Move \(selection.count) to Trash…") { confirmTrash = true }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(selection.isEmpty)
        }
        .glassBar()
    }
}
