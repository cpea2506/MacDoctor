import Foundation

/// Reads the sizes Docker prints, which use decimal units such as `1.2GB` and `45.6kB`.
public enum DockerUsage {
    private static let units: [(suffix: String, factor: Double)] = [
        ("TB", 1e12), ("GB", 1e9), ("MB", 1e6), ("kB", 1e3), ("KB", 1e3), ("B", 1),
    ]

    /// Returns nil for text that is not a size, and ignores a trailing share such as `(45%)`.
    public static func bytes(fromSize text: String) -> Int64? {
        let size = text.split(separator: " ").first.map(String.init) ?? ""

        for unit in units where size.hasSuffix(unit.suffix) {
            if let number = Double(size.dropLast(unit.suffix.count)), number >= 0 {
                return Int64(number * unit.factor)
            }
        }

        return nil
    }

    /// Adds up one size per line, as `docker image ls --format '{{.Size}}'` prints them.
    public static func totalBytes(fromSizes text: String) -> Int64 {
        text.split(separator: "\n").compactMap { bytes(fromSize: String($0)) }.reduce(0, +)
    }

    /// Finds what the build cache could give back in the JSON lines of `docker system df`.
    public static func buildCacheBytes(fromSystemDF text: String) -> Int64 {
        for line in text.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                let row = try? JSONSerialization.jsonObject(with: data) as? [String: String],
                row["Type"] == "Build Cache"
            else {
                continue
            }

            return bytes(fromSize: row["Reclaimable"] ?? "") ?? 0
        }

        return 0
    }
}
