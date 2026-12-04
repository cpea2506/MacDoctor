import MacDoctorCore
import SwiftUI

private enum AppFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case unused = "Unused 90d+"
    case intel = "Intel"

    var id: String { rawValue }
}

struct AppsView: View {
    let model: SystemModel
    @State private var filter: AppFilter = .all
    @State private var selection: AppInfo.ID?
    @State private var sortOrder = [KeyPathComparator(\AppInfo.bytes, order: .reverse)]

    private var items: [AppInfo] {
        switch filter {
        case .all:
            return model.apps.sorted(using: sortOrder)
        case .unused:
            return model.apps.filter { $0.isUnused() }.sorted(using: sortOrder)
        case .intel:
            return model.apps.filter { $0.arch == .intel }.sorted(using: sortOrder)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.apps.isEmpty {
                ScanPromptView(
                    icon: "square.grid.2x2",
                    title: model.isScanningApps ? "Scanning apps…" : "App analysis",
                    message:
                        "Lists every installed and built-in app with size, source, chip support and last use.",
                    isScanning: model.isScanningApps,
                    actionTitle: "Scan Apps",
                    action: { Task { await model.scanApps() } }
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
                        Text(app.arch.rawValue).foregroundStyle(
                            app.arch == .intel ? .orange : .primary)
                    }
                    .width(100)
                    TableColumn("Last Used", value: \.lastUsedSort) { app in
                        Text(app.lastUsed?.formatted(.relative(presentation: .named)) ?? "Never")
                            .foregroundStyle(app.isUnused() ? .orange : .secondary)
                    }
                    .width(110)
                    TableColumn("Size", value: \.bytes) { app in
                        Text(formatBytes(app.bytes)).monospacedDigit().frame(
                            maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(90)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .contextMenu(forSelectionType: AppInfo.ID.self) { ids in
                    Button("Show in Finder") { ids.first.map(revealInFinder) }
                } primaryAction: { ids in
                    if let path = ids.first { revealInFinder(path) }
                }
                Divider()
                HStack(spacing: 16) {
                    Text(
                        "\(model.apps.count) apps · \(formatBytes(model.apps.reduce(0) { $0 + $1.bytes }))"
                    )
                    Text("\(model.apps.filter { $0.isUnused() }.count) unused 90d+")
                    Text("\(model.apps.filter { $0.arch == .intel }.count) Intel-only")
                    Spacer()
                    Text("Double-click to show in Finder")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, WindowLayout.pageInset)
                .padding(.vertical, WindowLayout.barInset)
                .background(.bar)
            }
        }
        .navigationTitle("Apps")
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
                    Task { await model.scanApps() }
                } label: {
                    if model.isScanningApps {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(model.isScanningApps)
            }
        }
    }
}
