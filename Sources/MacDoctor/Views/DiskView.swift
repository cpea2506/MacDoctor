import AppKit
import MacDoctorCore
import SwiftUI

private enum DiskFilter: String, CaseIterable, Identifiable {
    case files = "Files"
    case folders = "Folders"
    case deep = "Deep"

    var id: String {
        rawValue
    }
}

struct DiskView: View {
    let model: SystemModel
    @State private var filter: DiskFilter = .files
    @State private var selection: DiskItem.ID?
    /// Folders opened by double-clicking, outermost first. Empty means the scan list itself.
    @State private var trail: [String] = []
    @State private var children: [DiskItem] = []
    @State private var isLoadingFolder = false

    private var isScanning: Bool {
        filter == .deep ? model.isDeepScanning : model.isScanningDisk
    }

    private var tableItems: [DiskItem] {
        switch filter {
        case .files:
            return model.disk?.bigFiles ?? []
        case .folders:
            return model.disk?.homeFolders ?? []
        case .deep:
            return model.deepFolders
        }
    }

    private var displayedItems: [DiskItem] {
        trail.isEmpty ? tableItems : children
    }

    private var showsTable: Bool {
        !trail.isEmpty || (filter == .deep ? !model.deepFolders.isEmpty : model.disk != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let disk = model.disk {
                storageHeader(disk)
                Divider()
            }

            if showsTable {
                if !trail.isEmpty {
                    breadcrumb
                }
                table
                    .overlay {
                        if isLoadingFolder {
                            ProgressView()
                        }
                    }
                footer
            } else {
                placeholder
            }
        }
        .navigationTitle("Disk")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: filter == .deep ? "Deep Analyze" : "Rescan Disk",
                scan: isScanning ? nil : { Task { await scan() } },
                showInFinder: selection.map { id in { reveal([id]) } })
        )
        .onChange(of: filter) { trail = [] }
        .onChange(of: model.diskScannedAt) { trail = [] }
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
        Table(displayedItems, selection: $selection) {
            TableColumn("Name") { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 14)
                    Text(trail.isEmpty ? item.path : (item.path as NSString).lastPathComponent)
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
            if let item = displayedItems.first(where: { $0.id == ids.first }), isFolder(item.path) {
                Button("Open Folder") { open(ids) }
            }
            Button("Show in Finder") {
                reveal(ids)
            }
        } primaryAction: { ids in
            open(ids)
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
                    : "Reads volume usage, the largest home folders and the big files.",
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
        guard let id = ids.first, let item = displayedItems.first(where: { $0.id == id }) else {
            return
        }
        revealInFinder(item.path)
    }

    /// A plain folder, not a file and not an app or other package, which is opened as one item.
    private func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue && !NSWorkspace.shared.isFilePackage(atPath: path)
    }

    /// Double-click: step into a folder, or show a file in Finder.
    private func open(_ ids: Set<DiskItem.ID>) {
        guard let id = ids.first, let item = displayedItems.first(where: { $0.id == id }) else {
            return
        }
        if isFolder(item.path) {
            trail.append(item.path)
            Task { await loadCurrentFolder() }
        } else {
            revealInFinder(item.path)
        }
    }

    private func loadCurrentFolder() async {
        guard let path = trail.last else {
            return
        }
        isLoadingFolder = true
        children = []
        let items = await model.listFolder(path)
        // Ignore the answer if the person has already moved on to another folder.
        if trail.last == path {
            children = items
            isLoadingFolder = false
        }
    }

    private func goTo(_ depth: Int) {
        trail = Array(trail.prefix(depth))
        if trail.isEmpty {
            children = []
            isLoadingFolder = false
        } else {
            Task { await loadCurrentFolder() }
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 6) {
            Button {
                goTo(trail.count - 1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .help("Back")
            .keyboardShortcut(.leftArrow, modifiers: .command)

            Button(filter.rawValue) { goTo(0) }
                .buttonStyle(.link)
            ForEach(Array(trail.enumerated()), id: \.offset) { index, path in
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                Button((path as NSString).lastPathComponent) { goTo(index + 1) }
                    .buttonStyle(.link)
                    .disabled(index == trail.count - 1)
            }
            Spacer()
        }
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.vertical, 8)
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
        case .deep:
            label = "deep folders"
        }
        let scanned = filter == .deep ? model.deepScannedAt : model.diskScannedAt
        return HStack(spacing: 16) {
            Text(trail.isEmpty ? "\(tableItems.count) \(label)" : "\(children.count) items inside")
            Text(
                filter == .files
                    ? "Double-click to show in Finder"
                    : "Double-click a folder to open it")
            Spacer()
            if let scanned {
                Text("Scanned \(scanned.formatted(date: .omitted, time: .standard))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .glassBar()
    }
}
