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
    /// Whether the entry is in the system-wide database, which only root can change.
    public var isSystemWide = false

    public init(
        service: String, client: String, clientType: Int, authValue: Int, lastModified: Date
    ) {
        self.service = service
        self.client = client
        self.clientType = clientType
        self.authValue = authValue
        self.lastModified = lastModified
    }

    /// A readable name for an entry that has no app to ask, the last part of its identifier
    /// without a trailing hash.
    public var displayName: String {
        if clientType != 0 {
            return (client as NSString).lastPathComponent
        }

        let labels = client.split(separator: ".").map(String.init)

        if labels.count > 1, let last = labels.last, last.count >= 16, last.allSatisfy(\.isHexDigit)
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
    /// An app that neither LaunchServices nor Spotlight knows, the only status that may be removed.
    case notFound
    /// An entry never offered for removal, such as Apple's own clients and path-type clients.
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

    /// Turns a TCC service into a readable name, because unknown ones would otherwise show a raw
    /// `kTCCService` key.
    public static func name(for service: String) -> String {
        if let match = known.first(where: { $0.service == service }) {
            return match.name
        }

        let bare = service.hasPrefix("kTCCService") ? String(service.dropFirst(11)) : service
        var result = ""

        for character in bare {
            if character.isUppercase, !result.isEmpty {
                result += " "
            }

            result.append(character)
        }

        return result
    }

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

    /// Merges rows into one entry per service and client, because the table's key also includes
    /// an indirect object that would repeat rows.
    public static func entries(fromJSON text: String) -> [PermissionEntry] {
        guard let start = text.firstIndex(of: "["),
            let rows = try? JSONDecoder().decode([Row].self, from: Data(text[start...].utf8))
        else {
            return []
        }

        var byID: [String: PermissionEntry] = [:]

        for row in rows {
            let entry = PermissionEntry(
                service: row.service, client: row.client, clientType: row.clientType,
                authValue: row.authValue,
                lastModified: Date(timeIntervalSince1970: TimeInterval(row.lastModified)))

            if let existing = byID[entry.id] {
                let allowed = existing.authValue == 2 || entry.authValue == 2
                let newest = existing.lastModified >= entry.lastModified ? existing : entry
                byID[entry.id] = PermissionEntry(
                    service: newest.service, client: newest.client, clientType: newest.clientType,
                    authValue: allowed ? 2 : newest.authValue, lastModified: newest.lastModified)
            } else {
                byID[entry.id] = entry
            }
        }

        return Array(byID.values)
    }
}

public enum PermissionAudit {
    /// Calls an entry `notFound` only when two independent lookups both miss, because a false
    /// "not installed" is the dangerous mistake.
    public static func status(
        for entry: PermissionEntry, foundByLaunchServices: Bool, foundBySpotlight: Bool
    ) -> PermissionStatus {
        if entry.clientType != 0 || entry.client.hasPrefix("com.apple.") {
            return .kept
        }

        return foundByLaunchServices || foundBySpotlight ? .installed : .notFound
    }

    public static func spotlightQuery(ids: [String]) -> String {
        ids.map { "kMDItemCFBundleIdentifier == '\($0.replacingOccurrences(of: "'", with: ""))'" }
            .joined(separator: " || ")
    }
}

/// A throwaway app bundle that lets `tccutil reset` work for an app that is gone, because it
/// refuses identifiers LaunchServices does not know (error -10814).
public enum StubBundle {
    /// Rejects odd identifiers because they come from a database and end up in paths and commands.
    public static func isSafeBundleID(_ id: String) -> Bool {
        guard let first = id.first, id.count <= 200, !id.contains("..") else {
            return false
        }

        func plain(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber)
        }

        return plain(first) && id.allSatisfy { plain($0) || ".-_".contains($0) }
    }

    /// Allows names with spaces or colons, as Unity games register, because they are quoted in
    /// commands and escaped in the plist, and the stand-in folder is named by number.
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

    /// Resets permissions that only root can change, registering each stand-in bundle at `stub`
    /// only while `tccutil` runs so that nothing stays registered.
    public static func adminResetCommand(
        resets: [(service: String, bundleID: String, stub: String)], lsregister: String
    ) -> String? {
        let steps = resets.filter { isSafeTCCClient($0.bundleID) }.map { reset -> String in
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
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(
            of: "<", with: "&lt;"
        )
        .replacingOccurrences(of: ">", with: "&gt;")
    }

    public static func tccutilService(for service: String) -> String {
        service.hasPrefix("kTCCService") ? String(service.dropFirst(11)) : service
    }
}
