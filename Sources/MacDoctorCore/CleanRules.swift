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

    /// Folders whose files an app opens or downloads again, so deleting them only costs a wait.
    private static let refetched: [(folder: String, kind: String, owner: String?)] = [
        (
            "Library/Containers/com.apple.mail/Data/Library/Mail Downloads", "Mail attachments",
            "com.apple.mail"
        ),
        ("Library/iTunes/iPhone Software Updates", "Device updates", nil),
    ]

    /// Lists what is inside each of those folders, one entry per item so the user picks what goes,
    /// and leaves out a folder whose app is running because it may hold files open.
    public static func refetchedFiles(
        home: URL, runningNames: Set<String> = [], fileManager: FileManager = .default
    ) -> [(url: URL, kind: String)] {
        refetched.flatMap { entry -> [(url: URL, kind: String)] in
            if let owner = entry.owner, runningNames.contains(owner) {
                return []
            }

            let folder = home.appendingPathComponent(entry.folder)
            let items =
                (try? fileManager.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]))
                ?? []

            return items.map { ($0, entry.kind) }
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
