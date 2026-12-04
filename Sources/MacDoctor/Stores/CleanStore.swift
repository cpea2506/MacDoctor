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

        let fileManager = FileManager.default
        let base = fileManager.homeDirectoryForCurrentUser
        var urls: [URL] = []

        let logs = base.appendingPathComponent("Library/Logs")
        if let items = try? fileManager.contentsOfDirectory(
            at: logs, includingPropertiesForKeys: nil)
        {
            urls += items
        }

        for app in ["discord", "Slack"] {
            let dir = base.appendingPathComponent("Library/Application Support/\(app)")
            for subdir in Self.cacheSubdirs {
                let url = dir.appendingPathComponent(subdir)
                if fileManager.fileExists(atPath: url.path) {
                    urls.append(url)
                }
            }
            if let items = try? fileManager.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil)
            {
                urls += items.filter { $0.lastPathComponent.hasPrefix("StaleCookies-") }
            }
        }

        let aerials = base.appendingPathComponent(
            "Library/Application Support/com.apple.wallpaper/aerials")
        if let items = try? fileManager.contentsOfDirectory(
            at: aerials, includingPropertiesForKeys: nil)
        {
            urls += items
        }

        // Xcode rebuilds these on the next build, but not while it is running and using them.
        let xcodeRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.apple.dt.Xcode"
        }
        if !xcodeRunning {
            let derived = base.appendingPathComponent("Library/Developer/Xcode/DerivedData")
            if let items = try? fileManager.contentsOfDirectory(
                at: derived, includingPropertiesForKeys: nil)
            {
                urls += items
            }
            urls.append(base.appendingPathComponent("Library/Caches/com.apple.dt.Xcode"))
        }

        var targets: [CleanTarget] = []
        for url in urls {
            let size = await FileSize.of(url)
            if size > 0 {
                targets.append(CleanTarget(path: url, bytes: size))
            }
        }

        targets = targets.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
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
