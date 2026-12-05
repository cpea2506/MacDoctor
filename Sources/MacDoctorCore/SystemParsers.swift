import Foundation

/// Pure parsers for common macOS command output. Kept free of I/O so they are easy to test.
public enum SystemParsers {
    public static func loadAverage(from text: String) -> String {
        if let open = text.firstIndex(of: "{"), let close = text.firstIndex(of: "}"),
            open < close
        {
            return text[text.index(after: open)..<close]
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
        }
        guard let range = text.range(of: "load averages:") else {
            return "—"
        }
        return text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func value(after label: String, in text: String) -> Int {
        for line in text.split(separator: "\n") where line.contains(label) {
            let tail = line.replacingOccurrences(of: label, with: "")
            let digits = tail.filter(\.isNumber)
            return Int(digits) ?? 0
        }
        return 0
    }

    public static func megabytes(_ pages: Int, pageSize: Int) -> Int {
        pages * pageSize / 1_048_576
    }

    /// Reads `sysctl -n kern.memorystatus_vm_pressure_level` (1 normal, 2 warning, 4 critical).
    public static func memoryPressure(from text: String) -> MemoryPressure {
        MemoryPressure(
            rawValue: Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 1
        )
            ?? .normal
    }

    public static func swap(from text: String) -> (total: Int, used: Int) {
        let numbers =
            text
            .split(whereSeparator: { !"0123456789.".contains($0) })
            .compactMap { Double($0) }
        let total = numbers.first ?? 0
        let used = numbers.count > 1 ? numbers[1] : 0
        return (Int(total), Int(used))
    }

    public static func processes(from text: String) -> [ProcessSample] {
        var result: [ProcessSample] = []
        for line in text.split(separator: "\n").dropFirst() {
            let parts = line.split(
                separator: " ",
                maxSplits: 4,
                omittingEmptySubsequences: true
            )
            guard parts.count == 5 else {
                continue
            }
            guard let pid = Int(parts[0]), let uid = UInt32(parts[1]),
                let cpu = Double(parts[2]),
                let rss = Int(parts[3])
            else {
                continue
            }
            result.append(
                ProcessSample(
                    id: pid,
                    uid: uid,
                    cpu: cpu,
                    rssKB: rss,
                    name: String(parts[4])
                )
            )
        }
        return result
    }

    public static func parseVolume(_ text: String, into report: inout DiskReport) {
        let lines = text.split(separator: "\n")
        guard lines.count >= 2 else {
            return
        }
        let fields = lines[1].split(separator: " ", omittingEmptySubsequences: true)
        guard fields.count >= 4 else {
            return
        }
        let totalKB = Int64(fields[1]) ?? 0
        let usedKB = Int64(fields[2]) ?? 0
        let freeKB = Int64(fields[3]) ?? 0
        report.totalBytes = totalKB * 1024
        report.usedBytes = usedKB * 1024
        report.freeBytes = freeKB * 1024
        if totalKB > 0 {
            report.usedFraction = Double(usedKB) / Double(totalKB)
        }
    }

    public static func diskItems(from text: String) -> [DiskItem] {
        var items: [DiskItem] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(
                separator: "\t",
                maxSplits: 1,
                omittingEmptySubsequences: true
            )
            guard parts.count == 2, let kilobytes = Int64(parts[0]) else {
                continue
            }
            items.append(DiskItem(bytes: kilobytes * 1024, path: String(parts[1])))
        }
        return items.sorted { $0.bytes > $1.bytes }
    }

    /// The entries directly inside `folder`, from `du` output that has one line per entry. A line
    /// for the folder itself, which `du -d1` adds as its last line, is dropped.
    public static func children(of folder: String, from text: String) -> [DiskItem] {
        let own =
            folder.hasSuffix("/") && folder.count > 1 ? String(folder.dropLast()) : folder
        return diskItems(from: text).filter { $0.path != own }
    }

    /// Keeps only entries at least `minimumDepth` levels below `root`, so deep
    /// analysis lists what is inside folders instead of repeating the folders.
    /// Drops a folder when one of its own subfolders already holds at least `share` of its size,
    /// because that subfolder tells the same story more precisely. "Mail", "Mail/V10" and the
    /// account folder inside it become the account folder, while "Containers", whose subfolders
    /// are all small, stays.
    public static func collapsingNested(
        _ items: [DiskItem],
        share: Double = 0.5
    ) -> [DiskItem] {
        var largestChild: [String: Int64] = [:]
        for item in items {
            let parent = (item.path as NSString).deletingLastPathComponent
            largestChild[parent] = max(largestChild[parent] ?? 0, item.bytes)
        }
        return items.filter {
            Double(largestChild[$0.path] ?? 0) < share * Double($0.bytes)
        }
    }

    public static func deepItems(
        from text: String,
        root: String,
        minimumDepth: Int = 2
    )
        -> [DiskItem]
    {
        let rootDepth = URL(fileURLWithPath: root).pathComponents.count
        return diskItems(from: text)
            .filter { item in
                URL(fileURLWithPath: item.path).pathComponents.count - rootDepth
                    >= minimumDepth
            }
    }
}
