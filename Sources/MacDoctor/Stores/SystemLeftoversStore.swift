import AppKit
import MacDoctorCore
import Observation

/// The kernel extensions and privileged helpers whose app is gone. They live in system folders, so
/// removing them needs the administrator password.
@Observable
@MainActor
final class SystemLeftoversStore {
    var rows: [SystemLeftover] = []
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    /// A kernel extension or helper found on disk, before it is judged.
    private struct SystemCandidate: Sendable {
        let path: String
        let kind: SystemLeftoverKind
        let bundleID: String
        let launchDaemonPlist: String?
    }

    func scan() async {
        guard !isScanning else {
            return
        }

        isScanning = true
        message = nil
        defer { isScanning = false }

        let candidates = await Task.detached { Self.systemCandidates() }.value
        guard let installed = await InstalledApps.allBundleIDs() else {
            rows = []
            message = "Spotlight could not list the installed apps, so nothing was scanned."
            scannedAt = Date()

            return
        }

        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        // A kernel extension that is loaded right now is in use, whatever its vendor.
        let loaded = await CommandRunner.run(
            "/usr/bin/kmutil", ["showloaded", "--list-only"], timeout: 30)

        let stale = candidates.filter { candidate in
            !SystemLeftoverRules.isInUse(
                bundleID: candidate.bundleID, installed: installed, running: running)
                && !(candidate.kind == .kernelExtension && loaded.contains(candidate.bundleID))
        }
        let sizes = await FileSize.sizes(of: stale.map { URL(fileURLWithPath: $0.path) })
        let items = zip(stale, sizes).map { candidate, bytes in
            SystemLeftover(
                path: candidate.path, kind: candidate.kind, bundleID: candidate.bundleID,
                bytes: bytes ?? 0, launchDaemonPlist: candidate.launchDaemonPlist)
        }

        rows = items.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    /// Lists the system folders off the main thread because the walk blocks.
    nonisolated private static func systemCandidates() -> [SystemCandidate] {
        let fileManager = FileManager.default
        var candidates: [SystemCandidate] = []

        let extensions = (try? fileManager.contentsOfDirectory(atPath: "/Library/Extensions")) ?? []

        for name in extensions where name.hasSuffix(".kext") {
            let path = "/Library/Extensions/\(name)"
            let plist =
                NSDictionary(contentsOfFile: path + "/Contents/Info.plist") as? [String: Any] ?? [:]

            if let id = plist["CFBundleIdentifier"] as? String {
                candidates.append(
                    SystemCandidate(
                        path: path, kind: .kernelExtension, bundleID: id, launchDaemonPlist: nil))
            }
        }

        let helpers =
            (try? fileManager.contentsOfDirectory(atPath: "/Library/PrivilegedHelperTools")) ?? []

        for name in helpers {
            let plist = "/Library/LaunchDaemons/\(name).plist"
            candidates.append(
                SystemCandidate(
                    path: "/Library/PrivilegedHelperTools/\(name)", kind: .privilegedHelper,
                    bundleID: name,
                    launchDaemonPlist: fileManager.fileExists(atPath: plist) ? plist : nil))
        }

        return candidates
    }

    /// Stops helpers before their files move so nothing restarts them mid-move.
    func remove(_ ids: Set<SystemLeftover.ID>) async {
        let chosen = rows.filter { ids.contains($0.id) }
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
            message = "Cancelled."

            return
        case .failed(let reason):
            message = wording.failure(reason)

            return
        }

        await scan()
        let remaining = chosen.filter { item in rows.contains { $0.id == item.id } }
            .count
        message =
            remaining == 0
            ? wording.done
            : "Moved \(chosen.count - remaining) of \(chosen.count). \(remaining) could not be moved."
    }
}
