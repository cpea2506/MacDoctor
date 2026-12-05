import Foundation

public enum SystemLeftoverKind: String, Sendable {
    case kernelExtension = "Kernel extension"
    case privilegedHelper = "Privileged helper"
}

/// A system-wide file left behind by an app that is gone, such as a kernel extension or a
/// privileged helper, with the launchd plist that starts it.
public struct SystemLeftover: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let kind: SystemLeftoverKind
    public let bundleID: String
    public let bytes: Int64
    /// The matching plist in /Library/LaunchDaemons, for a helper that has one.
    public let launchDaemonPlist: String?

    public init(
        path: String, kind: SystemLeftoverKind, bundleID: String, bytes: Int64,
        launchDaemonPlist: String?
    ) {
        self.path = path
        self.kind = kind
        self.bundleID = bundleID
        self.bytes = bytes
        self.launchDaemonPlist = launchDaemonPlist
    }
}

public enum SystemLeftoverRules {
    /// Returns the vendor of a bundle identifier, its first two labels, such as com.example.
    public static func vendorPrefix(_ id: String) -> String? {
        let labels = id.split(separator: ".")

        return labels.count >= 3 ? labels.prefix(2).joined(separator: ".") : nil
    }

    /// Treats an item as a leftover only when no installed or running app shares its vendor,
    /// because missing a real one is better than removing what a live app depends on.
    public static func isInUse(bundleID: String, installed: Set<String>, running: Set<String>)
        -> Bool
    {
        guard let vendor = vendorPrefix(bundleID) else {
            return true
        }

        return (installed.union(running)).contains { vendorPrefix($0) == vendor }
    }

    /// Moves every item into the user's Trash, owned by them so they can empty it.
    public static func removalCommand(
        items: [SystemLeftover], trashFolder: String, stamp: Int, owner: String
    ) -> String {
        let quote = AdminScript.quote
        var steps: [String] = []
        var trashed: [String] = []
        func move(_ path: String) {
            let target = "\(trashFolder)/\(stamp)-\((path as NSString).lastPathComponent)"
            steps.append("/bin/mv \(quote(path)) \(quote(target))")
            trashed.append(target)
        }
        for item in items {
            if item.kind == .privilegedHelper {
                let label = (item.path as NSString).lastPathComponent
                steps.append(
                    "/bin/launchctl bootout \(quote("system/\(label)")) 2>/dev/null || true")
            }

            move(item.path)
            if let plist = item.launchDaemonPlist {
                move(plist)
            }
        }

        steps.append("/usr/sbin/chown -R \(owner) \(trashed.map(quote).joined(separator: " "))")

        return steps.joined(separator: "; ")
    }
}
