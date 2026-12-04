import AppKit
import MacDoctorCore

/// One-click fixes offered by the menu bar. The ones that need root go through the macOS password
/// prompt, which is also the confirmation, and a cancelled prompt changes nothing.
extension SystemModel {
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
        let reply = await CommandRunner.run(
            "/usr/bin/osascript", ["-e", AdminScript.shell(command, prompt: prompt)])
        if reply.contains("error") {
            actionMessage = reply.contains("-128") ? "Cancelled." : "That did not work."
        } else {
            actionMessage = success
        }
    }
}
