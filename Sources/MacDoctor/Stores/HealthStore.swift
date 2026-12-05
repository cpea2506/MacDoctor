import AppKit
import Foundation
import MacDoctorCore
import Observation

/// The live health of the Mac, sampled in the background for the menu bar and Health page,
/// plus the menu bar's one-click fixes.
@Observable
@MainActor
final class HealthStore {
    var snapshot = HealthSnapshot()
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
    /// Result of the last menu bar action ("Finder relaunched.", "Cancelled.").
    var actionMessage: String?

    /// Times the Mac struggled, kept on this Mac only.
    private(set) var slowMoments = SlowMomentLog.load()

    private var monitoringTask: Task<Void, Never>?
    private var nudgeTracker = NudgeTracker()

    private var lastPageSample: (pages: Int, at: Date)?

    /// Samples health app-wide so the menu bar works with every window closed.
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

    func refreshHealth() async {
        let readings = await Self.readSystem()
        let now = Date()
        var snapshot = Self.makeSnapshot(from: readings)
        snapshot.pageInsPerSec = pageInRate(vmStat: readings.vmStat, now: now)

        self.snapshot = snapshot
        lastUpdated = now
        postNudgesIfEnabled(for: snapshot, now: now)
        recordSlowMoment(snapshot, now: now)
        recordPageIns(snapshot.pageInsPerSec)
    }

    /// The values `sysctl` is asked for, in the order it prints them.
    private enum SysctlKey: Int, CaseIterable {
        case loadAverage, swapUsage, pageSize, memoryPressure, bootTime

        var name: String {
            switch self {
            case .loadAverage: "vm.loadavg"
            case .swapUsage: "vm.swapusage"
            case .pageSize: "hw.pagesize"
            case .memoryPressure: "kern.memorystatus_vm_pressure_level"
            case .bootTime: "kern.boottime"
            }
        }
    }

    /// What the system tools printed, before any of it is interpreted.
    private struct Readings {
        let vmStat: String
        let sysctlLines: [String]
        let processes: [ProcessSample]

        func sysctl(_ key: SysctlKey) -> String {
            sysctlLines.indices.contains(key.rawValue) ? sysctlLines[key.rawValue] : ""
        }
    }

    /// Runs the three tools at once so one sample takes only as long as the slowest.
    private static func readSystem() async -> Readings {
        async let vmStat = CommandRunner.run("/usr/bin/vm_stat", [])
        async let sysctl = CommandRunner.run(
            "/usr/sbin/sysctl", ["-n"] + SysctlKey.allCases.map(\.name))
        async let ps = CommandRunner.run("/bin/ps", ["-Ao", "pid,uid,%cpu,rss,comm"])

        return Readings(
            vmStat: await vmStat,
            sysctlLines: (await sysctl).split(separator: "\n", omittingEmptySubsequences: false)
                .map(String.init),
            processes: SystemParsers.processes(from: await ps))
    }

    /// Builds everything but the page-in rate, which needs the previous sample.
    private static func makeSnapshot(from readings: Readings) -> HealthSnapshot {
        let info = ProcessInfo.processInfo
        let vmStat = readings.vmStat
        let pageSize =
            Int(readings.sysctl(.pageSize).trimmingCharacters(in: .whitespaces)) ?? 16_384
        func megabytes(after label: String) -> Int {
            SystemParsers.megabytes(
                SystemParsers.value(after: label, in: vmStat), pageSize: pageSize)
        }

        var snapshot = HealthSnapshot()
        snapshot.loadAverage = SystemParsers.loadAverage(from: readings.sysctl(.loadAverage))
        snapshot.cpuCount = info.activeProcessorCount
        snapshot.pressure = SystemParsers.memoryPressure(from: readings.sysctl(.memoryPressure))
        snapshot.thermal = ThermalLevel(rawValue: info.thermalState.rawValue) ?? .nominal
        snapshot.lowPowerMode = info.isLowPowerModeEnabled
        snapshot.diskFreeFraction = DiskStore.diskFreeFraction()

        let (uptimeStatus, uptimeText) = DoctorChecks.uptime(from: readings.sysctl(.bootTime))
        snapshot.uptimeSummary = uptimeStatus == .skipped ? nil : uptimeText
        snapshot.restartSuggested = uptimeStatus == .warn

        snapshot.freeMB = megabytes(after: "Pages free:")
        snapshot.compressorMB = megabytes(after: "occupied by compressor:")
        snapshot.wiredMB = megabytes(after: "Pages wired down:")
        (snapshot.swapTotalMB, snapshot.swapUsedMB) = SystemParsers.swap(
            from: readings.sysctl(.swapUsage))

        snapshot.topCPU = Array(readings.processes.sorted { $0.cpu > $1.cpu }.prefix(8))
        snapshot.topMem = Array(readings.processes.sorted { $0.rssKB > $1.rssKB }.prefix(8))
        // The advice names the biggest memory user the user could actually close.
        snapshot.suggestion = snapshot.topMem.first { Self.canQuit($0) }?.shortName

        return snapshot
    }

