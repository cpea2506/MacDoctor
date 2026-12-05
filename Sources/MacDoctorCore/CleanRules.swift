import Foundation

/// What the Clean page may offer and how system-wide caches are deleted.
public enum CleanRules {
    /// macOS service caches that lack a "com.apple." name, such as iCloud, Maps, Wallet and Family
    /// Sharing. They are not an app's cache, so they are never offered.
    private static let macOSOwned: Set<String> = [
        "CloudKit", "GeoServices", "PassKit", "familycircled",
    ]

    /// Skips hidden, Apple and running apps' folders so only caches that are safe to delete are
    /// offered.
    public static func cacheFolders(
        in folder: URL, skipping: Set<String> = [], runningNames: Set<String> = [],
        fileManager: FileManager = .default
    ) -> [URL] {
        let children =
            (try? fileManager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []

        return children.filter { url in
            let name = url.lastPathComponent
            // A path can be spelled through a symlink (/var is /private/var), so compare both.
            let skipped =
                skipping.contains(url.path) || skipping.contains(url.resolvingSymlinksInPath().path)

            return !name.hasPrefix("com.apple.") && !macOSOwned.contains(name) && !skipped
                && !runningNames.contains {
                    name.caseInsensitiveCompare($0) == .orderedSame || name.hasPrefix($0 + ".")
                }
        }
    }

    private static let systemCaches = "/Library/Caches/"

    /// Allows only a direct child of /Library/Caches because nothing else is deleted as root.
    public static func isSystemCacheFolder(_ path: String) -> Bool {
        guard path.hasPrefix(systemCaches) else {
            return false
        }

        let name = path.dropFirst(systemCaches.count)

        return !name.isEmpty && !name.contains("/") && name != ".." && name != "."
            && !path.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    /// Returns nil unless every path is a direct child of /Library/Caches, because the command runs
    /// as root.
    public static func systemRemovalCommand(paths: [String]) -> String? {
        guard !paths.isEmpty, paths.allSatisfy(isSystemCacheFolder) else {
            return nil
        }

        return "/bin/rm -rf -- " + paths.map(AdminScript.quote).joined(separator: " ")
    }
}
