import AppKit
import MacDoctorCore

/// Kernel extensions in /Library/Extensions and privileged helpers in /Library/PrivilegedHelperTools
/// whose app is gone. They live in system folders, so removing them asks for the admin password.
extension SystemModel {
    func scanSystemLeftovers() async {
        isScanningSystemLeftovers = true
        defer { isScanningSystemLeftovers = false }

        let fileManager = FileManager.default
        let installed = await InstalledApps.allBundleIDs()
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        // A kernel extension that is loaded right now is in use, whatever its vendor.
        let loaded = await CommandRunner.run(
            "/usr/bin/kmutil", ["showloaded", "--list-only"], timeout: 30)

        var items: [SystemLeftover] = []

        let extensions =
            (try? fileManager.contentsOfDirectory(atPath: "/Library/Extensions")) ?? []
        for name in extensions where name.hasSuffix(".kext") {
            let path = "/Library/Extensions/\(name)"
            let plist =
                NSDictionary(contentsOfFile: path + "/Contents/Info.plist") as? [String: Any] ?? [:]
            guard let id = plist["CFBundleIdentifier"] as? String, !loaded.contains(id),
                !SystemLeftoverRules.isInUse(bundleID: id, installed: installed, running: running)
            else {
                continue
            }
            items.append(
                SystemLeftover(
                    path: path, kind: .kernelExtension, bundleID: id,
                    bytes: await FileSize.of(URL(fileURLWithPath: path)), launchDaemonPlist: nil))
        }

        let helpers =
            (try? fileManager.contentsOfDirectory(atPath: "/Library/PrivilegedHelperTools")) ?? []
        for name in helpers
        where !SystemLeftoverRules.isInUse(
            bundleID: name, installed: installed, running: running)
        {
            let path = "/Library/PrivilegedHelperTools/\(name)"
            let plist = "/Library/LaunchDaemons/\(name).plist"
            items.append(
                SystemLeftover(
                    path: path, kind: .privilegedHelper, bundleID: name,
                    bytes: await FileSize.of(URL(fileURLWithPath: path)),
                    launchDaemonPlist: fileManager.fileExists(atPath: plist) ? plist : nil))
        }

        systemLeftovers = items.sorted { $0.bytes > $1.bytes }
        systemLeftoversScannedAt = Date()
    }

    /// Stops the chosen helpers and moves everything to the Trash, behind one administrator prompt.
    func removeSystemLeftovers(_ ids: Set<SystemLeftover.ID>) async {
        let chosen = systemLeftovers.filter { ids.contains($0.id) }
        guard !chosen.isEmpty else {
            return
        }
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(count: chosen.count))
        let command = SystemLeftoverRules.removalCommand(
            items: chosen,
            trashFolder: (NSHomeDirectory() as NSString).appendingPathComponent(".Trash"),
            stamp: Int(Date().timeIntervalSince1970), owner: "\(getuid()):\(getgid())")
        let outcome = await AdminScript.run(
            command, prompt: "MacDoctor wants to remove \(chosen.count) system leftovers.")
        switch outcome {
        case .success:
            break
        case .cancelled:
            systemLeftoversMessage = "Cancelled."
            return
        case .failed(let reason):
            systemLeftoversMessage = wording.failure(reason)
            return
        }
        await scanSystemLeftovers()
        let remaining = chosen.filter { item in systemLeftovers.contains { $0.id == item.id } }
            .count
        systemLeftoversMessage =
            remaining == 0
            ? wording.done
            : "Moved \(chosen.count - remaining) of \(chosen.count). \(remaining) could not be moved."
    }
}
