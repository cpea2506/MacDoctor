import Foundation

/// The last check before anything goes to the Trash, whichever page asked.
/// It protects the places the system and the home folder are built on.
public enum DeletionGuard {
    /// Folders that are never removed as a whole, only what is inside them.
    private static let protectedFolders: Set<String> = [
        "/", "/System", "/usr", "/bin", "/sbin", "/etc", "/var", "/private", "/Library",
        "/Applications", "/Users", "/Volumes", "/dev", "/opt",
    ]

    /// Nothing under these is removed at all.
    private static let protectedTrees = ["/System/", "/usr/", "/bin/", "/sbin/", "/dev/"]

    private static let protectedHomeFolders = [
        "Library", "Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public",
    ]

    /// Returns the reason `path` must not be removed, or nil when it may be, so a caller can show
    /// it.
    public static func rejection(for path: String, home: String = NSHomeDirectory()) -> String? {
        guard !path.isEmpty, path.hasPrefix("/") else {
            return "The path is not absolute."
        }
        guard !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            return "The path contains control characters."
        }
        guard !path.split(separator: "/").contains("..") else {
            return "The path contains \"..\"."
        }

        // A path and its home folder can both be given through a symlink, so compare them in
        // both spellings.
        let homes = [standardized(home), URL(fileURLWithPath: home).resolvingSymlinksInPath().path]

        for candidate in [standardized(path), effectivePath(path)] {
            if homes.contains(where: { isProtected(candidate, home: $0) }) {
                return "\(candidate) is protected."
            }
        }

        return nil
    }

    /// Keeps the item itself as named, because moving a symlink to the Trash moves the link, not
    /// its target.
    public static func effectivePath(_ path: String) -> String {
        let url = URL(fileURLWithPath: path).standardized

        return url.deletingLastPathComponent().resolvingSymlinksInPath()
            .appendingPathComponent(url.lastPathComponent).path
    }

    private static func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path).standardized.path
    }

    private static func isProtected(_ path: String, home: String) -> Bool {
        if protectedFolders.contains(path) || path == home {
            return true
        }

        if protectedTrees.contains(where: { path.hasPrefix($0) }) {
            return true
        }

        return protectedHomeFolders.contains { path == home + "/" + $0 }
    }
}
