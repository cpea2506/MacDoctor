import AppKit
import MacDoctorCore

/// Settings, caches and data left behind by apps that were removed.
extension SystemModel {
    func scanLeftovers() async {
        isScanningLeftovers = true
        leftoversMessage = nil
        defer { isScanningLeftovers = false }

        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library")
        var candidates: [(path: String, id: String, kind: String)] = []
        for location in LeftoverScanner.locations {
            let folder = library.appendingPathComponent(location.folder)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in names {
                if let id = LeftoverScanner.bundleID(fromItemName: name, stripping: location.suffix)
                {
                    candidates.append((folder.appendingPathComponent(name).path, id, location.kind))
                }
            }
        }

        // An app that is running is plainly still here, whatever the lookups say.
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let found = await lookUpInstalled(Set(candidates.map(\.id)).subtracting(running))
        let installed = await installedBundleIDs()
        let stale = candidates.filter {
            !running.contains($0.id) && found.paths[$0.id] == nil
                && !found.spotlight.contains($0.id)
                && !LeftoverScanner.belongsToInstalled($0.id, installed: installed)
        }

        var items: [LeftoverItem] = []
        for candidate in stale {
            let bytes = await Self.size(of: URL(fileURLWithPath: candidate.path))
            items.append(
                LeftoverItem(
                    path: candidate.path, bundleID: candidate.id, kind: candidate.kind, bytes: bytes
                ))
        }
        leftovers = items.sorted { $0.bytes > $1.bytes }
        leftoversScannedAt = Date()
    }

    /// The identifiers of every app Spotlight knows, so helpers and extensions of an installed app
    /// (whose identifiers start with the app's own) are never offered as leftovers.
    private func installedBundleIDs() async -> Set<String> {
        let output = await CommandRunner.run(
            "/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"], timeout: 30
        )
        var ids: Set<String> = []
        for line in output.split(separator: "\n") {
            if let id = Bundle(path: String(line))?.bundleIdentifier {
                ids.insert(id)
            }
        }
        return ids
    }

    /// Moves the chosen leftovers to the Trash, which can be undone.
    func trashLeftovers(_ ids: Set<LeftoverItem.ID>) async {
        let chosen = leftovers.filter { ids.contains($0.id) }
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
        leftoversMessage = error.map { wording.failure($0.localizedDescription) } ?? wording.done
        await scanLeftovers()
    }
}
