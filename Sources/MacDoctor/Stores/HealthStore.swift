import AppKit
import Foundation
import MacDoctorCore
import Observation

/// Live health of the Mac: sampled in the background for the menu bar and the Health page, plus
/// the one-click fixes the menu bar offers.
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

    private var monitoringTask: Task<Void, Never>?
    private var nudgeTracker = NudgeTracker()

    private var lastPageSample: (pages: Int, at: Date)?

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

        self.snapshot = snapshot
        lastUpdated = now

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
    func canQuit(_ sample: ProcessSample) -> Bool {
        ProcessGuard.canQuit(
            sample, currentUID: getuid(), ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    /// Asks politely first, as Apple advises. Force Quit is offered only after this.
    func quit(_ sample: ProcessSample) {
        guard canQuit(sample) else {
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
        guard canQuit(sample) else {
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

    /// Finder and Dock start themselves again, so this is the low-risk fix for a laggy desktop.
    func relaunch(_ appName: String) async {
        _ = await CommandRunner.run("/usr/bin/killall", [appName])
        actionMessage = "\(appName) relaunched."
    }

    func flushDNS() async {
        await runAsAdmin(
            "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder",
            prompt: "MacDoctor wants to flush the DNS cache.", success: "DNS cache flushed.")
    }

    /// Empties the file cache. Honest caveat: it often helps only briefly.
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
