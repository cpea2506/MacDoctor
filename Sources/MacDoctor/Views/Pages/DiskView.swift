import AppKit
import MacDoctorCore
import SwiftUI

private enum DiskFilter: String, CaseIterable, Identifiable {
    case hotspots = "Hotspots"
    case files = "Files"
    case folders = "Folders"

    var id: String {
        rawValue
    }
}

struct DiskView: View {
    let store: DiskStore
    @State private var filter: DiskFilter = .hotspots
    @State private var selection: Set<DiskItem.ID> = []
    @State private var query = ""
    /// The folders opened by double-clicking, outermost first, where empty means the scan list.
    @State private var trail: [String] = []
    /// The folders left with Back so Forward can return to them, cleared by any other move.
    @State private var forward: [String] = []
    @State private var children: [DiskItem] = []
    @State private var isLoadingFolder = false
    @State private var loading: Task<Void, Never>?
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

    private var visibleItems: [DiskItem] {
        (trail.isEmpty ? tableItems : children).matching(query) { [$0.path] }
    }

    /// Only the table needs the order, so everything else reads the list unsorted.
    private var displayedItems: [DiskItem] {
        visibleItems.sorted(using: sortOrder)
    }

    private var selected: [DiskItem] {
        visibleItems.filter { selection.contains($0.id) }
    }

    /// The selection the guard allows, since a top-level folder stays even when it is selected.
    private var trashable: [DiskItem] {
        selected.filter(canTrash)
    }

