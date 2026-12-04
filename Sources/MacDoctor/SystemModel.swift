import AppKit
import Foundation
import MacDoctorCore
import Observation

/// Collects system state and runs the safe cleanup. All models and parsers live in
/// `MacDoctorCore`; this class only does I/O and publishes results to SwiftUI.
@Observable
@MainActor
final class SystemModel {
    var health = HealthSnapshot()
    var disk: DiskReport?
    var cleanTargets: [CleanTarget] = []
    var isScanningDisk = false
    /// Kernel extensions and privileged helpers left behind by apps that are gone.
    var systemLeftovers: [SystemLeftover] = []
    var systemLeftoversScannedAt: Date?
    var isScanningSystemLeftovers = false
    var systemLeftoversMessage: String?
    /// Network services, and the names of the ones whose owning app can no longer be found.
    var networkServices: [NetworkService] = []
    var staleNetworkServices: Set<String> = []
    var networkLoaded = false
    var isLoadingNetwork = false
    var networkMessage: String?
    /// Old Xcode and device data, and how many simulators are unavailable.
    var developerItems: [DeveloperItem] = []
    var unavailableSimulators = 0
    var developerScannedAt: Date?
    var isScanningDeveloper = false
    var developerMessage: String?
    /// Files in ~/Downloads that nothing has touched for 90 days.
    var downloads: [DownloadItem] = []
    var downloadsScannedAt: Date?
    var isScanningDownloads = false
    var downloadsMessage: String?
    /// Wi-Fi networks this Mac remembers, and which one it is connected to now.
    var wifiNetworks: [String] = []
    var wifiConnected: String?
    var wifiDevice: String?
    var wifiLoaded = false
    var isLoadingWiFi = false
    var wifiMessage: String?
    /// Space on the startup disk. Refreshed every half minute and on re-focus: a cheap volume read.
    var storage: StorageInfo?
    /// Privacy permissions from the TCC database, and whether MacDoctor was allowed to read it.
    var permissions: [PermissionRow] = []
    var permissionsAccessDenied = false
    var isRemovingPermissions = false
    /// Files left in ~/Library by apps that can no longer be found.
    var leftovers: [LeftoverItem] = []
    var leftoversScannedAt: Date?
    var isScanningLeftovers = false
    var leftoversMessage: String?
    var permissionsMessage: String?
    var isLoadingPermissions = false
    /// Result of the last app removal, shown in the Apps bar.
    var appsMessage: String?
    var isScanningClean = false
    var status = "Ready."
    var lastFreedMB: Int?
    /// Items the last clean could not delete (in use, or protected).
    var lastCleanFailures = 0
    var hasFullDiskAccess = false
    var lastUpdated = Date()
    var diskScannedAt: Date?
    var cleanScannedAt: Date?

    /// Folders found by the deep analysis, largest first.
    var deepFolders: [DiskItem] = []
    var deepScannedAt: Date?
    var isDeepScanning = false

    /// Seconds between automatic health samples while the Health tab is visible.
    var refreshInterval: TimeInterval = 3

    /// Recent page-in rates, oldest first. Drawn as a sparkline.
    var pageInHistory: [Double] = []

    /// Set by the screens that show live numbers. They decide how often health is sampled.
    var healthVisible = false
    var popoverVisible = false
    /// Processes the menu bar has already asked to quit, so it can offer Force Quit next.
    var quitRequested: Set<Int> = []
    /// Result of the last menu bar action ("Finder relaunched.", "Cancelled."). Kept apart from
    /// `status`, which health sampling rewrites every few seconds.
    var actionMessage: String?

    private var monitoringTask: Task<Void, Never>?
    private var nudgeTracker = NudgeTracker()

    private var lastPageSample: (pages: Int, at: Date)?

    private static let cacheSubdirs = [
        "Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache",
        "GPUPersistentCache", "GraphiteDawnCache", "Service Worker", "Shared Dictionary",
        "VideoDecodeStats", "Crashpad", "logs", "blob_storage",
    ]

    /// Results of the read-only system checks, in `DoctorChecks.all` order.
    var checks: [CheckResult] = []
    var checksRanAt: Date?
    var isChecking = false

