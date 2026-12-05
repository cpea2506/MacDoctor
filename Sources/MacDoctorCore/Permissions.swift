import Foundation

/// One app (or tool) that holds, or was refused, a privacy permission in the TCC database.
public struct PermissionEntry: Identifiable, Sendable, Equatable {
    public var id: String { "\(service)|\(client)" }
    public let service: String
    public let client: String
    /// 0 is a bundle identifier, 1 is an absolute path.
    public let clientType: Int
    public let authValue: Int
    public let lastModified: Date
    /// True when the entry is in the system-wide database, which only root can change. Services
    /// such as Accessibility, Screen Recording and Full Disk Access live there.
    public var isSystemWide = false

    public init(
        service: String,
        client: String,
        clientType: Int,
        authValue: Int,
        lastModified: Date
    ) {
        self.service = service
        self.client = client
        self.clientType = clientType
        self.authValue = authValue
        self.lastModified = lastModified
    }

    /// A readable name for an entry that has no app to ask: the last part of its identifier,
    /// skipping a trailing hash ("Helper.4DB4563826BAD0EB2F6…" shows as "Helper").
    public var displayName: String {
        if clientType != 0 {
            return (client as NSString).lastPathComponent
        }
        let labels = client.split(separator: ".").map(String.init)
        if labels.count > 1, let last = labels.last, last.count >= 16,
            last.allSatisfy(\.isHexDigit)
        {
            return labels[labels.count - 2]
        }
        return labels.last ?? client
    }

    public var accessLabel: String {
        switch authValue {
        case 2:
            return "Allowed"
        case 0:
            return "Denied"
        case 3:
            return "Limited"
        default:
            return "Ask"
        }
    }
}

/// What MacDoctor concluded about an entry's app.
public enum PermissionStatus: Sendable {
    case installed
    /// Neither LaunchServices nor Spotlight knows the app. The only status that may be removed.
    case notFound
    /// Never offered for removal: Apple's own clients and path-type clients.
    case kept

    public var label: String {
        switch self {
        case .installed:
            return "Installed"
        case .notFound:
            return "Not found"
        case .kept:
            return "Kept"
        }
    }
}

public struct PermissionRow: Identifiable, Sendable {
    public var id: String { entry.id }
    public let entry: PermissionEntry
    public let status: PermissionStatus
    /// Where the app lives, when it was found. Used for its icon and its name.
    public let appPath: String?

    public init(entry: PermissionEntry, status: PermissionStatus, appPath: String?) {
        self.entry = entry
        self.status = status
        self.appPath = appPath
    }
}

public enum PermissionServices {
    private static let known: [(service: String, name: String)] = [
        ("kTCCServiceSystemPolicyAllFiles", "Full Disk Access"),
        ("kTCCServiceAccessibility", "Accessibility"),
        ("kTCCServiceScreenCapture", "Screen Recording"),
        ("kTCCServiceListenEvent", "Input Monitoring"),
        ("kTCCServicePostEvent", "Event Posting"),
        ("kTCCServiceDeveloperTool", "Developer Tools"),
        ("kTCCServiceRemoteDesktop", "Remote Desktop"),
        ("kTCCServiceCamera", "Camera"),
        ("kTCCServiceMicrophone", "Microphone"),
        ("kTCCServiceAppleEvents", "Automation"),
    ]

    /// Friendly name for a TCC service. Unknown ones lose the prefix and get spaces,
    /// for example `kTCCServiceSystemPolicyDesktopFolder` becomes "System Policy Desktop Folder".
    public static func name(for service: String) -> String {
        if let match = known.first(where: { $0.service == service }) {
            return match.name
        }
        let bare =
            service.hasPrefix("kTCCService") ? String(service.dropFirst(11)) : service
        var result = ""
        for character in bare {
            if character.isUppercase, !result.isEmpty {
                result += " "
            }
            result.append(character)
        }
        return result
    }

    /// Known services first in a fixed order, then the rest alphabetically.
    public static func sorted(_ services: [String]) -> [String] {
        func rank(_ service: String) -> Int {
            known.firstIndex { $0.service == service } ?? known.count
        }
        return services.sorted { (rank($0), $0) < (rank($1), $1) }
    }
}

public enum PermissionParser {
    private struct Row: Decodable {
        let service: String
        let client: String
        let clientType: Int
        let authValue: Int
        let lastModified: Int

        private enum CodingKeys: String, CodingKey {
            case service, client
            case clientType = "client_type"
            case authValue = "auth_value"
            case lastModified = "last_modified"
        }
    }

