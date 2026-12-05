import AppKit
import MacDoctorCore
import SwiftUI

private enum DiskFilter: String, CaseIterable, Identifiable {
    case files = "Files"
    case folders = "Folders"
    case hotspots = "Hotspots"

    var id: String {
        rawValue
    }
}

struct DiskView: View {
    let store: DiskStore
    @State private var filter: DiskFilter = .files
    @State private var selection: DiskItem.ID?
    @State private var query = ""
    /// Folders opened by double-clicking, outermost first. Empty means the scan list itself.
    @State private var trail: [String] = []
    /// Folders left with Back, so Forward can return to them. Cleared by any other move.
    @State private var forward: [String] = []
    @State private var children: [DiskItem] = []
    @State private var isLoadingFolder = false
    @State private var sortOrder = [KeyPathComparator(\DiskItem.bytes, order: .reverse)]

    private var isScanning: Bool {
        filter == .hotspots ? store.isFindingHotspots : store.isScanning
    }

    private var tableItems: [DiskItem] {
        switch filter {
        case .files:
            return store.report?.bigFiles ?? []
        case .folders:
            return store.report?.homeFolders ?? []
        case .hotspots:
            return store.hotspots
        }
    }

    private var displayedItems: [DiskItem] {
        (trail.isEmpty ? tableItems : children).matching(query) { [$0.path] }
            .sorted(using: sortOrder)
    }

    private var selected: DiskItem? {
        displayedItems.first { $0.id == selection }
    }

