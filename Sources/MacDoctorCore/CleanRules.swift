import Foundation

/// What the Clean page may offer and how system-wide caches are deleted.
public enum CleanRules {
    /// Caches that macOS services keep under names without "com.apple.": iCloud, Maps, Wallet and
    /// Family Sharing. They are not an app's cache, so they are not offered.
    private static let macOSOwned: Set<String> = [
        "CloudKit", "GeoServices", "PassKit", "familycircled",
    ]

    /// App cache folders directly inside `folder` (a Caches folder) that are safe to offer: not
    /// hidden, not Apple's own (`com.apple.…` belongs to macOS services), not in `skipping`, and
    /// not owned by a running app, which may be using it right now. `runningNames` holds bundle
    /// identifiers and app names; a folder matches by name, or by identifier plus a suffix such as
    /// "com.example.App.ShipIt".
    public static func cacheFolders(
        in folder: URL,
        skipping: Set<String> = [],
        runningNames: Set<String> = [],
        fileManager: FileManager = .default
    ) -> [URL] {
        let children =
            (try? fileManager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
        return children.filter { url in
            let name = url.lastPathComponent
            // A path can be spelled through a symlink (/var is /private/var), so compare both.
            let skipped =
                skipping.contains(url.path)
                || skipping.contains(url.resolvingSymlinksInPath().path)
            return !name.hasPrefix("com.apple.") && !macOSOwned.contains(name) && !skipped
                && !runningNames.contains {
                    name.caseInsensitiveCompare($0) == .orderedSame
                        || name.hasPrefix($0 + ".")
                }
        }
    }

    private static let systemCaches = "/Library/Caches/"

    /// True for a folder directly inside /Library/Caches. Nothing else is deleted as root.
    public static func isSystemCacheFolder(_ path: String) -> Bool {
        guard path.hasPrefix(systemCaches) else {
            return false
        }
        let name = path.dropFirst(systemCaches.count)
        return !name.isEmpty && !name.contains("/") && name != ".." && name != "."
            && !path.unicodeScalars.contains {
                CharacterSet.controlCharacters.contains($0)
            }
    }

    /// One shell command that deletes the given system cache folders, or nil if any path is not
    /// a direct child of /Library/Caches. Run it behind the administrator prompt.
    public static func systemRemovalCommand(paths: [String]) -> String? {
        guard !paths.isEmpty, paths.allSatisfy(isSystemCacheFolder) else {
            return nil
        }
        return "/bin/rm -rf -- " + paths.map(AdminScript.quote).joined(separator: " ")
    }
}
