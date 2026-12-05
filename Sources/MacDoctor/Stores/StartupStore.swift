import AppKit
import MacDoctorCore
import Observation

/// Launch agents, daemons and login items, and removing them.
@Observable
@MainActor
final class StartupStore {
    var items: [StartupItem] = []
    var scannedAt: Date?
    /// The memory and CPU of each running item, so heavy ones stand out.
    var usage: [StartupItem.ID: ProcessSample] = [:]
    var message: String?
    /// Items macOS lists for apps and helpers, read on request because it needs the password.
    private var backgroundItems: [StartupItem] = []

    func scan() async {
        let agents = await Task.detached { StartupItem.scan() }.value
        // Login items live in System Settings and only System Events can list them simply.
        let reply = await CommandRunner.runChecked(
            "/usr/bin/osascript",
            ["-e", "tell application \"System Events\" to get the name of every login item"])
        // A failed call (no permission yet) lists nothing, decided by the exit status.
        let loginItems =
            reply.exitStatus == 0 ? StartupItem.loginItems(fromOsascript: reply.output) : []
        let known = Set(agents.map(\.program))
        items = loginItems + agents + backgroundItems.filter { !known.contains($0.program) }

        let ps = await CommandRunner.run("/bin/ps", ["-Ao", "pid,uid,%cpu,rss,comm"])
        usage = StartupItem.usage(of: items, in: SystemParsers.processes(from: ps))
        scannedAt = Date()
    }

    /// Reads the background items macOS keeps, which only root can list, through one password
    /// prompt. The list is read-only because System Settings owns these switches.
    func readBackgroundItems() async {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("macdoctor-btm-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: file) }

        let path = AdminScript.quote(file.path)
        let outcome = await AdminScript.run(
            "/usr/bin/sfltool dumpbtm > \(path) && /bin/chmod 644 \(path)",
            prompt: "MacDoctor wants to read the background items macOS keeps.")

        switch outcome {
        case .success:
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            backgroundItems = StartupItem.backgroundItems(fromDumpBTM: text)
            message =
                backgroundItems.isEmpty
                ? "macOS listed no background items from other developers."
                : "Added \(counted(backgroundItems.count, "background item"))."
            await scan()
        case .cancelled:
            message = "Cancelled."
        case .failed(let reason):
            message = "Could not read background items: \(reason)"
        }
    }

    /// Moves plists to the Trash after unloading them so removal is undoable.
    func remove(_ item: StartupItem) async {
        guard item.isRemovable else {
            return
        }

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
                message = "Cancelled."

                return
            case .failed(let reason):
                message = item.removalWording.failure(reason)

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
                message = item.removalWording.failure(error.localizedDescription)

                return
            }
        }

        message = item.removalWording.done
        await scan()
    }
}
