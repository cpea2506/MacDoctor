import AppKit
import MacDoctorCore
import Observation

/// Logs and caches that can be deleted for good: found by a scan, deleted for the ones the user
/// selects. Apps rebuild them as needed.
@Observable
@MainActor
final class CleanStore {
    var targets: [CleanTarget] = []
    var isScanning = false
    var scannedAt: Date?
    var freedMB: Int?
    var failedCount = 0
    /// Result of a system cache removal, which asks for the administrator password.
    var message: String?

    private static let cacheSubdirs = [
        "Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache",
        "GPUPersistentCache", "GraphiteDawnCache", "Service Worker", "Shared Dictionary",
        "VideoDecodeStats", "Crashpad", "logs", "blob_storage",
    ]

    func scan() async {
        guard !isScanning else {
            return
        }
        isScanning = true
        defer { isScanning = false }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let running = runningAppNames()
        // Package manager caches have their own place on the Developer Data page.
        let packageCaches = Set(
            DeveloperData.packageCacheFolders(home: home).map(\.url.path)
        )
        let userCaches = home.appendingPathComponent("Library/Caches")

        var candidates: [(url: URL, kind: String, needsAdmin: Bool)] = []
        func add(_ urls: [URL], _ kind: String, needsAdmin: Bool = false) {
            candidates += urls.map { ($0, kind, needsAdmin) }
        }
        add(logFiles(in: home), "Logs")
        add(chatAppCaches(in: home) + aerialVideos(in: home), "App caches")
        add(
            CleanRules.cacheFolders(
                in: userCaches,
                skipping: packageCaches,
                runningNames: running
            ),
            "App caches"
        )
        add(xcodeCaches(in: home), "Xcode")
        add(
            CleanRules.cacheFolders(
                in: URL(fileURLWithPath: "/Library/Caches"),
                runningNames: running
            ),
            "System caches",
            needsAdmin: true
        )

        var found: [CleanTarget] = []
        for candidate in candidates {
            let size = await FileSize.of(candidate.url)
            if size > 0 {
                found.append(
                    CleanTarget(
                        path: candidate.url,
                        bytes: size,
                        kind: candidate.kind,
                        needsAdmin: candidate.needsAdmin
                    )
                )
            }
        }

        targets = found.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    /// Bundle identifiers and names of the running apps: their caches are in use.
    private func runningAppNames() -> Set<String> {
        var names: Set<String> = []
        for app in NSWorkspace.shared.runningApplications {
            names.formUnion([app.bundleIdentifier, app.localizedName].compactMap { $0 })
        }
        return names
    }

    /// What is directly inside a folder, or nothing when it is missing.
    private func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil
        ))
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
            urls += contents(of: folder)
                .filter { $0.lastPathComponent.hasPrefix("StaleCookies-") }
        }
        return urls
    }

    private func aerialVideos(in home: URL) -> [URL] {
        contents(
            of: home.appendingPathComponent(
                "Library/Application Support/com.apple.wallpaper/aerials"
            )
        )
    }

    /// Xcode rebuilds these on the next build, but not while it is running and using them.
    private func xcodeCaches(in home: URL) -> [URL] {
        let xcodeRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.apple.dt.Xcode"
        }
        guard !xcodeRunning else {
            return []
        }
        let derivedData = home.appendingPathComponent(
            "Library/Developer/Xcode/DerivedData"
        )
        return contents(of: derivedData)
            + [home.appendingPathComponent("Library/Caches/com.apple.dt.Xcode")]
    }

    /// Deletes the chosen targets for good. System caches need the administrator password and go
    /// in one prompt; the rest are deleted directly.
    func clean(_ ids: Set<CleanTarget.ID>) async {
        let chosen = targets.filter { ids.contains($0.id) }
        guard !chosen.isEmpty else {
            return
        }
        isScanning = true
        message = nil

        let before = DiskStore.availableBytes()
        var failed = 0
        for target in chosen where !target.needsAdmin {
            do {
                try FileManager.default.removeItem(at: target.path)
            }
            catch {
                failed += 1
            }
        }

        let system = chosen.filter(\.needsAdmin)
        if !system.isEmpty {
            failed += await removeSystemCaches(system)
        }

        let after = DiskStore.availableBytes()
        freedMB = Int(max(0, after - before) / 1_048_576)
        failedCount = failed
        isScanning = false
        await scan()
    }

    /// Returns how many of them could not be deleted.
    private func removeSystemCaches(_ system: [CleanTarget]) async -> Int {
        guard
            let command = CleanRules.systemRemovalCommand(paths: system.map(\.path.path))
        else {
            return system.count
        }
        let outcome = await AdminScript.run(
            command,
            prompt: "MacDoctor wants to delete \(counted(system.count, "system cache"))."
        )
        switch outcome {
        case .success:
            return 0
        case .cancelled:
            message = "Cancelled."
        case .failed(let reason):
            message = RemovalWording(
                .delete,
                subject: RemovalWording.subject(count: system.count)
            )
            .failure(reason)
        }
        return system.count
    }
}
