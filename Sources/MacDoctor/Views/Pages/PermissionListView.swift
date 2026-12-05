import MacDoctorCore
import SwiftUI

/// One privacy permission, such as Full Disk Access, with every app that holds or was refused
/// it and which of them can no longer be found.
struct PermissionListView: View {
    let store: PrivacyStore
    let service: String
    @State private var onlyNotFound = false
    @State private var confirmRemoval = false
    @State private var selection: PermissionRow.ID?
    @State private var query = ""

    private var rows: [PermissionRow] {
        store.permissions
            .filter { $0.entry.service == service && (!onlyNotFound || $0.status == .notFound) }
            .matching(query) { [$0.entry.displayName, $0.entry.client] }
            .sorted {
                ($0.status == .notFound ? 0 : 1, $1.entry.lastModified)
                    < ($1.status == .notFound ? 0 : 1, $0.entry.lastModified)
            }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: store.removable(for: service).count, singular: "entry", plural: "entries"))
    }

    private var title: String {
        service.isEmpty ? "Privacy permissions" : PermissionServices.name(for: service)
    }

    var body: some View {
        Group {
            if store.accessDenied {
                ContentUnavailableView {
                    Label("Full Disk Access needed", systemImage: "lock.shield")
                } description: {
                    Text(
                        "MacDoctor reads the system privacy database to list which apps hold permissions. Allow it in Full Disk Access."
                    )
                } actions: {
                    Button("Open Privacy Settings") { store.requestFullDiskAccess() }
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
        .searchable(text: $query, prompt: "Search apps")
        .onChange(of: query) {
            if !rows.contains(where: { $0.id == selection }) { selection = nil }
        }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Reload Permissions", scan: { Task { await store.load() } },
                showInFinder: rows.first { $0.id == selection }.flatMap(finderPath).map { path in
                    { revealInFinder(path) }
                },
                destructiveTitle: wording.button,
                destructive: store.removable(for: service).isEmpty || store.isRemoving
                    || !query.isEmpty
                    ? nil : { confirmRemoval = true })
        )
        .task { await store.load() }
        .removalDialog(
            wording, isPresented: $confirmRemoval,
            details:
                "From \(title). Installed apps keep their access. System-wide entries ask for your administrator password."
        ) {
            Task { await store.removeStale(service: service) }
        }
        .toolbar {
            if !store.accessDenied {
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
            ScanActivityItem(isActive: store.isLoading)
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
                            .accessibilityHidden(true)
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
                if row.status == .notFound {
                    StatusLabel(row.status.label, symbol: "questionmark.circle", tint: .orange)
                } else {
                    Text(row.status.label).foregroundStyle(.secondary)
                }
            }
            .width(120)
            TableColumn("Last Changed") { row in
                Text(row.entry.lastModified.formatted(.relative(presentation: .named)))
                    .foregroundStyle(.secondary)
            }
            .width(120)
        }
        .pageTable()
        .contextMenu(forSelectionType: PermissionRow.ID.self) { ids in
            if let row = rows.first(where: { $0.id == ids.first }) {
                ShowInFinderButton(
                    path: finderPath(row))
            }
        }
        .overlay {
            if store.isLoading && store.permissions.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
            } else if rows.isEmpty {
                ContentUnavailableView(
                    onlyNotFound ? "Nothing stale" : "No entries",
                    systemImage: "checkmark.seal"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.background)
            }
        }
    }

    /// Returns nil for an app that cannot be found, because it has no file to show.
    private func finderPath(_ row: PermissionRow) -> String? {
        let path = row.appPath ?? (row.entry.clientType == 1 ? row.entry.client : nil)

        return path.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
    }

    private func name(of row: PermissionRow) -> String {
        if let path = row.appPath {
            return URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }

        return row.entry.displayName
    }

    private var bar: some View {
        let all = store.permissions.filter { $0.entry.service == service }
        let missing = all.filter { $0.status == .notFound }.count
        let removableCount = store.removable(for: service).count
        let settingsOnly = missing - removableCount
        let needsPassword = all.contains { $0.status == .notFound && $0.entry.isSystemWide }

        return HStack(spacing: 16) {
            BarSummary(
                title: "\(all.count) entries · \(missing) not found",
                hint: "Remove resets every entry whose app is no longer installed."
                    + (needsPassword
                        ? " This list is system-wide, so it asks for your password." : "")
                    + (settingsOnly > 0
                        ? " \(counted(settingsOnly, "entry")) can only be removed in System Settings."
                        : ""),
                result: store.message)
            Spacer()
            Button("Open in System Settings") { store.openPrivacySettings(for: service) }
            if store.isRemoving {
                ProgressView().controlSize(.small)
            }

            Button(wording.button) { confirmRemoval = true }
                .removalStyle(.remove)
                .disabled(removableCount == 0 || store.isRemoving || !query.isEmpty)
                .help(
                    "Remove resets every missing entry, not only the ones shown. Clear the search first."
                )
        }
        .glassBar()
    }
}

#Preview("Permission") {
    let store = PrivacyStore()
    store.permissions = [
        PermissionRow(
            entry: PermissionEntry(
                service: "kTCCServiceAccessibility", client: "org.example.Editor", clientType: 0,
                authValue: 2, lastModified: Date() - 2_000_000),
            status: .installed, appPath: "/Applications/Example Editor.app"),
        PermissionRow(
            entry: PermissionEntry(
                service: "kTCCServiceAccessibility", client: "org.example.Gone", clientType: 0,
                authValue: 2, lastModified: Date() - 26_000_000),
            status: .notFound, appPath: nil),
    ]

    // A load in progress makes the page skip its own read of this Mac.
    store.isLoading = true

    return PermissionListView(store: store, service: "kTCCServiceAccessibility")
}