    /// Returns the rate since the previous sample so no sleep is needed to measure it.
    private func pageInRate(vmStat: String, now: Date) -> Int {
        let pages = SystemParsers.value(after: "Pageins:", in: vmStat)
        defer { lastPageSample = (pages, now) }
        guard let last = lastPageSample, now > last.at else {
            return 0
        }

        let elapsed = now.timeIntervalSince(last.at)

        return max(0, Int(Double(pages - last.pages) / elapsed))
    }

    private func postNudgesIfEnabled(for snapshot: HealthSnapshot, now: Date) {
        guard UserDefaults.standard.bool(forKey: "nudges") else {
            return
        }

        for nudge in nudgeTracker.evaluate(snapshot, now: now) {
            NudgeDelivery.post(nudge)
        }
    }

    private func recordSlowMoment(_ snapshot: HealthSnapshot, now: Date) {
        guard UserDefaults.standard.object(forKey: "logSlowMoments") as? Bool ?? true else {
            return
        }

        let before = slowMoments
        slowMoments.observe(snapshot, now: now)

        if slowMoments != before {
            slowMoments.save()
        }
    }

    func clearSlowMoments() {
        slowMoments.clear()
        slowMoments.save()
    }

    /// Keeps the last 60 samples for the sparkline.
    private func recordPageIns(_ rate: Int) {
        pageInHistory.append(Double(rate))
        if pageInHistory.count > 60 {
            pageInHistory.removeFirst(pageInHistory.count - 60)
        }
    }

    static func canQuit(_ sample: ProcessSample) -> Bool {
        ProcessGuard.canQuit(
            sample, currentUID: getuid(), ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    /// Asks the app to quit first. Force Quit is offered only after this.
    func quit(_ sample: ProcessSample) {
        guard Self.canQuit(sample) else {
            return
        }

        quitRequested.insert(sample.id)
        if let app = NSRunningApplication(processIdentifier: pid_t(sample.id)) {
            app.terminate()
        } else {
            kill(pid_t(sample.id), SIGTERM)
        }

        actionMessage = "Asked \(sample.shortName) to quit."
    }

    func forceQuit(_ sample: ProcessSample) {
        guard Self.canQuit(sample) else {
            return
        }

        quitRequested.remove(sample.id)
        if let app = NSRunningApplication(processIdentifier: pid_t(sample.id)) {
            app.forceTerminate()
        } else {
            kill(pid_t(sample.id), SIGKILL)
        }

        actionMessage = "Force quit \(sample.shortName)."
    }

    /// Relaunches apps that start themselves again, the low-risk fix for a laggy desktop.
    func relaunch(_ appName: String) async {
        _ = await CommandRunner.run("/usr/bin/killall", [appName])
        actionMessage = "\(appName) relaunched."
    }

    func flushDNS() async {
        await runAsAdmin(
            "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder",
            prompt: "MacDoctor wants to flush the DNS cache.", success: "DNS cache flushed.")
    }

    /// Empties the file cache, though it often helps only briefly.
    func freeInactiveMemory() async {
        await runAsAdmin(
            "/usr/sbin/purge", prompt: "MacDoctor wants to free inactive memory.",
            success: "Inactive memory freed.")
        await refreshHealth()
    }

    func turnOffLowPowerMode() async {
        await runAsAdmin(
            "/usr/bin/pmset -a lowpowermode 0",
            prompt: "MacDoctor wants to turn off Low Power Mode.",
            success: "Low Power Mode is off.")
        await refreshHealth()
    }

    private func runAsAdmin(_ command: String, prompt: String, success: String) async {
        switch await AdminScript.run(command, prompt: prompt) {
        case .success:
            actionMessage = success
        case .cancelled:
            actionMessage = "Cancelled."
        case .failed(let reason):
            actionMessage = "That did not work: \(reason)"
        }
    }
}

extension SlowMomentLog {
    private static var fileURL: URL {
        URL.applicationSupportDirectory.appending(path: "MacDoctor/slow-moments.json")
    }

    static func load() -> SlowMomentLog {
        (try? JSONDecoder().decode(SlowMomentLog.self, from: Data(contentsOf: fileURL)))
            ?? SlowMomentLog()
    }

    func save() {
        try? FileManager.default.createDirectory(
            at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.fileURL, options: .atomic)
    }
}
