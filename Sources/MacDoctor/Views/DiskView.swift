import MacDoctorCore
import SwiftUI

private enum DiskFilter: String, CaseIterable, Identifiable {
    case files = "Files"
    case folders = "Folders"
    case apps = "Apps"
    case deep = "Deep"

    var id: String {
        rawValue
    }
}

struct DiskView: View {
    let model: SystemModel
    @State private var filter: DiskFilter = .files
    @State private var selection: DiskItem.ID?

    private var isScanning: Bool {
        filter == .deep ? model.isDeepScanning : model.isBusy
    }

    private var tableItems: [DiskItem] {
        switch filter {
        case .files:
            return model.disk?.bigFiles ?? []
        case .folders:
            return model.disk?.homeFolders ?? []
        case .apps:
            return model.disk?.apps ?? []
        case .deep:
            return model.deepFolders
        }
    }

    private var showsTable: Bool {
        filter == .deep ? !model.deepFolders.isEmpty : model.disk != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if let disk = model.disk {
                storageHeader(disk)
                Divider()
            }

            if showsTable {
                table
                Divider()
                footer
            } else {
                placeholder
            }
        }
        .navigationTitle("Disk")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $filter) {
                    ForEach(DiskFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await scan() }
                } label: {
                    if isScanning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(isScanning)
                .help(filter == .deep ? "Deep analyze disk usage" : "Rescan disk usage")
            }
        }
    }

    private var table: some View {
        Table(tableItems, selection: $selection) {
            TableColumn("Name") { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 14)
                    Text(item.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            TableColumn("Size") { item in
                Text(item.sizeText)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(100)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: DiskItem.ID.self) { ids in
            Button("Show in Finder") {
                reveal(ids)
            }
        } primaryAction: { ids in
            reveal(ids)
        }
    }

    @ViewBuilder private var placeholder: some View {
        if isScanning {
            ScanPromptView(
                icon: "internaldrive",
                title: "Scanning…",
                message: "Reading folders and looking for the biggest files.",
                isScanning: true,
                actionTitle: "Scan Now",
                action: {}
            )
        } else {
            ScanPromptView(
                icon: filter == .deep ? "sparkle.magnifyingglass" : "internaldrive",
                title: filter == .deep ? "Deep analysis" : "No scan yet",
                message: filter == .deep
                    ? "Looks inside your home folder and Library to find where space really goes."
                    : "Reads volume usage, the largest home folders, big files, and installed apps.",
                isScanning: false,
                actionTitle: filter == .deep ? "Deep Analyze" : "Scan Now",
                action: { Task { await scan() } }
            )
        }
    }

    private func scan() async {
        if filter == .deep {
            await model.deepAnalyze()
        } else {
            await model.refreshDisk()
        }
    }

    private func reveal(_ ids: Set<DiskItem.ID>) {
        guard let id = ids.first, let item = tableItems.first(where: { $0.id == id }) else {
            return
        }
        revealInFinder(item.path)
    }

    private func storageHeader(_ disk: DiskReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(formatBytes(disk.freeBytes)) available")
                    .font(.title2.bold())
                Spacer()
                Text("\(formatBytes(disk.usedBytes)) used of \(formatBytes(disk.totalBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: disk.usedFraction)
                .progressViewStyle(.linear)
                .tint(disk.usedFraction > 0.85 ? .red : .accentColor)
        }
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.vertical, 20)
    }

    private var footer: some View {
        let label: String
        switch filter {
        case .files:
            label = "files over 1 GB"
        case .folders:
            label = "home folders"
        case .apps:
            label = "apps"
        case .deep:
            label = "deep folders"
        }
        let scanned = filter == .deep ? model.deepScannedAt : model.diskScannedAt
        return HStack(spacing: 16) {
            Text("\(tableItems.count) \(label)")
            Text("Double-click to show in Finder")
            Spacer()
            if let scanned {
                Text("Scanned \(scanned.formatted(date: .omitted, time: .standard))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.vertical, WindowLayout.barInset)
        .background(.bar)
    }
}
