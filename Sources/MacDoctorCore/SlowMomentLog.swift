import Foundation

/// A time the Mac struggled, kept with the processes that were using the most then.
public struct SlowMoment: Codable, Sendable, Equatable, Identifiable {
    public var id: Date { date }
    public let date: Date
    public let isCritical: Bool
    /// The busiest processes at that time, each as a name and its memory or CPU use.
    public let culprits: [String]

    public init(date: Date, isCritical: Bool, culprits: [String]) {
        self.date = date
        self.isCritical = isCritical
        self.culprits = culprits
    }
}

/// A short history of slow moments, so a slowdown that has passed can still be explained.
/// It only grows when health turns bad and is trimmed by count and age.
public struct SlowMomentLog: Codable, Sendable, Equatable {
    public static let maxEntries = 50
    public static let maxAge: TimeInterval = 14 * 86_400

    /// Newest first.
    public private(set) var moments: [SlowMoment] = []
    private var wasSlow = false

    public init() {}

    /// The flag is not saved, so a slowdown right after launch is always recorded.
    private enum CodingKeys: String, CodingKey {
        case moments
    }

    /// Adds a moment only when health turns bad, so one long slowdown is one entry.
    public mutating func observe(_ health: HealthSnapshot, now: Date) {
        let slow = health.verdict != .ok
        defer { wasSlow = slow }

        guard slow, !wasSlow else {
            return
        }

        let memory = health.topMem.prefix(2).map { "\($0.shortName) \($0.rssText)" }
        let cpu = health.topCPU.prefix(1).filter { $0.cpu >= 50 }.map {
            "\($0.shortName) \(Int($0.cpu))% CPU"
        }
        moments.insert(
            SlowMoment(
                date: now, isCritical: health.verdict == .critical, culprits: memory + cpu),
            at: 0)
        trim(now: now)
    }

    public mutating func clear() {
        moments = []
    }

    private mutating func trim(now: Date) {
        moments = Array(
            moments.filter { now.timeIntervalSince($0.date) <= Self.maxAge }
                .prefix(Self.maxEntries))
    }
}
