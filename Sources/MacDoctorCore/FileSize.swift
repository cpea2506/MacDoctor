import Foundation

public enum FileSize {
    /// Disk usage of a file or folder in bytes, from `du -sk`. It runs off the main thread, and a
    /// path that cannot be read counts as zero.
    public static func of(_ url: URL) async -> Int64 {
        let output = await CommandRunner.run("/usr/bin/du", ["-sk", url.path])
        let kilobytes = output.split(separator: "\t").first.flatMap { Int64($0) } ?? 0

        return kilobytes * 1024
    }
}
