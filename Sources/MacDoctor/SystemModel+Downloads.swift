import AppKit
import MacDoctorCore

/// Old files in ~/Downloads, for you to review and move to the Trash.
extension SystemModel {
    /// A stale download found on disk, before its size is measured.
    private struct StaleDownload: Sendable {
        let url: URL
        let kind: DownloadKind
        let touched: Date
        let opened: Date?
    }

    func scanDownloads() async {
        isScanningDownloads = true
        defer { isScanningDownloads = false }

        // Walking folders and asking Spotlight for dates is blocking work: keep it off the main thread.
        let found = await Task.detached { Self.findStaleDownloads() }.value
        var items: [DownloadItem] = []
        for download in found {
            items.append(
                DownloadItem(
                    path: download.url.path, kind: download.kind,
                    bytes: await FileSize.of(download.url), lastTouched: download.touched,
                    lastOpened: download.opened))
        }
        downloads = items.sorted { $0.bytes > $1.bytes }
        downloadsScannedAt = Date()
    }

    nonisolated private static func findStaleDownloads() -> [StaleDownload] {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Downloads")
        let keys: [URLResourceKey] = [
            .contentModificationDateKey, .addedToDirectoryDateKey, .isHiddenKey,
        ]
        let urls =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []

        var found: [StaleDownload] = []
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
            found.append(
                StaleDownload(
                    url: url, kind: DownloadsAudit.kind(forName: url.lastPathComponent),
                    touched: touched, opened: opened))
        }
        // macOS installers live in /Applications and are listed whatever their age.
        for url in DownloadsAudit.macOSInstallers(in: URL(fileURLWithPath: "/Applications")) {
            let modified =
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? Date()
            found.append(StaleDownload(url: url, kind: .installers, touched: modified, opened: nil))
        }
        return found
    }

    /// Moves the chosen items to the Trash, which can be undone.
    func trashDownloads(_ ids: Set<DownloadItem.ID>) async {
        let chosen = downloads.filter { ids.contains($0.id) }
        guard !chosen.isEmpty else {
            return
        }
        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count, size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })))
        downloadsMessage = error.map(wording.failure) ?? wording.done
        await scanDownloads()
    }
}
