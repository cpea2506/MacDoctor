import Foundation

/// The dry runs of `brew autoremove` and `brew cleanup`, so the user sees what a removal would
/// take before it runs.
public enum HomebrewCleanup {
    public static let brewPaths = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]

    /// The settings that stop Homebrew updating itself or phoning home during a dry run or cleanup.
    public static let quietEnvironment = [
        "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ANALYTICS": "1",
        "HOMEBREW_NO_INSTALL_CLEANUP": "1",
    ]

    /// Lists the formulae `brew autoremove -n` says nothing needs, which follow its header line.
    public static func unneededFormulae(fromDryRun text: String) -> [String] {
        var names: [String] = []
        var listing = false

        for line in text.split(separator: "\n").map(String.init) {
            if line.hasPrefix("==>") {
                listing = line.contains("autoremove")
            } else if listing, !line.isEmpty, !line.contains(" ") {
                names.append(line)
            }
        }

        return names
    }

    /// Reads the size from "This operation would free approximately 1.2GB of disk space.",
    /// where Homebrew counts a kilobyte as 1024 bytes. Returns zero when nothing would go.
    public static func freeableBytes(fromDryRun text: String) -> Int64 {
        guard let line = text.split(separator: "\n").first(where: { $0.contains("approximately") }),
            let size = line.components(separatedBy: "approximately ").last?
                .split(separator: " ").first
        else {
            return 0
        }

        let units: [(String, Double)] = [
            ("TB", 1_099_511_627_776), ("GB", 1_073_741_824), ("MB", 1_048_576), ("KB", 1_024),
            ("B", 1),
        ]

        for (suffix, factor) in units where size.hasSuffix(suffix) {
            if let number = Double(size.dropLast(suffix.count)) {
                return Int64(number * factor)
            }
        }

        return 0
    }
}
