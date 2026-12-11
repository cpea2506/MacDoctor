import AppKit
import MacDoctorCore
import Observation

/// The startup disk's space and the Disk page's scans of big files, folders and deep folders.
@Observable
@MainActor
final class DiskStore {
    var report: DiskReport?
    var scannedAt: Date?
    var isScanning = false
    /// The startup disk's space, refreshed often because reading the volume is cheap.
    var storage: StorageInfo?
    /// The places where space piles up, each listed once, largest first.
    var hotspots: [DiskItem] = []
    var hotspotsScannedAt: Date?
    var isFindingHotspots = false
    var message: String?

    /// Does nothing when a scan is already running so refreshes do not pile up.
    func scanAll() async {
        await findHotspots()
        await scan()
    }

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

        message = nil
        async let dfOut = CommandRunner.run("/bin/df", ["-k", "/System/Volumes/Data"])
        async let homeOut = CommandRunner.runChecked("/usr/bin/du", ["-k", "-d1", home])
        async let filesOut = CommandRunner.runChecked(
            "/usr/bin/find",
            [home, "-xdev", "-type", "f", "-size", "+1G", "-exec", "du", "-k", "{}", "+"]
        )

        var fresh = DiskReport()
        SystemParsers.parseVolume(await dfOut, into: &fresh)
        let homeResult = await homeOut
        let filesResult = await filesOut
        if homeResult.timedOut || filesResult.timedOut {
            message = "The scan ran out of time, so the list may be incomplete."
        }

        fresh.homeFolders = SystemParsers.diskItems(from: homeResult.output)
        // `find -size` tests the length on paper, so a sparse file can pass it while using almost
        // no space. `du` reports space used, so keep only what really takes over 1 GB.
        fresh.bigFiles = SystemParsers.diskItems(from: filesResult.output).filter {
            $0.bytes >= 1 << 30
        }

        report = fresh
        scannedAt = Date()
    }

    /// Lists a folder fresh each time because nothing is cached, so it is never out of date.
    func entries(in path: String) async -> [DiskItem] {
        await Task.detached { DiskListing.entries(in: URL(fileURLWithPath: path)) }.value
    }

    /// Finds nested folders under home and in Library, since that is where space actually hides.
    func findHotspots() async {
        guard !isFindingHotspots else {
            return
        }

        isFindingHotspots = true
        defer { isFindingHotspots = false }

        let home = NSHomeDirectory()
        let library = (home as NSString).appendingPathComponent("Library")

        message = nil
        async let homeOut = CommandRunner.runChecked("/usr/bin/du", ["-kx", "-d", "2", home])
        async let libraryOut = CommandRunner.runChecked("/usr/bin/du", ["-kx", "-d", "3", library])

        var byPath: [String: DiskItem] = [:]
        let homeResult = await homeOut
        let libraryResult = await libraryOut
        if homeResult.timedOut || libraryResult.timedOut {
            message = "The scan ran out of time, so the list may be incomplete."
        }

        let homeText = homeResult.output
        let homeItems =
            SystemParsers.deepItems(from: homeText, root: home)
            + SystemParsers.hiddenTopLevelItems(from: homeText, root: home)
        let libraryItems = SystemParsers.deepItems(from: libraryResult.output, root: library)

        for item in homeItems + libraryItems {
            byPath[item.path] = item
        }

        hotspots = SystemParsers.collapsingNested(Array(byPath.values))
            .sorted { $0.bytes > $1.bytes }
            .prefix(300)
            .map { $0 }
        hotspotsScannedAt = Date()
    }

    /// Moves the items to the Trash so the user can undo it, leaving out any the guard protects.
    func moveToTrash(_ items: [DiskItem]) async -> Bool {
        let chosen = items.filter { DiskGuard.canTrash($0.path) }
        guard !chosen.isEmpty else {
            return false
        }

        let bytes = chosen.reduce(0) { $0 + $1.bytes }
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                name: (chosen[0].path as NSString).lastPathComponent, count: chosen.count,
                size: chosen.count > 1 ? formatBytes(bytes) : nil))

        let error = await Trash.recycle(chosen.map(\.path))
        // A failed batch may still have moved some items, so only what is gone is dropped.
        let gone = chosen.filter {
            error == nil || !FileManager.default.fileExists(atPath: $0.path)
        }
        let ids = Set(gone.map(\.id))
        report?.bigFiles.removeAll { ids.contains($0.id) }
        report?.homeFolders.removeAll { ids.contains($0.id) }
        hotspots.removeAll { ids.contains($0.id) }
        refreshStorage()
        if let error {
            message = wording.failure(error)

            return false
        }

        message = wording.done

        return true
    }

    func refreshStorage() {
        storage = Self.readStorage()
    }

    /// Reads free space without spawning a process, so it is cheap enough to call often.
    nonisolated static func diskFreeFraction() -> Double? {
        readStorage()?.freeFraction
    }

    nonisolated static func readStorage() -> StorageInfo? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
            .volumeTotalCapacityKey,
        ])
        guard let free = values?.volumeAvailableCapacityForImportantUsage,
            let total = values?.volumeTotalCapacity, total > 0
        else {
            return nil
        }

        let raw = Int64(values?.volumeAvailableCapacity ?? 0)

        return StorageInfo(
            totalBytes: Int64(total), freeBytes: free, purgeableBytes: max(0, free - raw))
    }

    /// Counts only space that is free right now, so purgeable space that thinning turns into free
    /// space shows up as a change.
    static func rawAvailableBytes() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityKey])

        return Int64(values?.volumeAvailableCapacity ?? 0)
    }

    static func availableBytes() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey
        ])

        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }
}
