import AppKit
import MacDoctorCore

/// Old Xcode and device data, for you to review. Device support and archives go to the Trash,
/// unavailable simulators are deleted through simctl, and iPhone backups are only listed.
extension SystemModel {
    func scanDeveloperData() async {
        isScanningDeveloper = true
        defer { isScanningDeveloper = false }

        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser
        var items: [DeveloperItem] = []

        let xcodeRoot = home.appendingPathComponent("Library/Developer/Xcode")
        for (url, kind) in DeveloperData.xcodeItems(xcodeRoot: xcodeRoot) {
            let modified =
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            items.append(
                DeveloperItem(
                    path: url.path, kind: kind, bytes: await Self.size(of: url),
                    modified: modified, detail: url.deletingLastPathComponent().lastPathComponent))
        }

        // Dependency and build folders of projects nobody has touched for 60 days.
        for name in ["Developer", "Projects", "Code", "dev", "src", "Sites"] {
            let root = home.appendingPathComponent(name)
            for folder in ProjectArtifacts.find(in: root) {
                items.append(
                    DeveloperItem(
                        path: folder.url.path, kind: .buildFolders,
                        bytes: await Self.size(of: folder.url), modified: folder.lastActivity,
                        detail: "\(folder.label) in \(folder.project.lastPathComponent)"))
            }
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
            items.append(
                DeveloperItem(
                    path: url.path, kind: .backups, bytes: await Self.size(of: url),
                    modified: detail.date, detail: detail.name))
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

        developerItems = items.sorted { $0.bytes > $1.bytes }
        developerScannedAt = Date()
    }

    /// Moves the chosen device support and archive folders to the Trash, which can be undone.
    func trashDeveloperItems(_ ids: Set<DeveloperItem.ID>) async {
        let chosen = developerItems.filter { ids.contains($0.id) && $0.movesToTrash }
        guard !chosen.isEmpty else {
            return
        }
        let error = await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle(chosen.map { URL(fileURLWithPath: $0.path) }) { _, error in
                continuation.resume(returning: error)
            }
        }
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count, size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })))
        developerMessage = error.map { wording.failure($0.localizedDescription) } ?? wording.done
        await scanDeveloperData()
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
        await scanDeveloperData()
        developerMessage =
            unavailableSimulators == 0
            ? wording.done : wording.failure("\(unavailableSimulators) are still listed.")
    }
}
