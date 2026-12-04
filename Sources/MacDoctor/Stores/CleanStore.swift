import AppKit
import MacDoctorCore
import Observation

/// Logs and app caches that can be deleted for good: found by a scan, deleted by a clean.
@Observable
@MainActor
final class CleanStore {
    var targets: [CleanTarget] = []
    var isScanning = false
    var scannedAt: Date?
    var freedMB: Int?
    /// Items the last clean could not delete (in use, or protected).
    var failedCount = 0

    private static let cacheSubdirs = [
        "Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache",
        "GPUPersistentCache", "GraphiteDawnCache", "Service Worker", "Shared Dictionary",
        "VideoDecodeStats", "Crashpad", "logs", "blob_storage",
    ]

    func scan() async {
        isScanning = true
        defer { isScanning = false }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let urls =
            logFiles(in: home) + chatAppCaches(in: home) + aerialVideos(in: home)
            + xcodeCaches(in: home)

        var found: [CleanTarget] = []
        for url in urls {
            let size = await FileSize.of(url)
            if size > 0 {
                found.append(CleanTarget(path: url, bytes: size))
            }
        }

        targets = found.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    /// What is directly inside a folder, or nothing when it is missing.
    private func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
            ?? []
    }

    private func logFiles(in home: URL) -> [URL] {
        contents(of: home.appendingPathComponent("Library/Logs"))
    }

    /// Discord and Slack keep their caches in a few folders next to the login data. Only the
    /// caches and the stale cookie files go, so the user stays signed in.
    private func chatAppCaches(in home: URL) -> [URL] {
        var urls: [URL] = []
        for app in ["discord", "Slack"] {
            let folder = home.appendingPathComponent("Library/Application Support/\(app)")
            let caches = Self.cacheSubdirs.map { folder.appendingPathComponent($0) }
            urls += caches.filter { FileManager.default.fileExists(atPath: $0.path) }
            urls += contents(of: folder).filter { $0.lastPathComponent.hasPrefix("StaleCookies-") }
        }
        return urls
    }

    private func aerialVideos(in home: URL) -> [URL] {
        contents(
            of: home.appendingPathComponent(
                "Library/Application Support/com.apple.wallpaper/aerials"))
    }

    /// Xcode rebuilds these on the next build, but not while it is running and using them.
    private func xcodeCaches(in home: URL) -> [URL] {
        let xcodeRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.apple.dt.Xcode"
        }
        guard !xcodeRunning else {
            return []
        }
        let derivedData = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        return contents(of: derivedData)
            + [home.appendingPathComponent("Library/Caches/com.apple.dt.Xcode")]
    }

    func clean() async {
        isScanning = true
        defer { isScanning = false }

        let before = DiskStore.availableBytes()
        let fileManager = FileManager.default

        var failed = 0
        for target in targets {
            do {
                try fileManager.removeItem(at: target.path)
            } catch {
                failed += 1
            }
        }

        let after = DiskStore.availableBytes()
        freedMB = Int(max(0, after - before) / 1_048_576)
        failedCount = failed

        await scan()
    }
}
