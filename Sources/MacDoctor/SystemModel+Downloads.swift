import AppKit
import MacDoctorCore

/// Old files in ~/Downloads, for you to review and move to the Trash.
extension SystemModel {
    func scanDownloads() async {
        isScanningDownloads = true
        defer { isScanningDownloads = false }

        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Downloads")
        let keys: [URLResourceKey] = [
            .contentModificationDateKey, .addedToDirectoryDateKey, .isHiddenKey,
        ]
        let urls =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []

        var items: [DownloadItem] = []
        for url in urls where !DownloadsAudit.isInProgress(url.lastPathComponent) {
            let values = try? url.resourceValues(forKeys: Set(keys))
            let modified = values?.contentModificationDate
            let added = values?.addedToDirectoryDate
            let opened =
                NSMetadataItem(url: url)?.value(forAttribute: kMDItemLastUsedDate as String)
                as? Date
            guard DownloadsAudit.isStale(dates: [opened, modified, added]),
                let touched = DownloadsAudit.referenceDate([opened, modified, added])
            else {
                continue
            }
            items.append(
                DownloadItem(
                    path: url.path, kind: DownloadsAudit.kind(forName: url.lastPathComponent),
                    bytes: await Self.size(of: url), lastTouched: touched, lastOpened: opened))
        }
        // macOS installers live in /Applications and are listed whatever their age.
        for url in DownloadsAudit.macOSInstallers(in: URL(fileURLWithPath: "/Applications")) {
            let modified =
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? Date()
            items.append(
                DownloadItem(
                    path: url.path, kind: .installers, bytes: await Self.size(of: url),
                    lastTouched: modified, lastOpened: nil))
        }
        downloads = items.sorted { $0.bytes > $1.bytes }
        downloadsScannedAt = Date()
    }

    /// Moves the chosen items to the Trash, which can be undone.
    func trashDownloads(_ ids: Set<DownloadItem.ID>) async {
        let chosen = downloads.filter { ids.contains($0.id) }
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
        downloadsMessage = error.map { wording.failure($0.localizedDescription) } ?? wording.done
        await scanDownloads()
    }
}
