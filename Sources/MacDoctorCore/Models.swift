import Foundation

public struct ProcSample: Identifiable, Sendable {
    public let id: Int
    public let cpu: Double
    public let rssKB: Int
    public let name: String

    public init(id: Int, cpu: Double, rssKB: Int, name: String) {
        self.id = id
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

public struct HealthSnapshot: Sendable {
    public var loadAverage = "—"
    public var cpuCount = 0
    public var freeMB = 0
    public var compressorMB = 0
    public var wiredMB = 0
    public var swapTotalMB = 0
    public var swapUsedMB = 0
    public var pageInsPerSec = 0
    public var topCPU: [ProcSample] = []
    public var topMem: [ProcSample] = []

    public init() {}

    public var verdict: Verdict {
        if pageInsPerSec > 200 {
            return .critical
        }
        if compressorMB > 1500 || freeMB < 300 {
            return .warn
        }
        return .ok
    }

    public var verdictText: String {
        switch verdict {
        case .ok:
            return "OK — memory healthy."
        case .warn:
            return "RAM nearly full — heavy compression. Free memory."
        case .critical:
            return "HIGH disk paging — swap thrash. Close the top memory hogs."
        }
    }
}

public enum Verdict: Sendable {
    case ok
    case warn
    case critical
}

public struct ToolCheck: Identifiable, Sendable {
    public enum State: Sendable {
        case ok
        case update
    }

    public let id: String
    public let name: String
    public let path: String
    public let version: String
    public let note: String
    public let bytes: Int64
    public let state: State

    public init(
        name: String,
        path: String,
        version: String,
        note: String = "",
        bytes: Int64 = 0,
        state: State = .ok
    ) {
        self.id = name
        self.name = name
        self.path = path
        self.version = version
        self.note = note
        self.bytes = bytes
        self.state = state
    }
}

public struct DiskItem: Identifiable, Sendable {
    public let id: UUID
    public let bytes: Int64
    public let path: String

    public init(id: UUID = UUID(), bytes: Int64, path: String) {
        self.id = id
        self.bytes = bytes
        self.path = path
    }

    public var sizeText: String {
        formatBytes(bytes)
    }
}

public struct DiskReport: Sendable {
    public var totalBytes: Int64 = 0
    public var usedBytes: Int64 = 0
    public var freeBytes: Int64 = 0
    public var usedFraction: Double = 0
    public var bigFiles: [DiskItem] = []
    public var homeFolders: [DiskItem] = []
    public var apps: [DiskItem] = []

    public init() {}
}

public struct CleanTarget: Identifiable, Sendable {
    public let id: UUID
    public let path: URL
    public let bytes: Int64

    public init(id: UUID = UUID(), path: URL, bytes: Int64) {
        self.id = id
        self.path = path
        self.bytes = bytes
    }

    public var sizeText: String {
        formatBytes(bytes)
    }
}

public func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
