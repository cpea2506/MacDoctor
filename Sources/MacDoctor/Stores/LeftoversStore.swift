import AppKit
import MacDoctorCore
import Observation

/// Settings, caches and data left behind by apps that were removed.
@Observable
@MainActor
final class LeftoversStore {
    /// Files left in ~/Library by apps that can no longer be found.
    var rows: [LeftoverItem] = []
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    func scan() async {
        guard !isScanning else {
            return
        }

        isScanning = true
        message = nil
        defer { isScanning = false }

        let candidates = await Task.detached { Self.leftoverCandidates() }.value

        // An app that is running is plainly still here, whatever the lookups say.
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let found = await InstalledApps.lookUp(Set(candidates.map(\.id)).subtracting(running))
        let installed = await InstalledApps.allBundleIDs()
        guard let found, let installed else {
            rows = []
            message = "Spotlight could not list the installed apps, so nothing was scanned."
            scannedAt = Date()

            return
        }

        let stale = candidates.filter {
            !running.contains($0.id) && !found.isInstalled($0.id)
                && !LeftoverScanner.belongsToInstalled($0.id, installed: installed)
        }

        var items: [LeftoverItem] = []

        let sizes = await FileSize.sizes(of: stale.map { URL(fileURLWithPath: $0.path) })

        for (candidate, bytes) in zip(stale, sizes) {
            items.append(
                LeftoverItem(
                    path: candidate.path, bundleID: candidate.id, kind: candidate.kind,
                    bytes: bytes ?? 0))
        }

        rows = items.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    /// Finds items in ~/Library named after a bundle identifier, off the main thread.
    nonisolated private static func leftoverCandidates() -> [(
        path: String, id: String, kind: String
    )] {
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library")
        var candidates: [(path: String, id: String, kind: String)] = []

        for location in LeftoverScanner.locations {
            let folder = library.appendingPathComponent(location.folder)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []

            for name in names {
                if let id = LeftoverScanner.bundleID(fromItemName: name, stripping: location.suffix)
                {
                    candidates.append((folder.appendingPathComponent(name).path, id, location.kind))
                }
            }
        }

        return candidates
    }

    func trash(_ ids: Set<LeftoverItem.ID>) async {
        let chosen = rows.filter { ids.contains($0.id) }
        guard !chosen.isEmpty else {
            return
        }

        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count, size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })))
        message = error.map(wording.failure) ?? wording.done
        await scan()
    }
}
