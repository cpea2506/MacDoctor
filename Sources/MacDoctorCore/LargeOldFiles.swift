import Foundation

/// A big file nothing has touched for a long time.
public struct LargeFile: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    /// The size on disk, so a sparse or cloud-only file is not counted as space it does not use.
    public let bytes: Int64
    /// The newest of last opened, modified and added.
    public let lastTouched: Date

    public init(path: String, bytes: Int64, lastTouched: Date) {
        self.path = path
        self.bytes = bytes
        self.lastTouched = lastTouched
    }
}

/// The rules for listing large, old files found through Spotlight.
public enum LargeOldFiles {
    public static let minimumBytes: Int64 = 100 * 1_048_576
    public static let staleAfterDays = 365

    /// Folders whose contents are one thing to the user, so a file inside is never offered alone.
    private static let packageExtensions: Set<String> = [
        "app", "photoslibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle",
        "sparsebundle", "framework", "bundle", "xcarchive", "vmwarevm", "pvm", "logicx",
    ]

    /// Skips the places that have their own page or that the user did not create.
    public static func shouldSkip(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        let homeParts = URL(fileURLWithPath: home).pathComponents
        let parts = URL(fileURLWithPath: path).pathComponents

        guard parts.starts(with: homeParts), parts.count > homeParts.count else {
            return true
        }

        let inside = parts[homeParts.count...]

        if inside.first == "Library" || inside.first == "Downloads" {
            return true
        }

        return inside.dropLast().contains { component in
            component.hasPrefix(".") || component == "node_modules"
                || packageExtensions.contains((component as NSString).pathExtension.lowercased())
        }
    }

    public static func isOld(dates: [Date?], now: Date = Date()) -> Bool {
        DownloadsAudit.isStale(dates: dates, now: now, days: staleAfterDays)
    }
}
