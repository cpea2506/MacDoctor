import Foundation

/// Helpers for removing an app: the Mole command line cleaner, when it is installed, and the
/// Terminal script that runs it so its own confirmation stays in front of the person.
public enum AppRemoval {
    public static func locateMole() -> String? {
        ["/opt/homebrew/bin/mo", "/usr/local/bin/mo"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private struct MoleEntry: Decodable {
        let path: String
        let uninstallName: String

        private enum CodingKeys: String, CodingKey {
            case path
            case uninstallName = "uninstall_name"
        }
    }

    /// Reads the JSON from `mo uninstall --list` and returns the name `mo uninstall` accepts for the
    /// app at `path`. It can differ from the app's name, for example "discord" for Discord.app.
    public static func moleName(forAppAt path: String, fromList text: String) -> String? {
        guard let start = text.firstIndex(of: "["),
            let entries = try? JSONDecoder().decode(
                [MoleEntry].self, from: Data(text[start...].utf8))
        else {
            return nil
        }
        return entries.first { $0.path == path }?.uninstallName
    }

    public static func moleCommand(uninstallName: String) -> String {
        "mo uninstall \(AdminScript.quote(uninstallName))"
    }

    /// AppleScript that opens a Terminal window running `command`.
    public static func terminalScript(running command: String) -> String {
        "tell application \"Terminal\"\nactivate\ndo script \"\(AdminScript.escaped(command))\"\nend tell"
    }
}
