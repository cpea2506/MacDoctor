import Foundation

/// The shell setup Homebrew depends on, which an app opened from Finder does not get.
/// Without it `brew doctor` reports problems that a terminal does not.
public enum HomebrewEnvironment {
    private static let brewFolders = [
        "/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/local/sbin",
    ]

    /// Puts Homebrew's folders first in PATH or doctor warns about the order. Points
    /// XDG_CONFIG_HOME at ~/.config when the tap trust list is there, or Homebrew trusts no tap.
    public static func variables(
        base: [String: String] = ProcessInfo.processInfo.environment,
        home: String = NSHomeDirectory(), fileManager: FileManager = .default
    ) -> [String: String] {
        var existing = (base["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":")
            .map(String.init)
        existing.removeAll { brewFolders.contains($0) }
        var result = ["PATH": (brewFolders + existing).joined(separator: ":")]

        let trust = "/homebrew/trust.json"

        if base["XDG_CONFIG_HOME"] == nil,
            fileManager.fileExists(atPath: home + "/.config" + trust),
            !fileManager.fileExists(atPath: home + "/.homebrew/trust.json")
        {
            result["XDG_CONFIG_HOME"] = home + "/.config"
        }

        return result
    }
}
