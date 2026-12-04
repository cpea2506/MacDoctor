import Foundation

/// Decides which items on the Disk page may be moved to the Trash. The scan also lists the
/// top-level home folders and whole Library folders; those are places, not clutter, so only what
/// sits inside them is offered.
public enum DiskGuard {
    public static func canTrash(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        let parts = URL(fileURLWithPath: path).standardized.pathComponents
        let homeParts = URL(fileURLWithPath: home).standardized.pathComponents
        guard parts.count > homeParts.count + 1, parts.starts(with: homeParts) else {
            return false
        }
        // ~/Library/<folder> holds every app's data, so its direct children stay too.
        let inside = parts[homeParts.count...]
        return !(inside.first == "Library" && inside.count < 3)
    }
}
