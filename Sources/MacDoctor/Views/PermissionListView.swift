import MacDoctorCore
import SwiftUI

/// One privacy permission, such as Full Disk Access: every app that holds or was refused it, and
/// which of them can no longer be found on this Mac.
struct PermissionListView: View {
    let model: SystemModel
    let service: String
    @State private var onlyNotFound = false
    @State private var confirmRemoval = false
    @State private var selection: PermissionRow.ID?

    private var rows: [PermissionRow] {
        model.permissions
            .filter { $0.entry.service == service && (!onlyNotFound || $0.status == .notFound) }
            .sorted {
                ($0.status == .notFound ? 0 : 1, $1.entry.lastModified)
                    < ($1.status == .notFound ? 0 : 1, $0.entry.lastModified)
            }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: model.notFoundCount(for: service), singular: "entry", plural: "entries"))
    }

    private var title: String {
        service.isEmpty ? "Privacy permissions" : PermissionServices.name(for: service)
    }

    var body: some View {
        Group {
            if model.permissionsAccessDenied {
                ContentUnavailableView {
                    Label("Full Disk Access needed", systemImage: "lock.shield")
                } description: {
                    Text(
                        "MacDoctor reads the system privacy database to list which apps hold permissions. Allow it in Full Disk Access, then come back."
                    )
                } actions: {
                    Button("Open Privacy Settings") { model.requestFullDiskAccess() }
                        .buttonStyle(.glassProminent)
                }
            } else {
                VStack(spacing: 0) {
                    table
                    bar
                }
            }
        }
        .navigationTitle(title)
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Reload Permissions", scan: { Task { await model.loadPermissions() } },
                showInFinder: rows.first { $0.id == selection }.flatMap(finderPath).map { path in
                    { revealInFinder(path) }
                },
                destructiveTitle: wording.button,
                destructive: model.notFoundCount(for: service) == 0 || model.isRemovingPermissions
                    ? nil : { confirmRemoval = true })
        )
        .task { await model.loadPermissions() }
        .confirmationDialog(
            wording.dialogTitle,
            isPresented: $confirmRemoval, titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                Task { await model.removeStalePermissions(service: service) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                wording.message(
                    "From \(title). These apps can no longer be found, so they lose nothing, and installed apps keep their access. macOS only accepts the reset for a known app, so MacDoctor registers a stand-in app for a moment for each one."
                ))
        }
        .toolbar {
            if !model.permissionsAccessDenied {
                ToolbarItem(placement: .principal) {
                    Picker("Show", selection: $onlyNotFound) {
                        Text("All").tag(false)
                        Text("Not found").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn("App") { row in
                HStack(spacing: 6) {
                    if let path = row.appPath {
                        FileIconView(path: path, size: 16)
                    } else {
                        Image(systemName: "questionmark.app.dashed")
                            .frame(width: 16, height: 16)
                            .foregroundStyle(.secondary)
                    }
                    Text(name(of: row)).lineLimit(1)
                }
            }
            TableColumn("Identifier") { row in
                Text(row.entry.client)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            TableColumn("Access") { Text($0.entry.accessLabel) }.width(70)
            TableColumn("Status") { row in
                Text(row.status.label)
                    .foregroundStyle(row.status == .notFound ? .orange : .secondary)
            }
            .width(80)
            TableColumn("Last Changed") { row in
                Text(row.entry.lastModified.formatted(.relative(presentation: .named)))
                    .foregroundStyle(.secondary)
            }
            .width(120)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: PermissionRow.ID.self) { ids in
            if let row = rows.first(where: { $0.id == ids.first }) {
                ShowInFinderButton(
                    path: finderPath(row))
            }
        }
        .overlay {
            if model.isLoadingPermissions && model.permissions.isEmpty {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView(
                    onlyNotFound ? "Nothing stale" : "No entries",
                    systemImage: "checkmark.seal")
            }
        }
    }

    /// The app, or the tool for a path-type entry. An app that cannot be found has no file to show.
    private func finderPath(_ row: PermissionRow) -> String? {
        let path = row.appPath ?? (row.entry.clientType == 1 ? row.entry.client : nil)
        return path.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
    }

    private func name(of row: PermissionRow) -> String {
        if let path = row.appPath {
            return URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }
        return (row.entry.client as NSString).lastPathComponent
    }

    private var bar: some View {
        let all = model.permissions.filter { $0.entry.service == service }
        let missing = all.filter { $0.status == .notFound }.count
        return HStack(spacing: 16) {
            Text("\(all.count) entries · \(missing) not found")
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(model.permissionsMessage ?? "Apps that are not found can be removed here.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Open in System Settings") { model.openPrivacySettings(for: service) }
            if model.isRemovingPermissions {
                ProgressView().controlSize(.small)
            }
            Button(wording.button) { confirmRemoval = true }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(missing == 0 || model.isRemovingPermissions)
        }
        .glassBar()
    }
}
