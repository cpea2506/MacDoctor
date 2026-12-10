import AppKit
import MacDoctorCore

/// Whether an app is still installed. A wrong "not installed" is the dangerous answer,
/// so two sources are asked.
enum InstalledApps {
    struct Lookup: Sendable {
        let paths: [String: String]
        let spotlight: Set<String>

        func isInstalled(_ id: String) -> Bool {
            paths[id] != nil || spotlight.contains(id)
        }
    }

    /// Returns nil when Spotlight could not answer, because an empty answer would read as "nothing
    /// is installed".
    static func lookUp(_ ids: Set<String>) async -> Lookup? {
        let paths = await Task.detached { () -> [String: String] in
            var found: [String: String] = [:]

            for id in ids {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                    found[id] = url.path
                }
            }

            return found
        }.value
        let missing = ids.filter { paths[$0] == nil }

        guard let spotlight = await spotlight(missing) else {
            return nil
        }

        return Lookup(paths: paths, spotlight: spotlight)
    }

    /// Returns nil when the search failed or found nothing, because a Mac always has apps.
    static func allBundleIDs() async -> Set<String>? {
        let result = await CommandRunner.runChecked(
            "/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"],
            timeout: 30)
        guard !result.timedOut, result.exitStatus == 0, !result.output.isEmpty else {
            return nil
        }

        return await bundleIDs(listedIn: result.output)
    }

    private static func spotlight(_ ids: Set<String>) async -> Set<String>? {
        guard !ids.isEmpty else {
            return []
        }

        let result = await CommandRunner.runChecked(
            "/usr/bin/mdfind", [PermissionAudit.spotlightQuery(ids: Array(ids))], timeout: 30)
        guard !result.timedOut, result.exitStatus == 0 else {
            return nil
        }

        return await bundleIDs(listedIn: result.output)
    }

    /// Keeps the blocking bundle reads off the main thread.
    private static func bundleIDs(listedIn output: String) async -> Set<String> {
        await Task.detached { () -> Set<String> in
            var found: Set<String> = []

            for line in output.split(separator: "\n") {
                if let id = Bundle(path: String(line))?.bundleIdentifier {
                    found.insert(id)
                }
            }

            return found
        }.value
    }
}
