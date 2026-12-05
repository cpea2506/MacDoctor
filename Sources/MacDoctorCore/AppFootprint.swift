import Foundation

/// One file or folder that belongs to an app being uninstalled.
public struct FootprintItem: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let kind: String
    /// Whether the name carries the bundle identifier. A display name match can collide with
    /// another app, so the caller decides.
    public let isExact: Bool
    public var bytes: Int64

    public init(path: String, kind: String, isExact: Bool, bytes: Int64 = 0) {
        self.path = path
        self.kind = kind
        self.isExact = isExact
        self.bytes = bytes
    }
}

/// The files an app keeps outside its bundle, which an uninstall can offer to remove too.
public enum AppFootprint {
    /// The ~/Library places where an app keeps items named after its bundle identifier.
    private static let exactLocations: [(folder: String, suffix: String, kind: String)] = [
        ("Preferences", ".plist", "Settings"),
        ("Caches", "", "Cache"),
        ("Application Support", "", "Data"),
        ("Containers", "", "Container"),
        ("Application Scripts", "", "Scripts"),
        ("Saved Application State", ".savedState", "Saved state"),
        ("HTTPStorages", "", "Web storage"),
        ("HTTPStorages", ".binarycookies", "Web storage"),
        ("WebKit", "", "Web data"),
        ("Cookies", ".binarycookies", "Cookies"),
        ("Logs", "", "Logs"),
        ("LaunchAgents", ".plist", "Launch agent"),
    ]

    /// Folders where many apps use their display name instead of the identifier.
    private static let nameLocations: [(folder: String, kind: String)] = [
        ("Application Support", "Data"),
        ("Caches", "Cache"),
        ("Logs", "Logs"),
    ]

    /// Returns nothing for Apple's and unusual identifiers, because a wrong match deletes data.
    public static func find(
        bundleID: String, appName: String, home: String = NSHomeDirectory(),
        fileManager: FileManager = .default
    ) -> [FootprintItem] {
        guard StubBundle.isSafeBundleID(bundleID), !bundleID.hasPrefix("com.apple.") else {
            return []
        }

        let library = home + "/Library"
        var items: [FootprintItem] = []

        for location in exactLocations {
            let path = "\(library)/\(location.folder)/\(bundleID)\(location.suffix)"

            if fileManager.fileExists(atPath: path) {
                items.append(FootprintItem(path: path, kind: location.kind, isExact: true))
            }
        }

        items += prefixed(
            in: "\(library)/Preferences/ByHost", prefix: bundleID + ".", suffix: ".plist",
            kind: "Settings", fileManager: fileManager)
        items += prefixed(
            in: "\(library)/LaunchAgents", prefix: bundleID + ".", suffix: ".plist",
            kind: "Launch agent", fileManager: fileManager)

        if isUsableName(appName) {
            for location in nameLocations {
                let path = "\(library)/\(location.folder)/\(appName)"

                if fileManager.fileExists(atPath: path) {
                    items.append(FootprintItem(path: path, kind: location.kind, isExact: false))
                }
            }
        }

        // The same file can match twice, for example a launch agent named after the identifier.
        var seen: Set<String> = []

        return items.filter { seen.insert($0.path).inserted }
    }

    /// Matches names with extra text after the identifier, because per-machine settings and helper
    /// agents add their own.
    private static func prefixed(
        in folder: String, prefix: String, suffix: String, kind: String, fileManager: FileManager
    ) -> [FootprintItem] {
        let names = (try? fileManager.contentsOfDirectory(atPath: folder)) ?? []

        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(suffix) }.sorted()
            .map { FootprintItem(path: "\(folder)/\($0)", kind: kind, isExact: true) }
    }

    /// Rejects a name that could walk out of its folder or match a whole folder by accident.
    private static func isUsableName(_ name: String) -> Bool {
        name.count >= 3 && !name.contains("/") && !name.hasPrefix(".")
    }
}
