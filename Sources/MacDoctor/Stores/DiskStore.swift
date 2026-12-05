import AppKit
import MacDoctorCore
import Observation

/// Space on the startup disk: the volume reading behind the storage banner, and the Disk page's
/// scans of big files, folders and deep folders.
@Observable
@MainActor
final class DiskStore {
    var report: DiskReport?
    var scannedAt: Date?
    var isScanning = false
    /// Space on the startup disk. Refreshed every half minute and on re-focus: a cheap volume read.
    var storage: StorageInfo?
    /// Hotspots: the places where space piles up, each listed once, largest first.
    var hotspots: [DiskItem] = []
    var hotspotsScannedAt: Date?
    var isFindingHotspots = false
    var message: String?
    /// Folder contents already read, so going back and forth does not run `du` again.
    /// Dropped whenever a scan runs, since sizes may have changed.
    private(set) var folderCache: [String: [DiskItem]] = [:]

    /// Reads the volume, the home folders and the big files, then the hotspots. Starts
    /// nothing if a scan is already running.
    func scanAll() async {
        await scan()
        await findHotspots()
    }

    /// Scans once, the first time the Disk page opens.
    func ensureScanned() async {
        if report == nil, !isScanning, !isFindingHotspots {
            await scanAll()
        }
    }

    func scan() async {
        guard !isScanning else {
            return
        }
        isScanning = true
        defer { isScanning = false }

        let home = NSHomeDirectory()

        async let dfOut = CommandRunner.run("/bin/df", ["-k", "/System/Volumes/Data"])
        async let homeOut = CommandRunner.run("/usr/bin/du", ["-k", "-d1", home])
        async let filesOut = CommandRunner.run(
            "/usr/bin/find",
            [home, "-xdev", "-type", "f", "-size", "+1G", "-exec", "du", "-k", "{}", "+"]
        )

        var fresh = DiskReport()
        SystemParsers.parseVolume(await dfOut, into: &fresh)
        fresh.homeFolders = SystemParsers.diskItems(from: await homeOut)
        // `find -size` tests the length on paper, so a sparse file can pass it while using almost
        // no space. `du` reports space used, so keep only what really takes over 1 GB.
        fresh.bigFiles = SystemParsers.diskItems(from: await filesOut).filter {
            $0.bytes >= 1 << 30
        }

        folderCache = [:]
        report = fresh
        scannedAt = Date()
    }

    /// What is directly inside one folder, largest first. Used to drill down from the Disk list.
    func listFolder(_ path: String) async -> [DiskItem] {
        if let cached = folderCache[path] {
            return cached
        }
        // `du -d1` lists subfolders only, so a folder holding one huge file would look empty. Asking
        // `du` for each child instead covers files too.
        let output = await CommandRunner.run(
            "/usr/bin/find",
            [path, "-mindepth", "1", "-maxdepth", "1", "-exec", "/usr/bin/du", "-skx", "{}", "+"],
            timeout: 120)
        let items = SystemParsers.children(of: path, from: output)
        folderCache[path] = items
        return items
    }

    /// Finds the hotspots: nested folders under home and inside Library, where space actually hides.
    func findHotspots() async {
        guard !isFindingHotspots else {
            return
        }
        isFindingHotspots = true
        defer { isFindingHotspots = false }

        let home = NSHomeDirectory()
        let library = (home as NSString).appendingPathComponent("Library")

        async let homeOut = CommandRunner.run("/usr/bin/du", ["-kx", "-d", "2", home])
        async let libraryOut = CommandRunner.run("/usr/bin/du", ["-kx", "-d", "3", library])

        var byPath: [String: DiskItem] = [:]
        let homeItems = SystemParsers.deepItems(from: await homeOut, root: home)
        let libraryItems = SystemParsers.deepItems(from: await libraryOut, root: library)
        for item in homeItems + libraryItems {
            byPath[item.path] = item
        }

        folderCache = [:]
        hotspots = SystemParsers.collapsingNested(Array(byPath.values))
            .sorted { $0.bytes > $1.bytes }
            .prefix(300)
            .map { $0 }
        hotspotsScannedAt = Date()
    }

    /// Moves one item to the Trash, which can be undone, and drops it from every list.
    /// Returns whether it moved.
    func moveToTrash(_ item: DiskItem) async -> Bool {
        guard DiskGuard.canTrash(item.path) else {
            return false
        }
        let name = (item.path as NSString).lastPathComponent
        let wording = RemovalWording(.trash, subject: RemovalWording.subject(name: name, count: 1))
        if let error = await Trash.recycle([item.path]) {
            message = wording.failure(error)
            return false
        }
        report?.bigFiles.removeAll { $0.id == item.id }
        report?.homeFolders.removeAll { $0.id == item.id }
        hotspots.removeAll { $0.id == item.id }
        folderCache = folderCache.mapValues { $0.filter { $0.id != item.id } }
        folderCache[item.path] = nil
        message = wording.done
        refreshStorage()
        return true
    }

    func refreshStorage() {
        storage = Self.readStorage()
    }

    /// Share of the startup disk that is free, from two cheap volume reads (no process is spawned).
    static func diskFreeFraction() -> Double? {
        readStorage()?.freeFraction
    }

    static func readStorage() -> StorageInfo? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
        ])
        guard let free = values?.volumeAvailableCapacityForImportantUsage,
            let total = values?.volumeTotalCapacity, total > 0
        else {
            return nil
        }
        return StorageInfo(totalBytes: Int64(total), freeBytes: free)
    }

    static func availableBytes() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey
        ])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }
}