    private func wording(_ items: [DiskItem]) -> RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                name: items.first.map { ($0.path as NSString).lastPathComponent },
                count: items.count,
                size: items.count > 1 ? formatBytes(items.reduce(0) { $0 + $1.bytes }) : nil))
    }

    private func canTrash(_ item: DiskItem) -> Bool {
        DiskGuard.canTrash(item.path)
    }

    private func moveToTrash(_ items: [DiskItem]) {
        Task {
            _ = await store.moveToTrash(items)
            let ids = Set(
                items.filter { !FileManager.default.fileExists(atPath: $0.path) }.map(\.id))
            children.removeAll { ids.contains($0.id) }
            selection.subtract(ids)
        }
    }

    private var showsTable: Bool {
        !trail.isEmpty
            || (filter == .hotspots ? store.hotspotsScannedAt != nil : store.report != nil)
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
                            ProgressView("Loading folder…")
                        }
                    }
                footer
            } else {
                placeholder
            }
        }
        .navigationTitle("Disk")
        .task { await store.ensureScanned() }
        .searchable(text: $query, prompt: "Search files and folders")
        .onChange(of: query) {
            selection.formIntersection(visibleItems.map(\.id))
        }
        .pageActions(
            scan: isScanning ? nil : { Task { await scan() } },
            showInFinder: selection.isEmpty ? nil : { reveal(selection) },
            destructiveTitle: trashable.isEmpty ? nil : wording(trashable).button,
            destructive: trashable.isEmpty ? nil : { moveToTrash(trashable) }
        )
        .onChange(of: selection) { store.message = nil }
        .onChange(of: filter) { resetTrail() }
        // A rescan replaces the sizes, so the folder being viewed must reload.
        .onChange(of: store.scannedAt) { showCurrentFolder() }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button(action: back) { Label("Back", systemImage: "chevron.backward") }
                    .disabled(trail.isEmpty)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Back (⌘[)")
                Button(action: goForward) { Label("Forward", systemImage: "chevron.forward") }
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
                        ProgressView().controlSize(.small).accessibilityLabel("Measuring")
                    } else {
                        Text(item.sizeText).monospacedDigit()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(100)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: DiskItem.ID.self) { ids in
            if ids.count == 1, let item = visibleItems.first(where: { $0.id == ids.first }),
                isFolder(item.path)
            {
                Button("Open Folder") { open(ids) }
            }

            Button("Show in Finder") {
                reveal(ids)
            }
            let items = visibleItems.filter { ids.contains($0.id) && canTrash($0) }

            if !items.isEmpty {
                Divider()
                Button(wording(items).button) { moveToTrash(items) }
            }
        } primaryAction: { ids in
            open(ids)
        }
    }

    @ViewBuilder private var placeholder: some View {
        if filter == .hotspots {
            ScanningView(
                icon: "sparkle.magnifyingglass", title: "Analyzing folders…",
                message:
                    "Looks inside your home folder and Library to find where space really goes."
            )
        } else {
            ScanningView(
                icon: "internaldrive", title: "Scanning…",
                message:
                    "Reads volume usage, the largest home folders and the big files."
            )
        }
    }

    private func scan() async {
        await store.scanAll()
    }

    private func reveal(_ ids: Set<DiskItem.ID>) {
        guard let id = ids.first, let item = visibleItems.first(where: { $0.id == id }) else {
            return
        }

        revealInFinder(item.path)
    }

    /// Excludes apps and other packages, which open as one item.
    private func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false

        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue && !NSWorkspace.shared.isFilePackage(atPath: path)
    }

    private func open(_ ids: Set<DiskItem.ID>) {
        guard let id = ids.first, let item = visibleItems.first(where: { $0.id == id }) else {
            return
        }

        if isFolder(item.path) {
            forward = []
            trail.append(item.path)
            startLoading()
        } else {
            revealInFinder(item.path)
        }
    }

    /// Replaces the running load, so Back then Forward never leaves two measuring the same folder.
    private func startLoading() {
        loading?.cancel()
        loading = Task { await loadCurrentFolder() }
    }

    private func loadCurrentFolder() async {
        guard let path = trail.last else {
            return
        }

        isLoadingFolder = true
        children = []
        let entries = await store.entries(in: path)
        // Ignore the answer if the user has already moved on to another folder.
        guard trail.last == path, !Task.isCancelled else {
            return
        }

        children = entries
        isLoadingFolder = false
        await measureFolders(in: path)
    }

    /// Fills in sizes as each folder finishes so the list is usable at once, never from a cache.
    private func measureFolders(in path: String) async {
        let pending = children.filter(\.isMeasuring)
        let parallel = min(max(ProcessInfo.processInfo.activeProcessorCount / 2, 2), 8)
        await withTaskGroup(of: (DiskItem.ID, Int64?).self) { group in
            var queue = pending.makeIterator()

            for _ in 0..<parallel {
                if let item = queue.next() {
                    group.addTask { (item.id, await FileSize.of(URL(fileURLWithPath: item.path))) }
                }
            }

            for await (id, bytes) in group {
                guard trail.last == path, !Task.isCancelled else {
                    group.cancelAll()

                    return
                }

                if let index = children.firstIndex(where: { $0.id == id }) {
                    children[index].bytes = bytes ?? 0
                    children[index].isUnmeasurable = bytes == nil
                    children[index].isMeasuring = false
                }

                if let item = queue.next() {
                    group.addTask { (item.id, await FileSize.of(URL(fileURLWithPath: item.path))) }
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

    private func goTo(_ depth: Int) {
        forward = []
        trail = Array(trail.prefix(depth))
        showCurrentFolder()
    }

    private func showCurrentFolder() {
        if trail.isEmpty {
            children = []
            isLoadingFolder = false
        } else {
            startLoading()
        }
    }

    private var pathBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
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
                        } else {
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
            .scrollIndicators(.hidden)
            .background(.bar)
            .onChange(of: trail) { proxy.scrollTo(trail.count - 1, anchor: .trailing) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Path")
    }

    private var selectionTitle: String? {
        switch selected.count {
        case 0: nil
        case 1: (selected[0].path as NSString).lastPathComponent
        default: "\(selected.count) selected"
        }
    }

    private var selectionHint: String? {
        switch selected.count {
        case 0:
            nil
        case 1:
            "\(selected[0].sizeText) · "
                + (selected[0].path as NSString).abbreviatingWithTildeInPath
        default:
            formatBytes(selected.reduce(0) { $0 + $1.bytes })
        }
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
                title: selectionTitle
                    ?? (trail.isEmpty
                        ? "\(tableItems.count) \(label)" : "\(children.count) items inside"),
                hint: selectionHint
                    ?? (filter == .files
                        ? "Select files to move them to the Trash. Double-click to show one in Finder."
                        : "Select items to move them to the Trash. Double-click a folder to open it."),
                result: store.message)
            Spacer()
            if let scanned {
                Text("Scanned \(scanned.formatted(date: .omitted, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button(trashable.isEmpty ? "Move to Trash" : wording(trashable).button) {
                moveToTrash(trashable)
            }
            .removalStyle(.trash)
            .disabled(trashable.isEmpty)
            .help("Select files or folders to move them to the Trash. Top-level folders stay.")
        }
        .glassBar()
    }
}

#Preview("Disk") {
    let store = DiskStore()
    store.storage = StorageInfo(
        totalBytes: 500_000_000_000, freeBytes: 140_000_000_000, purgeableBytes: 20_000_000_000)
    store.hotspots = [
        DiskItem(bytes: 60_000_000_000, path: "/Users/example/Library/Application Support/Example"),
        DiskItem(bytes: 25_000_000_000, path: "/Users/example/Library/Developer/Xcode"),
        DiskItem(bytes: 9_000_000_000, path: "/Users/example/Library/Caches"),
    ]
    store.hotspotsScannedAt = Date()
    store.report = DiskReport()
    store.scannedAt = Date()

    return DiskView(store: store)
}
