import AppKit
import MacDoctorCore
import Observation

/// Old Xcode and device data, for you to review. Device support and archives go to the Trash,
/// unavailable simulators are deleted through simctl, and iPhone backups are only listed.
@Observable
@MainActor
final class DeveloperStore {
    /// Old Xcode and device data, and how many simulators are unavailable.
    var rows: [DeveloperItem] = []
    var unavailableSimulators = 0
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    /// What a walk of the developer folders found, before any size is measured.
    private struct DeveloperGather: Sendable {
        var xcode: [(url: URL, kind: DeveloperDataKind, modified: Date?)] = []
        var builds: [BuildFolder] = []
        var backups: [(url: URL, name: String, date: Date?)] = []
    }

    func scan() async {
        isScanning = true
        defer { isScanning = false }

        // The folder walk is blocking, and ~/Developer can be large: keep it off the main thread.
        let gathered = await Task.detached { Self.gatherDeveloperData() }.value
        var items: [DeveloperItem] = []
        for entry in gathered.xcode {
            items.append(
                DeveloperItem(
                    path: entry.url.path, kind: entry.kind, bytes: await FileSize.of(entry.url),
                    modified: entry.modified,
                    detail: entry.url.deletingLastPathComponent().lastPathComponent))
        }
        for folder in gathered.builds {
            items.append(
                DeveloperItem(
                    path: folder.url.path, kind: .buildFolders,
                    bytes: await FileSize.of(folder.url), modified: folder.lastActivity,
                    detail: "\(folder.label) in \(folder.project.lastPathComponent)"))
        }
        for backup in gathered.backups {
            items.append(
                DeveloperItem(
                    path: backup.url.path, kind: .backups, bytes: await FileSize.of(backup.url),
                    modified: backup.date, detail: backup.name))
        }

        // xcrun without developer tools would pop up an install dialog, so ask xcode-select first.
        let selected = await CommandRunner.run("/usr/bin/xcode-select", ["-p"], timeout: 10)
        if selected.hasPrefix("/") {
            let output = await CommandRunner.run(
                "/usr/bin/xcrun", ["simctl", "list", "devices", "unavailable"], timeout: 30)
            unavailableSimulators = DeveloperData.unavailableSimulatorCount(fromSimctl: output)
        } else {
            unavailableSimulators = 0
        }

        rows = items.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    nonisolated private static func gatherDeveloperData() -> DeveloperGather {
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser
        var gathered = DeveloperGather()

        let xcodeRoot = home.appendingPathComponent("Library/Developer/Xcode")
        for (url, kind) in DeveloperData.xcodeItems(xcodeRoot: xcodeRoot) {
            let modified =
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            gathered.xcode.append((url, kind, modified))
        }

        // Dependency and build folders of projects nobody has touched for 60 days.
        for name in ["Developer", "Projects", "Code", "dev", "src", "Sites"] {
            gathered.builds += ProjectArtifacts.find(in: home.appendingPathComponent(name))
        }

        let backups = home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
        let backupFolders =
            (try? fileManager.contentsOfDirectory(
                at: backups, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        for url in backupFolders {
            let plist =
                NSDictionary(contentsOf: url.appendingPathComponent("Info.plist"))
                as? [String: Any] ?? [:]
            let detail = DeveloperData.backupDetail(infoPlist: plist)
            gathered.backups.append((url, detail.name, detail.date))
        }
        return gathered
    }

    /// Moves the chosen device support and archive folders to the Trash, which can be undone.
    func trash(_ ids: Set<DeveloperItem.ID>) async {
        let chosen = rows.filter { ids.contains($0.id) && $0.movesToTrash }
        guard !chosen.isEmpty else {
            return
        }
        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count, size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })))
        message = error.map(wording.failure) ?? wording.done
        await scan()
    }

    func deleteUnavailableSimulators() async {
        let count = unavailableSimulators
        guard count > 0 else {
            return
        }
        let wording = RemovalWording(
            .delete,
            subject: RemovalWording.subject(
                count: count, singular: "simulator", plural: "simulators"))
        _ = await CommandRunner.run(
            "/usr/bin/xcrun", ["simctl", "delete", "unavailable"], timeout: 120)
        await scan()
        message =
            unavailableSimulators == 0
            ? wording.done : wording.failure("\(unavailableSimulators) are still listed.")
    }
}
