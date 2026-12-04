import MacDoctorCore
import SwiftUI

/// Old Xcode and device data: device support and archives you can move to the Trash, unavailable
/// simulators you can delete, and iPhone backups, which are only listed. Nothing is preselected.
struct DeveloperDataView: View {
    let model: SystemModel
    @State private var selection: Set<DeveloperItem.ID> = []
    @State private var confirmTrash = false
    @State private var confirmSimulators = false
    @State private var kind: DeveloperDataKind?

    private var shown: [DeveloperItem] {
        model.developerItems.filter { kind == nil || $0.kind == kind }
    }

    /// The selection that can go to the Trash. Backups in the selection are ignored.
    private var removable: [DeveloperItem] {
        model.developerItems.filter { selection.contains($0.id) && $0.movesToTrash }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: removable.count, size: formatBytes(removable.reduce(0) { $0 + $1.bytes })))
    }

    private var simulatorWording: RemovalWording {
        RemovalWording(
            .delete,
            subject: RemovalWording.subject(
                count: model.unavailableSimulators, singular: "simulator", plural: "simulators"))
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.developerScannedAt == nil {
                ProgressView("Looking for old developer data…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Developer Data")
        .task { if model.developerScannedAt == nil { await model.scanDeveloperData() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Developer Data",
                scan: model.isScanningDeveloper
                    ? nil : { Task { await model.scanDeveloperData() } },
                showInFinder: selection.first.map { path in { revealInFinder(path) } },
                destructiveTitle: removable.isEmpty ? "Move to Trash…" : wording.button,
                destructive: removable.isEmpty ? nil : { confirmTrash = true })
        )
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Kind", selection: $kind) {
                    Text("All").tag(DeveloperDataKind?.none)
                    ForEach(
                        [DeveloperDataKind.deviceSupport, .archives, .buildFolders, .backups],
                        id: \.self
                    ) {
                        Text($0.rawValue).tag(DeveloperDataKind?.some($0))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.scanDeveloperData() }
                } label: {
                    if model.isScanningDeveloper {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                    }
                }
                .disabled(model.isScanningDeveloper)
            }
        }
        .confirmationDialog(
            wording.dialogTitle, isPresented: $confirmTrash, titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                let ids = selection
                selection = []
                Task { await model.trashDeveloperItems(ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                wording.message(
                    "Xcode downloads device support again when you reconnect a device, but it also keeps symbols that crash reports can use. Archives may hold builds you never released. Build folders come back with an install or a build."
                ))
        }
        .confirmationDialog(
            simulatorWording.dialogTitle, isPresented: $confirmSimulators,
            titleVisibility: .visible
        ) {
            Button(simulatorWording.confirm, role: .destructive) {
                Task { await model.deleteUnavailableSimulators() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                simulatorWording.message(
                    "These simulators do not work with the Xcode you have selected."))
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
        .tableStyle(.inset(alternatesRowBackgrounds: true))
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
            Text(
                "\(shown.count) items · \(formatBytes(shown.reduce(0) { $0 + $1.bytes }))"
            )
            .font(.callout.weight(.medium))
            .monospacedDigit()
            Text(
                model.developerMessage
                    ?? "iPhone backups are only listed. Remove them in Finder under Manage Backups, so you never lose the only copy."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            Spacer()
            if model.unavailableSimulators > 0 {
                Button(simulatorWording.button) { confirmSimulators = true }
                    .tint(.red)
            }
            Button(removable.isEmpty ? "Move to Trash…" : wording.button) { confirmTrash = true }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(removable.isEmpty)
        }
        .glassBar()
    }
}
