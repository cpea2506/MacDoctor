import AppKit
import MacDoctorCore

/// "Is this app still on this Mac?" asked two independent ways, LaunchServices first and Spotlight
/// for what it missed, because a wrong "not installed" is the dangerous answer. The lookups run
/// off the main thread.
enum InstalledApps {
    struct Lookup: Sendable {
        /// Where LaunchServices found each app, by bundle identifier.
        let paths: [String: String]
        /// The identifiers Spotlight found among those LaunchServices missed.
        let spotlight: Set<String>

        func isInstalled(_ id: String) -> Bool {
            paths[id] != nil || spotlight.contains(id)
        }
    }

    static func lookUp(_ ids: Set<String>) async -> Lookup {
        let paths =
            await Task.detached { () -> [String: String] in
                var found: [String: String] = [:]
                for id in ids {
                    if let url = NSWorkspace.shared.urlForApplication(
                        withBundleIdentifier: id
                    ) {
                        found[id] = url.path
                    }
                }
                return found
            }
            .value
        let missing = ids.filter { paths[$0] == nil }
        return Lookup(paths: paths, spotlight: await spotlight(missing))
    }

    /// The identifier of every app Spotlight knows.
    static func allBundleIDs() async -> Set<String> {
        let output = await CommandRunner.run(
            "/usr/bin/mdfind",
            ["kMDItemContentType == 'com.apple.application-bundle'"],
            timeout: 30
        )
        return await bundleIDs(listedIn: output)
    }

    private static func spotlight(_ ids: Set<String>) async -> Set<String> {
        guard !ids.isEmpty else {
            return []
        }
        let output = await CommandRunner.run(
            "/usr/bin/mdfind",
            [PermissionAudit.spotlightQuery(ids: Array(ids))],
            timeout: 30
        )
        return await bundleIDs(listedIn: output)
    }

    /// Reads each app path in `output` for its identifier, off the main thread.
    private static func bundleIDs(listedIn output: String) async -> Set<String> {
        await Task.detached { () -> Set<String> in
            var found: Set<String> = []
            for line in output.split(separator: "\n") {
                if let id = Bundle(path: String(line))?.bundleIdentifier {
                    found.insert(id)
                }
            }
            return found
        }
        .value
    }
}
