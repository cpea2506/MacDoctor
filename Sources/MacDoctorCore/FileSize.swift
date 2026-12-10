import Foundation

public enum FileSize {
    /// Returns nil when `du` ran out of time, so a huge folder is never mistaken for an empty one.
    /// A path that cannot be read counts as zero.
    public static func of(_ url: URL) async -> Int64? {
        let result = await CommandRunner.runChecked("/usr/bin/du", ["-sk", url.path])
        guard !result.timedOut else {
            return nil
        }

        let kilobytes = result.output.split(separator: "\t").first.flatMap { Int64($0) } ?? 0

        return kilobytes * 1024
    }

    /// Measures the paths a few at a time, because one `du` per folder in a row is slow.
    public static func sizes(of urls: [URL], workers: Int = 4) async -> [Int64?] {
        await withTaskGroup(of: (Int, Int64?).self) { group in
            var results = [Int64?](repeating: nil, count: urls.count)
            var next = 0

            func addNext() {
                guard next < urls.count else {
                    return
                }

                let index = next
                next += 1
                group.addTask { (index, await of(urls[index])) }
            }

            for _ in 0..<min(workers, urls.count) {
                addNext()
            }

            while let (index, size) = await group.next() {
                results[index] = size
                addNext()
            }

            return results
        }
    }
}
