import Foundation

/// An app opened from Finder does not get what a shell sets up, and Homebrew depends on two of
/// those things. Without them `brew doctor` reports problems that a terminal does not.
public enum HomebrewEnvironment {
    private static let brewFolders = [
        "/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/local/sbin",
    ]

    /// The variables to add when running `brew`, given the ones the app has.
    /// - PATH starts with Homebrew's folders, or doctor warns that system tools come first.
    /// - XDG_CONFIG_HOME points at ~/.config when Homebrew's trust list lives there. Homebrew reads
    ///   it from $XDG_CONFIG_HOME/homebrew, and falls back to ~/.homebrew without the variable, so
    ///   every tap would look untrusted.
    public static func variables(
        base: [String: String] = ProcessInfo.processInfo.environment,
        home: String = NSHomeDirectory(),
        fileManager: FileManager = .default
    ) -> [String: String] {
        var existing = (base["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
            .split(separator: ":")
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