    /// Reads `sqlite3 -readonly -json` output. sqlite3 prints nothing for zero rows. One entry per
    /// (service, client): the table's key also includes an indirect object, which would repeat rows.
    public static func entries(fromJSON text: String) -> [PermissionEntry] {
        guard let start = text.firstIndex(of: "["),
            let rows = try? JSONDecoder()
                .decode([Row].self, from: Data(text[start...].utf8))
        else {
            return []
        }
        var byID: [String: PermissionEntry] = [:]
        for row in rows {
            let entry = PermissionEntry(
                service: row.service,
                client: row.client,
                clientType: row.clientType,
                authValue: row.authValue,
                lastModified: Date(timeIntervalSince1970: TimeInterval(row.lastModified))
            )
            if let existing = byID[entry.id] {
                // Keep the newest row, and call it allowed if any row allows it.
                let allowed = existing.authValue == 2 || entry.authValue == 2
                let newest =
                    existing.lastModified >= entry.lastModified ? existing : entry
                byID[entry.id] = PermissionEntry(
                    service: newest.service,
                    client: newest.client,
                    clientType: newest.clientType,
                    authValue: allowed ? 2 : newest.authValue,
                    lastModified: newest.lastModified
                )
            }
            else {
                byID[entry.id] = entry
            }
        }
        return Array(byID.values)
    }
}

public enum PermissionAudit {
    /// A false "not installed" is the dangerous mistake: resetting a helper's access breaks an
    /// app that is still there. So an entry is only `notFound` when two independent lookups
    /// both miss, and Apple's own clients and path-type clients are never removable.
    public static func status(
        for entry: PermissionEntry,
        foundByLaunchServices: Bool,
        foundBySpotlight: Bool
    ) -> PermissionStatus {
        if entry.clientType != 0 || entry.client.hasPrefix("com.apple.") {
            return .kept
        }
        return foundByLaunchServices || foundBySpotlight ? .installed : .notFound
    }

    /// One `mdfind` query that finds every bundle identifier in `ids`.
    public static func spotlightQuery(ids: [String]) -> String {
        ids.map {
            "kMDItemCFBundleIdentifier == '\($0.replacingOccurrences(of: "'", with: ""))'"
        }
        .joined(separator: " || ")
    }
}

/// A throwaway app bundle used to make `tccutil reset` work for an app that is gone: `tccutil`
/// resolves the bundle identifier through LaunchServices and refuses unknown ones (error -10814).
public enum StubBundle {
    /// Identifiers come from a database and end up in file paths and commands, so they must be plain.
    public static func isSafeBundleID(_ id: String) -> Bool {
        guard let first = id.first, id.count <= 200, !id.contains("..") else {
            return false
        }
        func plain(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber)
        }
        return plain(first) && id.allSatisfy { plain($0) || ".-_".contains($0) }
    }

    /// Whether a TCC client name may be passed to `tccutil` and written into a stand-in bundle.
    /// Some apps register names with spaces and colons, such as "unity.Studio Name.Game", so those
    /// are allowed. Every name is quoted in commands and escaped in the plist, and the stand-in
    /// folder is named by number, so the name never reaches a path.
    public static func isSafeTCCClient(_ id: String) -> Bool {
        guard let first = id.first, id.count <= 200, !id.contains("..") else {
            return false
        }
        func plain(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber)
        }
        return plain(first) && id.allSatisfy { plain($0) || " .-_:+,()".contains($0) }
    }

    public static func infoPlist(bundleID: String) -> String {
        let id = xmlEscaped(bundleID)
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>CFBundleIdentifier</key><string>\(id)</string>
            <key>CFBundleName</key><string>MacDoctorStub</string>
            <key>CFBundleExecutable</key><string>stub</string>
            <key>CFBundlePackageType</key><string>APPL</string>
            <key>LSUIElement</key><true/>
            </dict></plist>
            """
    }

    /// One shell command that resets the permission of each app with `tccutil`, for entries that
    /// only root can change. Each app has a stand-in bundle at `stub`, which is registered for the
    /// moment `tccutil` needs it and unregistered afterwards. Returns nil if nothing is safe to run.
    public static func adminResetCommand(
        resets: [(service: String, bundleID: String, stub: String)],
        lsregister: String
    ) -> String? {
        let steps = resets.filter { isSafeTCCClient($0.bundleID) }
            .map { reset -> String in
                let name = AdminScript.quote(tccutilService(for: reset.service))
                let id = AdminScript.quote(reset.bundleID)
                let stub = AdminScript.quote(reset.stub)
                let register = AdminScript.quote(lsregister)
                return "\(register) -f \(stub); /usr/bin/tccutil reset \(name) \(id); "
                    + "\(register) -u \(stub)"
            }
        return steps.isEmpty ? nil : steps.joined(separator: "; ")
    }

    private static func xmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(
                of: "<",
                with: "&lt;"
            )
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// The name `tccutil` takes: the TCC service without its `kTCCService` prefix.
    public static func tccutilService(for service: String) -> String {
        service.hasPrefix("kTCCService") ? String(service.dropFirst(11)) : service
    }
}
