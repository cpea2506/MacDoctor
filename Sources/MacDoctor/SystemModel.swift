import AppKit
import Foundation
import MacDoctorCore
import Observation

/// Collects system state and runs the safe cleanup. All models and parsers live in
/// `MacDoctorCore`; this class only does I/O and publishes results to SwiftUI.
@Observable
@MainActor
final class SystemModel {
    let checks = ChecksStore()
    let disk = DiskStore()
    let clean = CleanStore()
    let apps = AppsStore()
    let startup = StartupStore()
    let leftovers = LeftoversStore()
    let systemLeftovers = SystemLeftoversStore()
    let developer = DeveloperStore()
    let downloads = DownloadsStore()
    let network = NetworkStore()
    let wifi = WiFiStore()
    var health = HealthSnapshot()
    /// Privacy permissions from the TCC database, and whether MacDoctor was allowed to read it.
    var permissions: [PermissionRow] = []
    var permissionsAccessDenied = false
    var isRemovingPermissions = false
    var permissionsMessage: String?
    var isLoadingPermissions = false
    var status = "Ready."
    var hasFullDiskAccess = false
    var lastUpdated = Date()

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

    // MARK: - Checks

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
        snapshot.diskFreeFraction = DiskStore.diskFreeFraction()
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
        snapshot.suggestion =
            snapshot.topMem.first {
                ProcessGuard.canQuit(
                    $0, currentUID: getuid(), ownPID: ProcessInfo.processInfo.processIdentifier)
            }?.shortName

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

    // MARK: - Clean

    // MARK: - Helpers

}
