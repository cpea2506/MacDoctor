import Foundation

public enum FileSize {
    /// Runs off the main thread and counts a path that cannot be read as zero.
    public static func of(_ url: URL) async -> Int64 {
        let output = await CommandRunner.run("/usr/bin/du", ["-sk", url.path])
        let kilobytes = output.split(separator: "\t").first.flatMap { Int64($0) } ?? 0

        return kilobytes * 1024
    }
}
