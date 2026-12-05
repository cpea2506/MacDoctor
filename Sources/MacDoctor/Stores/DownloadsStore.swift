import AppKit
import MacDoctorCore
import Observation

/// Old files in ~/Downloads, for review, to move to the Trash.
@Observable
@MainActor
final class DownloadsStore {
    /// Files in ~/Downloads that nothing has touched for 90 days.
    var rows: [DownloadItem] = []
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    /// A stale download found on disk, before its size is measured.
    private struct StaleDownload: Sendable {
        let url: URL
        let kind: DownloadKind
        let touched: Date
        let opened: Date?
    }

    func scan() async {
        guard !isScanning else {
            return
        }
        isScanning = true
        defer { isScanning = false }

        // Walking folders and asking Spotlight for dates is blocking work: keep it off the main thread.
        let found = await Task.detached { Self.findStaleDownloads() }.value
        var items: [DownloadItem] = []
        for download in found {
            items.append(
                DownloadItem(
                    path: download.url.path,
                    kind: download.kind,
                    bytes: await FileSize.of(download.url),
                    lastTouched: download.touched,
                    lastOpened: download.opened
                )
            )
        }
        rows = items.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    nonisolated private static func findStaleDownloads() -> [StaleDownload] {
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Downloads"
            )
        let keys: [URLResourceKey] = [
            .contentModificationDateKey, .addedToDirectoryDateKey, .isHiddenKey,
        ]
        let urls =
            (try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            )) ?? []

        var found: [StaleDownload] = []
        for url in urls where !DownloadsAudit.isInProgress(url.lastPathComponent) {
            let values = try? url.resourceValues(forKeys: Set(keys))
            let modified = values?.contentModificationDate
            let added = values?.addedToDirectoryDate
            let opened =
                NSMetadataItem(url: url)?
                .value(forAttribute: kMDItemLastUsedDate as String)
                as? Date
            guard DownloadsAudit.isStale(dates: [opened, modified, added]),
                let touched = DownloadsAudit.referenceDate([opened, modified, added])
            else {
                continue
            }
            found.append(
                StaleDownload(
                    url: url,
                    kind: DownloadsAudit.kind(forName: url.lastPathComponent),
                    touched: touched,
                    opened: opened
                )
            )
        }
        // macOS installers live in /Applications and are listed whatever their age.
        for url in DownloadsAudit.macOSInstallers(
            in: URL(fileURLWithPath: "/Applications")
        ) {
            let modified =
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? Date()
            found.append(
                StaleDownload(url: url, kind: .installers, touched: modified, opened: nil)
            )
        }
        return found
    }

    func trash(_ ids: Set<DownloadItem.ID>) async {
        let chosen = rows.filter { ids.contains($0.id) }
        guard !chosen.isEmpty else {
            return
        }
        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count,
                size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })
            )
        )
        message = error.map(wording.failure) ?? wording.done
        await scan()
    }
}
