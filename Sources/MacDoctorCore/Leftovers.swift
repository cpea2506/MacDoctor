import Foundation

/// A settings, cache or data item left in ~/Library by an app that can no longer be found.
public struct LeftoverItem: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let bundleID: String
    public let kind: String
    public let bytes: Int64

    public init(path: String, bundleID: String, kind: String, bytes: Int64) {
        self.path = path
        self.bundleID = bundleID
        self.kind = kind
        self.bytes = bytes
    }
}

public enum LeftoverScanner {
    /// Places inside ~/Library where an app keeps files named after its bundle identifier.
    public static let locations: [(folder: String, kind: String, suffix: String)] = [
        ("Preferences", "Settings", ".plist"),
        ("Caches", "Cache", ""),
        ("Application Support", "Data", ""),
        ("Containers", "Container", ""),
        ("Saved Application State", "Saved state", ".savedState"),
        ("HTTPStorages", "Web storage", ""),
        ("WebKit", "Web data", ""),
        ("Cookies", "Cookies", ".binarycookies"),
    ]

    /// Names that are not an app's own, such as shared group containers, Apple and command-line
    /// tools that keep files here without being an app.
    private static let ignoredPrefixes = ["com.apple.", "group.", "org.swift.", "sh.brew."]

    /// Matches helpers and extensions too, whose identifiers start with the app's own
    /// ("org.example.Notes.Helper" for "org.example.Notes").
    public static func belongsToInstalled(_ id: String, installed: Set<String>) -> Bool {
        installed.contains { id == $0 || id.hasPrefix($0 + ".") }
    }

    /// Requires reverse-DNS names with at least three parts, so folders such as "Code Cache" never
    /// match.
    public static func bundleID(fromItemName name: String, stripping suffix: String) -> String? {
        var id = name

        if !suffix.isEmpty {
            guard id.hasSuffix(suffix) else {
                return nil
            }

            id = String(id.dropLast(suffix.count))
        }

        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, !ignoredPrefixes.contains(where: id.hasPrefix),
            StubBundle.isSafeBundleID(id),
            let top = parts.first, (2...6).contains(top.count),
            top.allSatisfy({ $0.isLowercase && $0.isASCII })
        else {
            return nil
        }

        return parts.allSatisfy({ !$0.isEmpty }) ? id : nil
    }
}
