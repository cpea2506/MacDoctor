import Foundation

public enum StartupStatus: String, Sendable {
    case active = "Active"
    case disabled = "Disabled"
    case missing = "Program missing"
}

/// A launchd agent or daemon that starts something at login or boot.
public struct StartupItem: Identifiable, Sendable {
    public var id: String { path }
    public let label: String
    public let scope: String
    public let path: String
    public let program: String
    public let status: StartupStatus

    public init(
        label: String,
        scope: String,
        path: String,
        program: String,
        status: StartupStatus
    ) {
        self.label = label
        self.scope = scope
        self.path = path
        self.program = program
        self.status = status
    }

    /// Pure: turns a launchd plist into an item. `exists` answers whether a program path is executable.
    public static func parse(
        _ plist: [String: Any],
        path: String,
        scope: String,
        exists: (String) -> Bool
    ) -> StartupItem {
        let program =
            plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first
            ?? ""
        let status: StartupStatus
        if plist["Disabled"] as? Bool == true {
            status = .disabled
        }
        else if program.hasPrefix("/") && !exists(program) {
            status = .missing
        }
        else {
            status = .active
        }
        let label =
            plist["Label"] as? String
            ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return StartupItem(
            label: label,
            scope: scope,
            path: path,
            program: program,
            status: status
        )
    }

    /// Login items are simply removed; an agent or daemon plist goes to the Trash.
    public var removalWording: RemovalWording {
        RemovalWording(
            scope == "Login Item" ? .remove : .trash,
            subject: RemovalWording.subject(name: label, count: 1)
        )
    }

    /// System-wide agents and daemons live in /Library and need an administrator password to remove.
    public var needsAdmin: Bool {
        scope == "Global Agent" || scope == "Daemon"
    }

    /// The shell command that unloads a /Library plist and moves it to the Trash, to run as root
    /// through `AdminScript.run`. `domain` is the launchd domain ("system" for daemons,
    /// "gui/<uid>" for global agents).
    public static func adminRemovalCommand(
        path: String,
        trashPath: String,
        domain: String,
        owner: String
    ) -> String {
        let quote = AdminScript.quote
        return "/bin/launchctl bootout \(domain) \(quote(path)); "
            + "/bin/mv \(quote(path)) \(quote(trashPath)); "
            + "/usr/sbin/chown \(owner) \(quote(trashPath))"
    }

    /// AppleScript that deletes one login item. Quotes and backslashes in the name are escaped.
    public static func removeLoginItemScript(name: String) -> String {
        let escaped = name.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(
                of: "\"",
                with: "\\\""
            )
        return "tell application \"System Events\" to delete login item \"\(escaped)\""
    }

    /// Parses a successful osascript reply such as "Dropbox, Rectangle" into login items.
    public static func loginItems(fromOsascript text: String) -> [StartupItem] {
        return text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map {
                StartupItem(
                    label: $0,
                    scope: "Login Item",
                    path: "login-item:\($0)",
                    program: "System Settings",
                    status: .active
                )
            }
    }

    public static func scan() -> [StartupItem] {
        let fileManager = FileManager.default
        let places = [
            ("\(NSHomeDirectory())/Library/LaunchAgents", "User Agent"),
            ("/Library/LaunchAgents", "Global Agent"),
            ("/Library/LaunchDaemons", "Daemon"),
        ]
        return
            places.flatMap { dir, scope -> [StartupItem] in
                ((try? fileManager.contentsOfDirectory(atPath: dir)) ?? [])
                    .filter { $0.hasSuffix(".plist") }
                    .compactMap { name in
                        let path = "\(dir)/\(name)"
                        guard
                            let plist = NSDictionary(contentsOfFile: path)
                                as? [String: Any]
                        else {
                            return nil
                        }
                        return parse(
                            plist,
                            path: path,
                            scope: scope,
                            exists: fileManager.isExecutableFile
                        )
                    }
            }
            .sorted {
                $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
            }
    }
}
