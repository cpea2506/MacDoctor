import MacDoctorCore
import SwiftUI

private enum AppFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case unused = "Unused 90d+"
    case intel = "Intel"

    var id: String { rawValue }
}

struct AppsView: View {
    let store: AppsStore
    @State private var filter: AppFilter = .all
    @State private var selection: AppInfo.ID?
    @State private var sortOrder = [KeyPathComparator(\AppInfo.bytes, order: .reverse)]

    private var items: [AppInfo] {
        switch filter {
        case .all:
            return store.rows.sorted(using: sortOrder)
        case .unused:
            return store.rows.filter { $0.isUnused() }.sorted(using: sortOrder)
        case .intel:
            return store.rows.filter { $0.arch == .intel }.sorted(using: sortOrder)
        }
    }

    private func wording(_ app: AppInfo) -> RemovalWording {
        RemovalWording(.trash, subject: RemovalWording.subject(name: app.name, count: 1))
    }

    private var totalSize: String {
        formatBytes(store.rows.reduce(0) { $0 + $1.bytes })
    }

    private var selected: AppInfo? {
        store.rows.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.rows.isEmpty {
                ScanPromptView(
                    icon: "square.grid.2x2",
                    title: store.isScanning ? "Scanning apps…" : "App analysis",
                    message:
                        "Lists every installed and built-in app with size, source, chip support and last use.",
                    isScanning: store.isScanning,
                    actionTitle: "Scan Apps",
                    action: { Task { await store.scan() } }
                )
            } else {
                Table(items, selection: $selection, sortOrder: $sortOrder) {
                    TableColumn("App", value: \.name) { app in
                        HStack(spacing: 6) {
                            FileIconView(path: app.path, size: 16)
                            Text(app.name).lineLimit(1)
                        }
                    }
                    TableColumn("Version", value: \.version) {
                        Text($0.version).foregroundStyle(.secondary)
                    }.width(80)
                    TableColumn("Source", value: \.sourceName) { Text($0.source.rawValue) }.width(
                        80)
                    TableColumn("Chip", value: \.archName) { app in
                        if app.arch == .intel {
                            StatusLabel(
                                app.arch.rawValue, symbol: "exclamationmark.triangle.fill",
                                tint: .orange)
                        } else {
                            Text(app.arch.rawValue)
                        }
                    }
                    .width(100)
                    TableColumn("Last Used", value: \.lastUsedSort) { app in
                        let when =
                            app.lastUsed?.formatted(.relative(presentation: .named)) ?? "Never"
                        if app.isUnused() {
                            StatusLabel(when, symbol: "clock.badge.exclamationmark", tint: .orange)
                        } else {
                            Text(when).foregroundStyle(.secondary)
                        }
                    }
                    .width(110)
                    TableColumn("Size", value: \.bytes) { app in
                        Text(formatBytes(app.bytes)).monospacedDigit().frame(
                            maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(90)
                }
                .pageTable()
                .contextMenu(forSelectionType: AppInfo.ID.self) { ids in
                    Button("Show in Finder") { ids.first.map(revealInFinder) }
                    if let app = store.rows.first(where: { $0.id == ids.first }),
                        store.canRemove(app)
                    {
                        Divider()
                        Button(wording(app).button) { Task { await store.moveToTrash(app) } }
                        if store.moleInstalled {
                            Button("Uninstall with Mole…") {
                                Task { await store.uninstallWithMole(app) }
                            }
                        }
                    }
                } primaryAction: { ids in
                    if let path = ids.first { revealInFinder(path) }
                }
                HStack(spacing: 16) {
                    BarSummary(
                        title: "\(store.rows.count) apps · \(totalSize)",
                        hint:
                            "Select an app to move it to the Trash. Built-in apps cannot be removed.",
                        result: store.message)
                    Spacer()
                    Text("\(store.rows.filter { $0.isUnused() }.count) unused 90d+")
                    Text("\(store.rows.filter { $0.arch == .intel }.count) Intel-only")
                    removeButtons
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .glassBar()
            }
        }
        .navigationTitle("Apps")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Scan Apps",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selected.map { app in { revealInFinder(app.path) } },
                destructiveTitle: selected.map { wording($0).button },
                destructive: selected.flatMap { app in
                    store.canRemove(app) ? { Task { await store.moveToTrash(app) } } : nil
                })
        )
        .onChange(of: selection) { store.message = nil }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $filter) {
                    ForEach(AppFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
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

    /// Acts on the selected app. Built-in apps are protected, so their buttons stay disabled.
    private var removeButtons: some View {
        HStack(spacing: 8) {
            if store.moleInstalled {
                Button("Uninstall with Mole…") {
                    if let app = selected { Task { await store.uninstallWithMole(app) } }
                }
                .disabled(selected.map { !store.canRemove($0) } ?? true)
                .help("Opens Mole in Terminal. It also removes the app's leftover files.")
            }
            Button(selected.map { wording($0).button } ?? "Move to Trash…") {
                if let app = selected { Task { await store.moveToTrash(app) } }
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .disabled(selected.map { !store.canRemove($0) } ?? true)
            .help("Select an app to move it to the Trash. Built-in apps cannot be removed.")
        }
        .controlSize(.regular)
    }
}
