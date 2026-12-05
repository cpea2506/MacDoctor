import Foundation

public enum DownloadKind: String, CaseIterable, Sendable {
    case installers = "Installers"
    case archives = "Archives"
    case other = "Other"
}

/// A file or folder in ~/Downloads that has gone untouched for a long time.
public struct DownloadItem: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let kind: DownloadKind
    public let bytes: Int64
    /// The newest of: last opened, modified, added to Downloads.
    public let lastTouched: Date
    public let lastOpened: Date?

    public init(
        path: String,
        kind: DownloadKind,
        bytes: Int64,
        lastTouched: Date,
        lastOpened: Date?
    ) {
        self.path = path
        self.kind = kind
        self.bytes = bytes
        self.lastTouched = lastTouched
        self.lastOpened = lastOpened
    }
}

public enum DownloadsAudit {
    public static let staleAfterDays = 90

    public static func kind(forName name: String) -> DownloadKind {
        switch (name as NSString).pathExtension.lowercased() {
        case "dmg", "pkg", "mpkg":
            return .installers
        case "zip", "tar", "gz", "tgz", "7z", "rar", "xz", "bz2":
            return .archives
        default:
            return .other
        }
    }

    /// macOS installer apps in `applications`, such as "Install macOS Sequoia.app". They are about
    /// 12 GB each, and macOS downloads one again when it is needed, so a leftover is worth a look
    /// whatever its age. The folder is a parameter so tests can use a temporary one.
    public static func macOSInstallers(
        in applications: URL,
        fileManager: FileManager = .default
    )
        -> [URL]
    {
        let names =
            (try? fileManager.contentsOfDirectory(atPath: applications.path)) ?? []
        return
            names
            .filter {
                $0.hasSuffix(".app")
                    && ($0.hasPrefix("Install macOS") || $0.hasPrefix("Install OS X")
                        || $0.hasPrefix("Install Mac OS X"))
            }
            .sorted()
            .map { applications.appendingPathComponent($0) }
    }

    /// Browsers and the system write these while a download is still running.
    public static func isInProgress(_ name: String) -> Bool {
        ["download", "crdownload", "part", "partial", "opdownload"]
            .contains((name as NSString).pathExtension.lowercased())
    }

    /// The newest known date. A file downloaded last week but not opened for a year is not stale,
    /// and neither is one modified long ago but opened yesterday.
    public static func referenceDate(_ dates: [Date?]) -> Date? {
        dates.compactMap { $0 }.max()
    }

    public static func isStale(
        dates: [Date?],
        now: Date = Date(),
        days: Int = staleAfterDays
    ) -> Bool {
        guard let newest = referenceDate(dates) else {
            return false
        }
        return now.timeIntervalSince(newest) > Double(days) * 86_400
    }
}
