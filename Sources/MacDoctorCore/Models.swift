import Foundation

public struct ProcessSample: Identifiable, Sendable {
    public let id: Int
    public let uid: UInt32
    public let cpu: Double
    public let rssKB: Int
    public let name: String

    public init(id: Int, uid: UInt32 = 0, cpu: Double, rssKB: Int, name: String) {
        self.id = id
        self.uid = uid
        self.cpu = cpu
        self.rssKB = rssKB
        self.name = name
    }

    public var rssText: String {
        formatBytes(Int64(rssKB) * 1024)
    }

    public var shortName: String {
        (name as NSString).lastPathComponent
    }
}

/// The kernel's own memory pressure level. This, not the amount of free RAM, says whether the Mac
/// is short of memory, because macOS keeps free RAM low on purpose and uses the rest as cache.
public enum MemoryPressure: Int, Sendable {
    case normal = 1
    case warning = 2
    case critical = 4

    public var label: String {
        switch self {
        case .normal:
            return "Normal"
        case .warning:
            return "Warning"
        case .critical:
            return "Critical"
        }
    }
}

public enum ThermalLevel: Int, Sendable {
    case nominal = 0
    case fair
    case serious
    case critical

    public var message: String? {
        switch self {
        case .nominal:
            return nil
        case .fair:
            return "Mac is warming up"
        case .serious:
            return "Mac is hot and slowing the CPU down"
        case .critical:
            return "Mac is very hot and heavily throttled"
        }
    }
}

public struct HealthSnapshot: Sendable {
    public var loadAverage = "—"
    public var cpuCount = 0
    public var freeMB = 0
    public var compressorMB = 0
    public var wiredMB = 0
    public var swapTotalMB = 0
    public var swapUsedMB = 0
    public var pageInsPerSec = 0
    public var pressure = MemoryPressure.normal
    public var thermal = ThermalLevel.nominal
    public var lowPowerMode = false
    /// Share of the startup disk that is free, 0 to 1. Nil until it has been read.
    public var diskFreeFraction: Double?
    public var uptimeSummary: String?
    public var restartSuggested = false
    /// The biggest memory user the user could close. A system helper such as a WebKit process is
    /// never named because closing it would be useless advice.
    public var suggestion: String?
    public var topCPU: [ProcessSample] = []
    public var topMem: [ProcessSample] = []

    public init() {}

    public var verdict: Verdict {
        if pressure == .critical || pageInsPerSec > 200 {
            return .critical
        }

        return pressure == .warning ? .warn : .ok
    }

    /// Causes of slowness other than memory, such as heat and Low Power Mode. Empty when there are
    /// none.
    public var slowdownNotes: [String] {
        var notes: [String] = []

        if let message = thermal.message {
            notes.append(message)
        }

        if lowPowerMode {
            notes.append("Low Power Mode is on, which slows your Mac to save energy")
        }

        return notes
    }

    public var verdictText: String {
        let biggest = suggestion.map { "Closing \($0) would help most." } ?? ""

        switch verdict {
        case .ok:
            return "Memory is healthy. Low free RAM is normal, macOS uses it as cache."
        case .warn:
            return "Memory is under pressure: macOS is compressing and swapping. \(biggest)"
        case .critical:
            return "Memory is critically short and the disk is paging hard. \(biggest)"
        }
    }
}

public enum Verdict: Sendable {
    case ok
    case warn
    case critical
}

/// Space on the startup disk, shown in the Disk page's storage card.
public struct StorageInfo: Sendable, Equatable {
    public let totalBytes: Int64
    public let freeBytes: Int64
    /// Space macOS gives back by itself when needed, already counted in `freeBytes`.
    public let purgeableBytes: Int64

    public init(totalBytes: Int64, freeBytes: Int64, purgeableBytes: Int64 = 0) {
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.purgeableBytes = purgeableBytes
    }

    public var usedBytes: Int64 { max(0, totalBytes - freeBytes) }
    public var usedFraction: Double {
        totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
    }
    /// The fraction of free space, computed straight from the free bytes because `1 - usedFraction`
    /// rounds 0.10 down to 0.0999....
    public var freeFraction: Double {
        totalBytes > 0 ? min(1, max(0, Double(freeBytes) / Double(totalBytes))) : 1
    }

    public enum Level: Sendable {
        case healthy, filling, critical
    }

    /// Under 10 percent free is filling and under 5 critical, the point where macOS has little
    /// room for swap and caches.
    public var level: Level {
        freeFraction < 0.05 ? .critical : freeFraction < 0.10 ? .filling : .healthy
    }
}

public struct DiskItem: Identifiable, Sendable {
    public let id: UUID
    public var bytes: Int64
    public let path: String
    /// Whether the folder's size is still being worked out, so `bytes` is not final.
    public var isMeasuring: Bool
    /// Whether measuring ran out of time, so `bytes` is unknown rather than zero.
    public var isUnmeasurable = false

    public init(id: UUID = UUID(), bytes: Int64, path: String, isMeasuring: Bool = false) {
        self.id = id
        self.bytes = bytes
        self.path = path
        self.isMeasuring = isMeasuring
    }

    public var sizeText: String {
        isMeasuring ? "Measuring…" : isUnmeasurable ? "Too large to measure" : formatBytes(bytes)
    }
}

public struct DiskReport: Sendable {
    public var totalBytes: Int64 = 0
    public var usedBytes: Int64 = 0
    public var freeBytes: Int64 = 0
    public var usedFraction: Double = 0
    public var bigFiles: [DiskItem] = []
    public var homeFolders: [DiskItem] = []

    public init() {}
}

/// Something the Clean page can delete for good, such as a log folder or an app's cache.
public struct CleanTarget: Identifiable, Sendable {
    public var id: String { path.path }
    public let path: URL
    public let bytes: Int64
    /// The label the filter and the Kind column show, such as "Logs", "App caches" or "Xcode".
    public let kind: String
    /// Whether the target is a system-wide cache, which only an administrator can delete.
    public let needsAdmin: Bool

    public init(path: URL, bytes: Int64, kind: String, needsAdmin: Bool = false) {
        self.path = path
        self.bytes = bytes
        self.kind = kind
        self.needsAdmin = needsAdmin
    }

    public var sizeText: String {
        formatBytes(bytes)
    }
}

/// Lets Foundation agree the noun with the count, giving "1 item" or "3 items".
public func counted(_ count: Int, _ noun: String) -> String {
    String(AttributedString(localized: "^[\(count) \(noun)](inflect: true)").characters)
}

public func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
