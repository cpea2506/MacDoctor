import Foundation

public enum DeveloperDataKind: String, CaseIterable, Sendable {
    case deviceSupport = "Device support"
    case archives = "Archives"
    case buildFolders = "Build folders"
    case packageCaches = "Package cache"
    case simulators = "Simulators"
    case backups = "iPhone backups"
}

/// Old Xcode and device data that nothing cleans up automatically.
public struct DeveloperItem: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let kind: DeveloperDataKind
    public let bytes: Int64
    public let modified: Date?
    /// A line of context, such as a device name or a simulator count.
    public let detail: String?

    public init(
        path: String,
        kind: DeveloperDataKind,
        bytes: Int64,
        modified: Date?,
        detail: String?
    ) {
        self.path = path
        self.kind = kind
        self.bytes = bytes
        self.modified = modified
        self.detail = detail
    }

    /// Build folders are dependencies and build output of projects untouched for 60 days.
    /// Backups are never offered for removal here: one may be the only copy of a device. Simulators
    /// are removed through simctl, not the Trash, so they have their own button.
    public var movesToTrash: Bool {
        kind == .deviceSupport || kind == .archives || kind == .buildFolders
            || kind == .packageCaches
    }
}

public enum DeveloperData {
    /// Downloads kept by package managers, relative to the home folder. Each tool fetches what it
    /// needs again, so these only cost disk space. Folders that hold installed packages or
    /// settings are not listed.
    private static let packageCaches: [(path: String, tool: String)] = [
        (".npm/_cacache", "npm"),
        ("Library/Caches/Homebrew", "Homebrew downloads"),
        ("Library/Caches/pip", "pip"),
        ("Library/Caches/CocoaPods", "CocoaPods"),
        ("Library/Caches/org.swift.swiftpm", "SwiftPM"),
        ("Library/Caches/go-build", "Go build"),
        (".cargo/registry/cache", "Cargo"),
        (".gradle/caches", "Gradle"),
        (".cache/uv", "uv"),
    ]

    /// The package manager caches that exist under `home`. The root is a parameter so tests can
    /// use a temporary folder.
    public static func packageCacheFolders(
        home: URL,
        fileManager: FileManager = .default
    )
        -> [(url: URL, tool: String)]
    {
        packageCaches.compactMap { entry in
            let url = home.appendingPathComponent(entry.path)
            return fileManager.fileExists(atPath: url.path) ? (url, entry.tool) : nil
        }
    }

    /// Folders inside ~/Library/Developer/Xcode whose children are one item each.
    public static let xcodeFolders: [(folder: String, kind: DeveloperDataKind)] = [
        ("iOS DeviceSupport", .deviceSupport),
        ("watchOS DeviceSupport", .deviceSupport),
        ("tvOS DeviceSupport", .deviceSupport),
        ("Archives", .archives),
    ]

    /// Every child of the known folders under `xcodeRoot`. Hidden files are skipped. The root is a
    /// parameter so tests can use a temporary folder.
    public static func xcodeItems(
        xcodeRoot: URL,
        fileManager: FileManager = .default
    )
        -> [(url: URL, kind: DeveloperDataKind)]
    {
        var result: [(URL, DeveloperDataKind)] = []
        for (folder, kind) in xcodeFolders {
            let url = xcodeRoot.appendingPathComponent(folder)
            let children =
                (try? fileManager.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )) ?? []
            result += children.map { ($0, kind) }
        }
        return result
    }

    /// How many unavailable simulators `xcrun simctl list devices unavailable` reports. Each is an
    /// indented line saying "(unavailable, …)".
    public static func unavailableSimulatorCount(fromSimctl text: String) -> Int {
        text.split(separator: "\n")
            .filter { $0.hasPrefix(" ") && $0.contains("(unavailable") }
            .count
    }

    /// The device name and date inside an iPhone backup's Info.plist.
    public static func backupDetail(
        infoPlist: [String: Any]
    ) -> (name: String, date: Date?) {
        (
            infoPlist["Device Name"] as? String ?? "Unknown device",
            infoPlist["Last Backup Date"] as? Date
        )
    }
}
