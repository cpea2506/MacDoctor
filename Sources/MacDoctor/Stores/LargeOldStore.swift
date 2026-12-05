import AppKit
import MacDoctorCore
import Observation

/// Big files in the home folder that nothing has touched for a year, found through Spotlight so
/// no disk walk is needed, and moved to the Trash by choice.
@Observable
@MainActor
final class LargeOldStore {
    var rows: [LargeFile] = []
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    func scan() async {
        guard !isScanning else {
            return
        }

        isScanning = true
        defer { isScanning = false }

        let home = NSHomeDirectory()
        let output = await CommandRunner.run(
            "/usr/bin/mdfind",
            ["-onlyin", home, "kMDItemFSSize > \(LargeOldFiles.minimumBytes)"])
        let paths = output.split(separator: "\n").map(String.init)
        let found = await Task.detached { Self.filter(paths, home: home) }.value
        rows = Array(found.sorted { $0.bytes > $1.bytes }.prefix(500))
        hideIgnored()
        scannedAt = Date()
    }

    func hideIgnored() {
        rows.removeAll { IgnoreStore.shared.contains($0.path) }
    }

    nonisolated private static func filter(_ paths: [String], home: String) -> [LargeFile] {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .totalFileAllocatedSizeKey, .contentModificationDateKey,
            .addedToDirectoryDateKey,
        ]

        return paths.compactMap { path in
            guard !LargeOldFiles.shouldSkip(path, home: home), DiskGuard.canTrash(path, home: home)
            else {
                return nil
            }

            let url = URL(fileURLWithPath: path)
            let values = try? url.resourceValues(forKeys: keys)
            let allocated = Int64(values?.totalFileAllocatedSize ?? 0)
            let opened =
                NSMetadataItem(url: url)?.value(forAttribute: kMDItemLastUsedDate as String)
                as? Date
            let dates = [opened, values?.contentModificationDate, values?.addedToDirectoryDate]

            guard values?.isRegularFile == true, allocated >= LargeOldFiles.minimumBytes,
                LargeOldFiles.isOld(dates: dates),
                let touched = DownloadsAudit.referenceDate(dates)
            else {
                return nil
            }

            return LargeFile(path: path, bytes: allocated, lastTouched: touched)
        }
    }

    func trash(_ ids: Set<LargeFile.ID>) async {
        let chosen = rows.filter { ids.contains($0.id) }
        guard !chosen.isEmpty else {
            return
        }

        let error = await Trash.recycle(
            chosen.map(\.path), page: "Large & Old", bytes: chosen.reduce(0) { $0 + $1.bytes })
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count, size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })))
        message = error.map(wording.failure) ?? wording.done
        await scan()
    }
}
