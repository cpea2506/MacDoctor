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
    let store: DiskStore
    @State private var filter: DiskFilter = .files
    @State private var selection: DiskItem.ID?
    /// Folders opened by double-clicking, outermost first. Empty means the scan list itself.
    @State private var trail: [String] = []
    @State private var children: [DiskItem] = []
    @State private var isLoadingFolder = false
    @State private var sortOrder = [KeyPathComparator(\DiskItem.bytes, order: .reverse)]

    private var isScanning: Bool {
        filter == .deep ? store.isDeepScanning : store.isScanning
    }

    private var tableItems: [DiskItem] {
        switch filter {
        case .files:
            return store.report?.bigFiles ?? []
        case .folders:
            return store.report?.homeFolders ?? []
        case .deep:
            return store.deepFolders
        }
    }

    private var displayedItems: [DiskItem] {
        (trail.isEmpty ? tableItems : children).sorted(using: sortOrder)
    }

    private var selected: DiskItem? {
        displayedItems.first { $0.id == selection }
    }

    private func wording(_ item: DiskItem) -> RemovalWording {
        let name = (item.path as NSString).lastPathComponent
        return RemovalWording(.trash, subject: RemovalWording.subject(name: name, count: 1))
    }

    private func canTrash(_ item: DiskItem) -> Bool {
        DiskGuard.canTrash(item.path)
    }

    private func moveToTrash(_ item: DiskItem) {
        Task {
            if await store.moveToTrash(item) {
                children.removeAll { $0.id == item.id }
                selection = nil
            }
        }
    }

    private var showsTable: Bool {
        !trail.isEmpty || (filter == .deep ? !store.deepFolders.isEmpty : store.report != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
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
                showInFinder: selection.map { id in { reveal([id]) } },
                destructiveTitle: selected.map { wording($0).button },
                destructive: selected.flatMap { item in
                    canTrash(item) ? { moveToTrash(item) } : nil
                })
        )
        .onChange(of: selection) { store.message = nil }
        .onChange(of: filter) { trail = [] }
        .onChange(of: store.scannedAt) { trail = [] }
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
        Table(displayedItems, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.path) { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 14)
                    Text(
                        trail.isEmpty
                            ? (item.path as NSString).abbreviatingWithTildeInPath
                            : (item.path as NSString).lastPathComponent
                    )
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
            }
            TableColumn("Size", value: \.bytes) { item in
                Text(item.sizeText)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(100)
        }
        .pageTable()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: DiskItem.ID.self) { ids in
            if let item = displayedItems.first(where: { $0.id == ids.first }), isFolder(item.path) {
                Button("Open Folder") { open(ids) }
            }
            Button("Show in Finder") {
                reveal(ids)
            }
            if let item = displayedItems.first(where: { $0.id == ids.first }), canTrash(item) {
                Divider()
                Button(wording(item).button) { moveToTrash(item) }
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
            await store.deepAnalyze()
        } else {
            await store.scan()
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
        if let cached = store.folderCache[path] {
            children = cached
            isLoadingFolder = false
            return
        }
        isLoadingFolder = true
        children = []
        let items = await store.listFolder(path)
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
            .help("Enclosing folder (⌘↑)")
            .keyboardShortcut(.upArrow, modifiers: .command)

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
        .padding(.vertical, WindowLayout.gap)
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
        let scanned = filter == .deep ? store.deepScannedAt : store.scannedAt
        return HStack(spacing: 16) {
            if let item = selected {
                VStack(alignment: .leading, spacing: 2) {
                    Text((item.path as NSString).lastPathComponent)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text(
                        "\(item.sizeText) · \((item.path as NSString).abbreviatingWithTildeInPath)"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        trail.isEmpty
                            ? "\(tableItems.count) \(label)" : "\(children.count) items inside"
                    )
                    .font(.callout.weight(.medium))
                    Text(
                        filter == .files
                            ? "Double-click to show in Finder" : "Double-click a folder to open it"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let message = store.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            } else if let scanned {
                Text("Scanned \(scanned.formatted(date: .omitted, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(selected.map { wording($0).button } ?? "Move to Trash…") {
                if let item = selected { moveToTrash(item) }
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .controlSize(.large)
            .disabled(selected.map { !canTrash($0) } ?? true)
            .help("Select a file or folder to move it to the Trash. Top-level folders stay.")
        }
        .glassBar()
    }
}
