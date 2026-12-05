import AppKit
import MacDoctorCore
import Observation

/// Launch agents, daemons and login items, and removing them.
@Observable
@MainActor
final class StartupStore {
    var items: [StartupItem] = []
    var scannedAt: Date?
    var message: String?

    func scan() async {
        let agents = await Task.detached { StartupItem.scan() }.value
        // Login items live in System Settings; System Events is the only simple way to list them.
        let reply = await CommandRunner.runChecked(
            "/usr/bin/osascript",
            [
                "-e",
                "tell application \"System Events\" to get the name of every login item",
            ]
        )
        // A failed call (no permission yet) lists nothing, decided by the exit status.
        let loginItems =
            reply.exitStatus == 0
            ? StartupItem.loginItems(fromOsascript: reply.output) : []
        items = loginItems + agents
        scannedAt = Date()
    }

    /// Removes a startup item. Plists are unloaded and moved to the Trash, so it is undoable.
    /// System-wide items trigger the macOS administrator password prompt.
    func remove(_ item: StartupItem) async {
        if item.scope == "Login Item" {
            _ = await CommandRunner.run(
                "/usr/bin/osascript",
                ["-e", StartupItem.removeLoginItemScript(name: item.label)]
            )
        }
        else if item.needsAdmin {
            guard
                item.path.hasPrefix("/Library/LaunchAgents/")
                    || item.path.hasPrefix("/Library/LaunchDaemons/")
            else {
                return
            }
            let name = (item.path as NSString).lastPathComponent
            let trash = (NSHomeDirectory() as NSString)
                .appendingPathComponent(
                    ".Trash/\(Int(Date().timeIntervalSince1970))-\(name)"
                )
            let command = StartupItem.adminRemovalCommand(
                path: item.path,
                trashPath: trash,
                domain: item.scope == "Daemon" ? "system" : "gui/\(getuid())",
                owner: "\(getuid()):\(getgid())"
            )
            switch await AdminScript.run(
                command,
                prompt: "MacDoctor wants to remove \(item.label)."
            )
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
        }
        else {
            // Never touch anything outside the user's own LaunchAgents folder.
            let folder = (NSHomeDirectory() as NSString)
                .appendingPathComponent(
                    "Library/LaunchAgents/"
                )
            guard item.path.hasPrefix(folder) else {
                return
            }
            _ = await CommandRunner.run(
                "/bin/launchctl",
                ["bootout", "gui/\(getuid())", item.path]
            )
            do {
                try FileManager.default.trashItem(
                    at: URL(fileURLWithPath: item.path),
                    resultingItemURL: nil
                )
            }
            catch {
                message = item.removalWording.failure(error.localizedDescription)
                return
            }
        }
        message = item.removalWording.done
        await scan()
    }
}
