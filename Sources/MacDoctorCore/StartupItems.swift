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

    public init(label: String, scope: String, path: String, program: String, status: StartupStatus)
    {
        self.label = label
        self.scope = scope
        self.path = path
        self.program = program
        self.status = status
    }

    /// Turns a launchd plist into an item without touching the disk, so tests can fake `exists`.
    public static func parse(
        _ plist: [String: Any], path: String, scope: String, exists: (String) -> Bool
    ) -> StartupItem {
        let program =
            plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first ?? ""
        let status: StartupStatus

        if plist["Disabled"] as? Bool == true {
            status = .disabled
        } else if program.hasPrefix("/") && !exists(program) {
            status = .missing
        } else {
            status = .active
        }

        let label =
            plist["Label"] as? String
            ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension

        return StartupItem(label: label, scope: scope, path: path, program: program, status: status)
    }

    /// The wording that matches how the item is removed, since a plist goes to the Trash.
    public var removalWording: RemovalWording {
        RemovalWording(
            scope == "Login Item" ? .remove : .trash,
            subject: RemovalWording.subject(name: label, count: 1))
    }

    /// Whether the app can remove it. Background items belong to System Settings.
    public var isRemovable: Bool {
        scope != "Background Item"
    }

    /// Whether removal needs an administrator password, since system-wide items live in /Library.
    public var needsAdmin: Bool {
        scope == "Global Agent" || scope == "Daemon"
    }

    /// Unloads a /Library plist and moves it to the Trash rather than deleting it, so the user
    /// can undo it.
    public static func adminRemovalCommand(
        path: String, trashPath: String, domain: String, owner: String
    ) -> String {
        let quote = AdminScript.quote

        return "/bin/launchctl bootout \(domain) \(quote(path)); "
            + "/bin/mv \(quote(path)) \(quote(trashPath)); "
            + "/usr/sbin/chown \(owner) \(quote(trashPath))"
    }

    /// Escapes quotes and backslashes so the name cannot break out of the AppleScript string.
    public static func removeLoginItemScript(name: String) -> String {
        let escaped = name.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(
            of: "\"", with: "\\\"")

        return "tell application \"System Events\" to delete login item \"\(escaped)\""
    }

    private static let systemFolders = [
        "/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/", "/usr/libexec/", "/System/",
    ]

    /// Reads the entries of `sfltool dumpbtm`, which has no documented format, so any block that
    /// lacks a name is skipped. Apple's own items and disabled ones are left out.
    public static func backgroundItems(fromDumpBTM text: String) -> [StartupItem] {
        var blocks: [[String: String]] = []

        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("#"), trimmed.hasSuffix(":") {
                blocks.append([:])
            } else if !blocks.isEmpty, let colon = trimmed.firstIndex(of: ":") {
                let key = String(trimmed[..<colon])
                let value = trimmed[trimmed.index(after: colon)...]
                    .trimmingCharacters(in: .whitespaces)

                if blocks[blocks.count - 1][key] == nil {
                    blocks[blocks.count - 1][key] = value
                }
            }
        }

        var seen: Set<String> = []

        return blocks.compactMap { block in
            // The identifier of a legacy item starts with a number, as in `16.com.apple.x`.
            let identifier = (block["Identifier"] ?? "").drop(while: { $0.isNumber || $0 == "." })
            let url = block["URL"] ?? ""
            let executable = block["Executable Path"] ?? ""
            let isApple =
                identifier.hasPrefix("com.apple.")
                || (url as NSString).lastPathComponent.hasPrefix("com.apple.")
                || (block["Developer Name"] ?? "").hasPrefix("Apple")
                || systemFolders.contains { executable.hasPrefix($0) }

            // A disallowed item is registered but waits for the user, so nothing is running.
            guard let name = block["Name"], !name.isEmpty, name != "(null)",
                let disposition = block["Disposition"], disposition.contains("enabled"),
                !disposition.contains("disallowed"), !isApple,
                seen.insert(name + executable).inserted
            else {
                return nil
            }

            let program = block["Executable Path"] ?? block["URL"] ?? ""

            return StartupItem(
                label: name, scope: "Background Item", path: "background-item:\(name):\(program)",
                program: program, status: .active)
        }
    }

    public static func loginItems(fromOsascript text: String) -> [StartupItem] {
        return text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map {
                StartupItem(
                    label: $0, scope: "Login Item", path: "login-item:\($0)",
                    program: "System Settings",
                    status: .active)
            }
    }

    /// Adds up the memory and CPU of the running processes that belong to each item. A login item
    /// has no program of its own, so its app is found by name in the process path.
    public static func usage(of items: [StartupItem], in samples: [ProcessSample])
        -> [StartupItem.ID: ProcessSample]
    {
        var result: [StartupItem.ID: ProcessSample] = [:]

        for item in items {
            let matches = samples.filter { sample in
                item.scope == "Login Item"
                    ? sample.name.contains("/\(item.label).app/")
                    : !item.program.isEmpty && sample.name == item.program
            }

            if let first = matches.first {
                result[item.id] = ProcessSample(
                    id: first.id, cpu: matches.reduce(0) { $0 + $1.cpu },
                    rssKB: matches.reduce(0) { $0 + $1.rssKB }, name: item.label)
            }
        }

        return result
    }

    public static func scan() -> [StartupItem] {
        let fileManager = FileManager.default
        let places = [
            ("\(NSHomeDirectory())/Library/LaunchAgents", "User Agent"),
            ("/Library/LaunchAgents", "Global Agent"),
            ("/Library/LaunchDaemons", "Daemon"),
        ]

        return places.flatMap { dir, scope -> [StartupItem] in
            ((try? fileManager.contentsOfDirectory(atPath: dir)) ?? [])
                .filter { $0.hasSuffix(".plist") }
                .compactMap { name in
                    let path = "\(dir)/\(name)"
                    guard let plist = NSDictionary(contentsOfFile: path) as? [String: Any] else {
                        return nil
                    }

                    return parse(
                        plist, path: path, scope: scope, exists: fileManager.isExecutableFile)
                }
        }
        .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }
}
