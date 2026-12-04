import MacDoctorCore
import SwiftUI

/// Kernel extensions and privileged helpers whose app is gone. Nothing is selected for you, and
/// anything that shares a vendor with an installed or running app is left out.
struct SystemLeftoversView: View {
    let model: SystemModel
    @State private var selection: Set<SystemLeftover.ID> = []
    @State private var confirmRemoval = false

    private var selected: [SystemLeftover] {
        model.systemLeftovers.filter { selection.contains($0.id) }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: selected.count, size: formatBytes(selected.reduce(0) { $0 + $1.bytes })))
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.systemLeftoversScannedAt == nil {
                ProgressView("Looking through system folders…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("System Leftovers")
        .task { if model.systemLeftoversScannedAt == nil { await model.scanSystemLeftovers() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan System Folders",
                scan: model.isScanningSystemLeftovers
                    ? nil : { Task { await model.scanSystemLeftovers() } },
                showInFinder: selected.first.map { item in { revealInFinder(item.path) } },
                destructiveTitle: selected.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selected.isEmpty ? nil : { confirmRemoval = true })
        )
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.scanSystemLeftovers() }
                } label: {
                    if model.isScanningSystemLeftovers {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                    }
                }
                .disabled(model.isScanningSystemLeftovers)
            }
        }
        .confirmationDialog(
            wording.dialogTitle, isPresented: $confirmRemoval, titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                let ids = selection
                selection = []
                Task { await model.removeSystemLeftovers(ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                wording.message(
                    "These are system files, so macOS asks for your administrator password. A helper is stopped first, and its launchd plist moves with it."
                ))
        }
    }

    private var table: some View {
        Table(model.systemLeftovers, selection: $selection) {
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
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .overlay {
            if model.systemLeftovers.isEmpty {
                ContentUnavailableView("No system leftovers found", systemImage: "checkmark.seal")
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
            Text("\(model.systemLeftovers.count) items")
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(
                model.systemLeftoversMessage
                    ?? "Only items whose vendor has no installed or running app are listed."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer()
            Button(selected.isEmpty ? "Move to Trash…" : wording.button) { confirmRemoval = true }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(selected.isEmpty)
        }
        .glassBar()
    }
}
