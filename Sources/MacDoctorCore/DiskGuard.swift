import Foundation

/// The rules for which Disk page items may go to the Trash. Top-level home and Library folders are
/// places, not clutter, so only what is inside them is offered.
public enum DiskGuard {
    /// Libraries that hold one person's whole collection, which only their own app should change.
    public static let libraryExtensions: Set<String> = [
        "photoslibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle",
    ]

    public static func canTrash(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        guard DeletionGuard.rejection(for: path, home: home) == nil else {
            return false
        }

        // Judge the real location, so a symlinked folder cannot lead out of the home folder.
        let parts = URL(fileURLWithPath: DeletionGuard.effectivePath(path)).pathComponents
        let homeParts = URL(fileURLWithPath: home).resolvingSymlinksInPath().pathComponents
        guard parts.count > homeParts.count + 1, parts.starts(with: homeParts) else {
            return false
        }

        // Dot-folders at the top of the home folder hold keys and tool settings.
        guard parts[homeParts.count...].first?.hasPrefix(".") != true,
            !parts.contains(where: {
                libraryExtensions.contains(($0 as NSString).pathExtension.lowercased())
            })
        else {
            return false
        }

        // ~/Library/<folder> holds every app's data, so its direct children stay too.
        let inside = parts[homeParts.count...]

        return !(inside.first == "Library" && inside.count < 3)
    }
}
