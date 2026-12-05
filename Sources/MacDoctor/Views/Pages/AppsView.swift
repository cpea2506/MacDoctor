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
    @State private var query = ""
    /// The uninstall under review, shown as a sheet.
    @State private var plan: UninstallPlan?
    @State private var sortOrder = [KeyPathComparator(\AppInfo.bytes, order: .reverse)]

    private var items: [AppInfo] {
        sortedItems.matching(query) { [$0.name, $0.bundleID ?? ""] }
    }

    private var sortedItems: [AppInfo] {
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
                ScanningView(
                    icon: "square.grid.2x2",
                    title: "Scanning apps…",
                    message:
                        "Lists every installed and built-in app with size, source, chip support and last use."
                )
            }
            else {
                Table(items, selection: $selection, sortOrder: $sortOrder) {
                    TableColumn("App", value: \.name) { app in
                        HStack(spacing: 6) {
                            FileIconView(path: app.path, size: 16)
                            Text(app.name).lineLimit(1)
                        }
                    }
                    TableColumn("Version", value: \.version) {
                        Text($0.version).foregroundStyle(.secondary)
                    }
                    .width(80)
                    TableColumn("Source", value: \.sourceName) {
                        Text($0.source.rawValue)
                    }
                    .width(
                        80
                    )
                    TableColumn("Chip", value: \.archName) { app in
                        if app.arch == .intel {
                            StatusLabel(
                                app.arch.rawValue,
                                symbol: "exclamationmark.triangle.fill",
                                tint: .orange
                            )
                        }
                        else {
                            Text(app.arch.rawValue)
                        }
                    }
                    .width(100)
                    TableColumn("Last Used", value: \.lastUsedSort) { app in
                        let when =
                            app.lastUsed?.formatted(.relative(presentation: .named))
                            ?? "Never"
                        if app.isUnused() {
                            StatusLabel(
                                when,
                                symbol: "clock.badge.exclamationmark",
                                tint: .orange
                            )
                        }
                        else {
                            Text(when).foregroundStyle(.secondary)
                        }
                    }
                    .width(110)
                    TableColumn("Size", value: \.bytes) { app in
                        Text(formatBytes(app.bytes)).monospacedDigit()
                            .frame(
                                maxWidth: .infinity,
                                alignment: .trailing
                            )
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
                        Button(wording(app).button) { review(app) }
                    }
                } primaryAction: { ids in
                    if let path = ids.first { revealInFinder(path) }
                }
                HStack(spacing: 16) {
                    BarSummary(
                        title: "\(store.rows.count) apps · \(totalSize)",
                        hint:
                            "Select an app to move it to the Trash. Built-in apps cannot be removed.",
                        result: store.message
                    )
                    Spacer()
                    Text("\(store.rows.filter { $0.isUnused() }.count) unused 90d+")
                    Text("\(store.rows.filter { $0.arch == .intel }.count) Intel-only")
                    removeButton
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .glassBar()
            }
        }
        .navigationTitle("Apps")
        .task { if store.scannedAt == nil { await store.scan() } }
        .searchable(text: $query, prompt: "Search apps")
        .onChange(of: query) {
            if !items.contains(where: { $0.id == selection }) { selection = nil }
        }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Scan Apps",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selected.map { app in { revealInFinder(app.path) } },
                destructiveTitle: selected.map { wording($0).button },
                destructive: selected.flatMap { app in
                    store.canRemove(app) ? { review(app) } : nil
                }
            )
        )
        .onChange(of: selection) { store.message = nil }
        .sheet(item: $plan) { plan in
            UninstallSheet(plan: plan, wording: wording(plan.app)) { paths in
                Task { await store.uninstall(plan, paths: paths) }
            }
        }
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
                if store.isScanning {
                    ProgressView().controlSize(.small)
                }
            }
        }
    }

    /// Opens the review sheet. Built-in apps are protected, so their button stays disabled.
    private var removeButton: some View {
        Button(selected.map { wording($0).button } ?? "Move to Trash…") {
            if let app = selected { review(app) }
        }
        .removalStyle(.trash)
        .disabled(selected.map { !store.canRemove($0) } ?? true)
        .help(
            "Select an app to review what moving it to the Trash removes. Built-in apps cannot be removed."
        )
    }

    private func review(_ app: AppInfo) {
        Task { plan = await store.plan(for: app) }
    }
}