    var apps: [AppInfo] = []
    var appsScannedAt: Date?
    var isScanningApps = false
    var startup: [StartupItem] = []
    var startupScannedAt: Date?

    func scanApps() async {
        isScanningApps = true
        defer { isScanningApps = false }
        apps = await AppScanner.scan()
        appsScannedAt = Date()
    }

    func scanStartup() async {
        let agents = await Task.detached { StartupItem.scan() }.value
        // Login items live in System Settings; System Events is the only simple way to list them.
        let reply = await CommandRunner.runChecked(
            "/usr/bin/osascript",
            ["-e", "tell application \"System Events\" to get the name of every login item"])
        // A failed call (no permission yet) lists nothing, decided by the exit status.
        let loginItems =
            reply.exitStatus == 0 ? StartupItem.loginItems(fromOsascript: reply.output) : []
        startup = loginItems + agents
        startupScannedAt = Date()
    }

    /// Removes a startup item. Plists are unloaded and moved to the Trash, so it is undoable.
    /// System-wide items trigger the macOS administrator password prompt.
    func removeStartupItem(_ item: StartupItem) async {
        if item.scope == "Login Item" {
            _ = await CommandRunner.run(
                "/usr/bin/osascript", ["-e", StartupItem.removeLoginItemScript(name: item.label)])
        } else if item.needsAdmin {
            guard
                item.path.hasPrefix("/Library/LaunchAgents/")
                    || item.path.hasPrefix("/Library/LaunchDaemons/")
            else {
                return
            }
            let name = (item.path as NSString).lastPathComponent
            let trash = (NSHomeDirectory() as NSString).appendingPathComponent(
                ".Trash/\(Int(Date().timeIntervalSince1970))-\(name)")
            let command = StartupItem.adminRemovalCommand(
                path: item.path, trashPath: trash,
                domain: item.scope == "Daemon" ? "system" : "gui/\(getuid())",
                owner: "\(getuid()):\(getgid())")
            switch await AdminScript.run(
                command, prompt: "MacDoctor wants to remove \(item.label).")
            {
            case .success:
                break
            case .cancelled:
                status = "Cancelled."
                return
            case .failed(let reason):
                status = item.removalWording.failure(reason)
                return
            }
        } else {
            // Never touch anything outside the user's own LaunchAgents folder.
            let folder = (NSHomeDirectory() as NSString).appendingPathComponent(
                "Library/LaunchAgents/")
            guard item.path.hasPrefix(folder) else {
                return
            }
            _ = await CommandRunner.run(
                "/bin/launchctl", ["bootout", "gui/\(getuid())", item.path])
            do {
                try FileManager.default.trashItem(
                    at: URL(fileURLWithPath: item.path), resultingItemURL: nil)
            } catch {
                status = item.removalWording.failure(error.localizedDescription)
                return
            }
        }
        status = item.removalWording.done
        await scanStartup()
    }

    // MARK: - Checks

    var runningChecks: Set<String> = []