    private func wording(_ item: DiskItem) -> RemovalWording {
        let name = (item.path as NSString).lastPathComponent
        return RemovalWording(
            .trash,
            subject: RemovalWording.subject(name: name, count: 1)
        )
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
        !trail.isEmpty
            || (filter == .hotspots
                ? store.hotspotsScannedAt != nil : store.report != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsTable {
                if !trail.isEmpty {
                    pathBar
                }
                table
                    .overlay {
                        if isLoadingFolder {
                            ProgressView()
                        }
                    }
                footer
            }
            else {
                placeholder
            }
        }
        .navigationTitle("Disk")
        .task { await store.ensureScanned() }
        .searchable(text: $query, prompt: "Search files and folders")
        .onChange(of: query) {
            if !displayedItems.contains(where: { $0.id == selection }) { selection = nil }
        }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Disk",
                scan: isScanning ? nil : { Task { await scan() } },
                showInFinder: selection.map { id in { reveal([id]) } },
                destructiveTitle: selected.map { wording($0).button },
                destructive: selected.flatMap { item in
                    canTrash(item) ? { moveToTrash(item) } : nil
                }
            )
        )
        .onChange(of: selection) { store.message = nil }
        .onChange(of: filter) { resetTrail() }
        // A rescan replaces the sizes, so reload the folder being viewed instead of leaving it.
        .onChange(of: store.scannedAt) { showCurrentFolder() }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button(action: back) { Label("Back", systemImage: "chevron.backward") }
                    .disabled(trail.isEmpty)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Back (⌘[)")
                Button(action: goForward) {
                    Label("Forward", systemImage: "chevron.forward")
                }
                .disabled(forward.isEmpty)
                .keyboardShortcut("]", modifiers: .command)
                .help("Forward (⌘])")
            }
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
                if isScanning {
                    ProgressView().controlSize(.small)
                }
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
                Group {
                    if item.isMeasuring {
                        ProgressView().controlSize(.small)
                    }
                    else {
                        Text(item.sizeText).monospacedDigit()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(100)
        }
        .pageTable()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: DiskItem.ID.self) { ids in
            if let item = displayedItems.first(where: { $0.id == ids.first }),
                isFolder(item.path)
            {
                Button("Open Folder") { open(ids) }
            }
            Button("Show in Finder") {
                reveal(ids)
            }
            if let item = displayedItems.first(where: { $0.id == ids.first }),
                canTrash(item)
            {
                Divider()
                Button(wording(item).button) { moveToTrash(item) }
            }
        } primaryAction: { ids in
            open(ids)
        }
    }

    @ViewBuilder private var placeholder: some View {
        if filter == .hotspots {
            ScanningView(
                icon: "sparkle.magnifyingglass",
                title: "Analyzing folders…",
                message:
                    "Looks inside your home folder and Library to find where space really goes. You can use other pages meanwhile."
            )
        }
        else {
            ScanningView(
                icon: "internaldrive",
                title: "Scanning…",
                message:
                    "Reads volume usage, the largest home folders and the big files. You can use other pages meanwhile."
            )
        }
    }

    private func scan() async {
        await store.scanAll()
    }

    private func reveal(_ ids: Set<DiskItem.ID>) {
        guard let id = ids.first, let item = displayedItems.first(where: { $0.id == id })
        else {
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
        guard let id = ids.first, let item = displayedItems.first(where: { $0.id == id })
        else {
            return
        }
        if isFolder(item.path) {
            forward = []
            trail.append(item.path)
            Task { await loadCurrentFolder() }
        }
        else {
            revealInFinder(item.path)
        }
    }

    private func loadCurrentFolder() async {
        guard let path = trail.last else {
            return
        }
        isLoadingFolder = true
        children = []
        let entries = await store.entries(in: path)
        // Ignore the answer if the user has already moved on to another folder.
        guard trail.last == path else {
            return
        }
        children = entries
        isLoadingFolder = false
        await measureFolders(in: path)
    }

    /// Works out the sizes of the open folder's subfolders, several at a time, and fills each in as
    /// it finishes, so the list is usable at once. Sizes are measured fresh on every visit.
    private func measureFolders(in path: String) async {
        let pending = children.filter(\.isMeasuring)
        let parallel = min(max(ProcessInfo.processInfo.activeProcessorCount / 2, 2), 8)
        await withTaskGroup(of: (DiskItem.ID, Int64).self) { group in
            var queue = pending.makeIterator()
            for _ in 0..<parallel {
                if let item = queue.next() {
                    group.addTask {
                        (item.id, await FileSize.of(URL(fileURLWithPath: item.path)))
                    }
                }
            }
            for await (id, bytes) in group {
                guard trail.last == path else {
                    group.cancelAll()
                    return
                }
                if let index = children.firstIndex(where: { $0.id == id }) {
                    children[index].bytes = bytes
                    children[index].isMeasuring = false
                }
                if let item = queue.next() {
                    group.addTask {
                        (item.id, await FileSize.of(URL(fileURLWithPath: item.path)))
                    }
                }
            }
        }
    }

    private func resetTrail() {
        trail = []
        forward = []
    }

    private func back() {
        guard let left = trail.popLast() else {
            return
        }
        forward.append(left)
        showCurrentFolder()
    }

    private func goForward() {
        guard let next = forward.popLast() else {
            return
        }
        trail.append(next)
        showCurrentFolder()
    }

    /// A click on the path bar: jump to that depth, where 0 is the scan list.
    private func goTo(_ depth: Int) {
        forward = []
        trail = Array(trail.prefix(depth))
        showCurrentFolder()
    }

    private func showCurrentFolder() {
        if trail.isEmpty {
            children = []
            isLoadingFolder = false
        }
        else {
            Task { await loadCurrentFolder() }
        }
    }

    /// The current location, as Finder's path bar shows it: each folder with its icon, the current one
    /// last. Earlier ones are buttons that jump back to them.
    private var pathBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        goTo(0)
                    } label: {
                        Label(filter.rawValue, systemImage: "internaldrive")
                    }
                    ForEach(Array(trail.enumerated()), id: \.offset) { index, path in
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                        let name = HStack(spacing: 4) {
                            FileIconView(path: path, size: 14)
                            Text((path as NSString).lastPathComponent)
                        }
                        if index == trail.count - 1 {
                            name.fontWeight(.semibold).id(index)
                        }
                        else {
                            Button {
                                goTo(index + 1)
                            } label: {
                                name
                            }
                            .foregroundStyle(.secondary)
                            .id(index)
                        }
                    }
                }
                .buttonStyle(.plain)
                .font(.callout)
                .padding(.horizontal, WindowLayout.pageInset)
                .padding(.vertical, 8)
            }
            .background(.bar)
            .onChange(of: trail) { proxy.scrollTo(trail.count - 1, anchor: .trailing) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Path")
    }

    private var footer: some View {
        let label: String
        switch filter {
        case .files:
            label = "files over 1 GB"
        case .folders:
            label = "home folders"
        case .hotspots:
            label = "hotspots"
        }
        let scanned = filter == .hotspots ? store.hotspotsScannedAt : store.scannedAt
        return HStack(spacing: 16) {
            BarSummary(
                title: selected.map { ($0.path as NSString).lastPathComponent }
                    ?? (trail.isEmpty
                        ? "\(tableItems.count) \(label)"
                        : "\(children.count) items inside"),
                hint: selected.map {
                    "\($0.sizeText) · \(($0.path as NSString).abbreviatingWithTildeInPath)"
                }
                    ?? (filter == .files
                        ? "Select a file to move it to the Trash. Double-click to show it in Finder."
                        : "Select an item to move it to the Trash. Double-click a folder to open it."),
                result: store.message
            )
            Spacer()
            if let scanned {
                Text("Scanned \(scanned.formatted(date: .omitted, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(selected.map { wording($0).button } ?? "Move to Trash…") {
                if let item = selected { moveToTrash(item) }
            }
            .removalStyle(.trash)
            .disabled(selected.map { !canTrash($0) } ?? true)
            .help(
                "Select a file or folder to move it to the Trash. Top-level folders stay."
            )
        }
        .glassBar()
    }
}