    func runCheck(_ check: DoctorCheck) async {
        runningChecks.insert(check.id)
        defer { runningChecks.remove(check.id) }
        let result = await check.run()
        let order = DoctorChecks.all.map(\.id)
        checks = (checks.filter { $0.id != check.id } + [result])
            .sorted { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
    }

    func runChecks() async {
        isChecking = true
        defer { isChecking = false }
        checks = []
        let order = DoctorChecks.all.map(\.id)
        await withTaskGroup(of: CheckResult.self) { group in
            for check in DoctorChecks.all {
                group.addTask { await check.run() }
            }
            for await result in group {
                checks.append(result)
                checks.sort { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
            }
        }
        checksRanAt = Date()
    }

    // MARK: - Monitoring

    /// Samples health for the whole app, not for one window: the menu bar needs it with every window
    /// closed. Fast while something live is on screen, slow while only the menu bar icon shows,
    /// and paused when nothing needs it.
    func startMonitoring() {
        guard monitoringTask == nil else {
            return
        }
        monitoringTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else {
                    return
                }
                if let seconds = self.pollInterval() {
                    await self.refreshHealth()
                    try? await Task.sleep(for: .seconds(seconds))
                } else {
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
    }

    private func pollInterval() -> TimeInterval? {
        if healthVisible || popoverVisible {
            return refreshInterval
        }
        let menuBarShown = UserDefaults.standard.object(forKey: "showInMenuBar") as? Bool ?? true
        return menuBarShown ? 10 : nil
    }

    // MARK: - Health

    func refreshHealth() async {
        async let vmOut = CommandRunner.run("/usr/bin/vm_stat", [])
        async let sysOut = CommandRunner.run(
            "/usr/sbin/sysctl",
            [
                "-n", "vm.loadavg", "vm.swapusage", "hw.pagesize",
                "kern.memorystatus_vm_pressure_level", "kern.boottime",
            ])
        async let psOut = CommandRunner.run("/bin/ps", ["-Ao", "pid,uid,%cpu,rss,comm"])

        let vmText = await vmOut
        let sysLines = (await sysOut).split(separator: "\n", omittingEmptySubsequences: false)
        let loadText = sysLines.first.map(String.init) ?? ""
        let swapText = sysLines.count > 1 ? String(sysLines[1]) : ""
        func line(_ index: Int) -> String {
            sysLines.indices.contains(index) ? String(sysLines[index]) : ""
        }
        let pageSize = Int(line(2).trimmingCharacters(in: .whitespaces)) ?? 16_384
        let processes = SystemParsers.processes(from: await psOut)

        var snapshot = HealthSnapshot()
        snapshot.loadAverage = SystemParsers.loadAverage(from: loadText)
        snapshot.cpuCount = ProcessInfo.processInfo.activeProcessorCount
        snapshot.pressure = SystemParsers.memoryPressure(from: line(3))
        snapshot.thermal =
            ThermalLevel(rawValue: ProcessInfo.processInfo.thermalState.rawValue) ?? .nominal
        snapshot.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        let uptime = DoctorChecks.uptime(from: line(4))
        snapshot.uptimeSummary = uptime.0 == .skipped ? nil : uptime.1
        snapshot.restartSuggested = uptime.0 == .warn
        snapshot.diskFreeFraction = Self.diskFreeFraction()
        snapshot.freeMB = SystemParsers.megabytes(
            SystemParsers.value(after: "Pages free:", in: vmText),
            pageSize: pageSize
        )
        snapshot.compressorMB = SystemParsers.megabytes(
            SystemParsers.value(after: "occupied by compressor:", in: vmText),
            pageSize: pageSize
        )
        snapshot.wiredMB = SystemParsers.megabytes(
            SystemParsers.value(after: "Pages wired down:", in: vmText),
            pageSize: pageSize
        )
        (snapshot.swapTotalMB, snapshot.swapUsedMB) = SystemParsers.swap(from: swapText)
        snapshot.topCPU = Array(processes.sorted { $0.cpu > $1.cpu }.prefix(8))
        snapshot.topMem = Array(processes.sorted { $0.rssKB > $1.rssKB }.prefix(8))

        // Page-in rate comes from the delta since the previous sample, so no sleep is needed.
        let pages = SystemParsers.value(after: "Pageins:", in: vmText)
        let now = Date()
        if let last = lastPageSample, now > last.at {
            let elapsed = now.timeIntervalSince(last.at)
            snapshot.pageInsPerSec = max(0, Int(Double(pages - last.pages) / elapsed))
        }
        lastPageSample = (pages, now)

        health = snapshot
        lastUpdated = now
        status = snapshot.verdictText

        if UserDefaults.standard.bool(forKey: "nudges") {
            for nudge in nudgeTracker.evaluate(snapshot, now: now) {
                NudgeDelivery.post(nudge)
            }
        }

        pageInHistory.append(Double(snapshot.pageInsPerSec))
        if pageInHistory.count > 60 {
            pageInHistory.removeFirst(pageInHistory.count - 60)
        }
    }

    // MARK: - Full Disk Access

    /// TCC protects its own database, so actually opening it proves Full Disk Access. The system
    /// copy exists on every Mac; the per-user copy is often absent. `isReadableFile` would not do:
    /// the file is mode 644, so it says yes even without access.
    func checkFullDiskAccess() {
        let fd = open(Self.systemTCCPath, O_RDONLY)
        let granted = fd >= 0
        if granted {
            close(fd)
        }
        // Only write on change: this runs on every re-focus and a redundant write re-renders every screen.
        if granted != hasFullDiskAccess {
            hasFullDiskAccess = granted
        }
    }

    func requestFullDiskAccess() {
        // The pre-Ventura `com.apple.preference.security` pane no longer deep-links.
        let url = URL(
            string:
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
        )
        guard let url else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Disk

    func refreshDisk() async {
        isScanningDisk = true
        defer { isScanningDisk = false }

        let home = NSHomeDirectory()

        async let dfOut = CommandRunner.run("/bin/df", ["-k", "/System/Volumes/Data"])
        async let homeOut = CommandRunner.run("/usr/bin/du", ["-k", "-d1", home])
        async let filesOut = CommandRunner.run(
            "/usr/bin/find",
            [home, "-xdev", "-type", "f", "-size", "+1G", "-exec", "du", "-k", "{}", "+"]
        )

        var report = DiskReport()
        SystemParsers.parseVolume(await dfOut, into: &report)
        report.homeFolders = SystemParsers.diskItems(from: await homeOut)
        report.bigFiles = SystemParsers.diskItems(from: await filesOut)

        disk = report
        diskScannedAt = Date()
        status = "Disk scanned."
    }

    /// What is directly inside one folder, largest first. Used to drill down from the Disk list.
    func listFolder(_ path: String) async -> [DiskItem] {
        let output = await CommandRunner.run("/usr/bin/du", ["-kx", "-d1", path], timeout: 120)
        return SystemParsers.children(of: path, from: output)
    }

    /// Deeper pass: nested folders under home and inside Library, where space actually hides.
    func deepAnalyze() async {
        isDeepScanning = true
        defer { isDeepScanning = false }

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

        deepFolders = byPath.values
            .sorted { $0.bytes > $1.bytes }
            .prefix(300)
            .map { $0 }
        deepScannedAt = Date()
        status = "Deep analysis: \(deepFolders.count) folders."
    }

    // MARK: - Clean

    func scanClean() async {
        isScanningClean = true
        defer { isScanningClean = false }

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
            let size = await Self.size(of: url)
            if size > 0 {
                targets.append(CleanTarget(path: url, bytes: size))
            }
        }

        cleanTargets = targets.sorted { $0.bytes > $1.bytes }
        cleanScannedAt = Date()
        status = cleanTargets.isEmpty ? "Nothing to clean." : "\(cleanTargets.count) safe targets."
    }

    func clean() async {
        isScanningClean = true
        defer { isScanningClean = false }

        let before = Self.availableBytes()
        let fileManager = FileManager.default

        var failures = 0
        var deleted = 0
        var deletedBytes: Int64 = 0
        for target in cleanTargets {
            do {
                try fileManager.removeItem(at: target.path)
                deleted += 1
                deletedBytes += target.bytes
            } catch {
                failures += 1
            }
        }

        let after = Self.availableBytes()
        lastFreedMB = Int(max(0, after - before) / 1_048_576)
        lastCleanFailures = failures

        await scanClean()
        let done = RemovalWording(
            .delete,
            subject: RemovalWording.subject(count: deleted, size: formatBytes(deletedBytes))
        ).done
        status = failures == 0 ? done : "\(done) \(failures) could not be deleted."
    }

    // MARK: - Helpers

    static func size(of url: URL) async -> Int64 {
        let output = await CommandRunner.run("/usr/bin/du", ["-sk", url.path])
        let kb = output.split(separator: "\t").first.flatMap { Int64($0) } ?? 0
        return kb * 1024
    }

    /// Share of the startup disk that is free, from two cheap volume reads (no process is spawned).
    static func diskFreeFraction() -> Double? {
        readStorage()?.freeFraction
    }

    func refreshStorage() {
        storage = Self.readStorage()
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
