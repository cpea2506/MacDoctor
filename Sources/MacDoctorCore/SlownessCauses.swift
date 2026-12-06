import Foundation

/// A reason the Mac may feel slow, with how sure we are and where the user can act on it.
public struct SlowCause: Equatable, Sendable, Identifiable {
    /// How likely the cause is to be what the user feels. A normal background job is low.
    public enum Confidence: Int, Comparable, Sendable {
        case low
        case medium
        case high

        public static func < (lhs: Confidence, rhs: Confidence) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// The page that helps with the cause, or none when waiting or restarting is the fix.
    public enum Target: Equatable, Sendable {
        case diskSpace
        case memory
        case startup
        case none
    }

    public let id: String
    public let title: String
    public let detail: String
    public let confidence: Confidence
    public let target: Target

    public init(
        id: String, title: String, detail: String, confidence: Confidence, target: Target
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.confidence = confidence
        self.target = target
    }
}

/// What the ranking needs to know, gathered by the app from health samples and startup items.
public struct SlownessInputs: Sendable {
    public var health: HealthSnapshot
    /// The login items running right now, with the memory and CPU each one uses.
    public var loginItemLoad: [ProcessSample]

    public init(health: HealthSnapshot, loginItemLoad: [ProcessSample] = []) {
        self.health = health
        self.loginItemLoad = loginItemLoad
    }
}

/// The ranking of what may slow the Mac, in the order Apple's own advice checks them, so the user
/// fixes the likeliest cause first and is not alarmed by normal background work.
public enum SlownessCauses {
    private static let heavyLoginItemKB = 400 * 1024
    private static let heavyLoginItemCPU = 25.0
    private static let busyCPU = 80.0
    private static let indexerCPU = 30.0

    /// Names of system jobs that stay busy for hours after an update or a photo import, then stop.
    private static let normalJobs = [
        "mds", "mds_stores", "mdworker", "corespotlightd", "mediaanalysisd", "photoanalysisd",
        "backupd", "cloudd", "bird", "softwareupdated", "trustd",
    ]

    /// Returns the causes with the surest first. Equally sure causes keep Apple's order, so the
    /// result is empty only when nothing found is worth the user's attention.
    public static func rank(_ inputs: SlownessInputs) -> [SlowCause] {
        let causes =
            [
                lowDiskSpace(inputs.health),
                memory(inputs.health),
                thermal(inputs.health),
                lowPowerMode(inputs.health),
                busyApp(inputs.health),
                heavyLoginItem(inputs.loginItemLoad),
                backgroundWork(inputs.health),
                longUptime(inputs.health),
            ]
            .compactMap { $0 }

        return causes.enumerated()
            .sorted { ($1.element.confidence, $0.offset) < ($0.element.confidence, $1.offset) }
            .map(\.element)
    }

    private static func lowDiskSpace(_ health: HealthSnapshot) -> SlowCause? {
        guard let free = health.diskFreeFraction, free < 0.15 else {
            return nil
        }

        let percent = Int((free * 100).rounded())

        return SlowCause(
            id: "disk-space",
            title: "The disk is nearly full",
            detail: "Only \(percent)% is free, and macOS needs room for swap and caches.",
            confidence: free < 0.10 ? .high : .medium,
            target: .diskSpace
        )
    }

    private static func memory(_ health: HealthSnapshot) -> SlowCause? {
        guard health.pressure != .normal else {
            return nil
        }

        let advice =
            health.suggestion.map { "Closing \($0) would help most." }
            ?? "Close apps that are not in use."
        let critical = health.pressure == .critical

        return SlowCause(
            id: "memory",
            title: "Memory is short",
            detail: (critical ? "The disk is paging hard. " : "macOS is compressing memory. ")
                + advice,
            confidence: critical ? .high : .medium,
            target: .memory
        )
    }

    private static func thermal(_ health: HealthSnapshot) -> SlowCause? {
        guard let message = health.thermal.message else {
            return nil
        }

        let hot = health.thermal == .serious || health.thermal == .critical

        return SlowCause(
            id: "thermal",
            title: hot ? "The Mac is hot" : "The Mac is warming up",
            detail: hot
                ? "\(message). Cooler air or a lighter workload brings the speed back."
                : "macOS may slow the processor a little. It passes as the Mac cools.",
            confidence: hot ? .high : .low,
            target: .none
        )
    }

    private static func lowPowerMode(_ health: HealthSnapshot) -> SlowCause? {
        guard health.lowPowerMode else {
            return nil
        }

        return SlowCause(
            id: "low-power",
            title: "Low Power Mode is on",
            detail: "It trades speed for battery life.",
            confidence: .medium,
            target: .none
        )
    }

    private static func busyApp(_ health: HealthSnapshot) -> SlowCause? {
        guard let top = health.topCPU.first(where: { !isNormalJob($0.shortName) }),
            top.cpu >= busyCPU
        else {
            return nil
        }

        return SlowCause(
            id: "busy-app",
            title: "\(top.shortName) is busy",
            detail: "It uses \(Int(top.cpu))% of a processor core.",
            confidence: .medium,
            target: .memory
        )
    }

    private static func heavyLoginItem(_ load: [ProcessSample]) -> SlowCause? {
        guard
            let heavy =
                load
                .filter({ $0.rssKB >= heavyLoginItemKB || $0.cpu >= heavyLoginItemCPU })
                .max(by: { $0.rssKB < $1.rssKB })
        else {
            return nil
        }

        return SlowCause(
            id: "login-item",
            title: "\(heavy.shortName) starts at login",
            detail: "It uses \(heavy.rssText). Turn it off in Startup if it is not needed.",
            confidence: .medium,
            target: .startup
        )
    }

    private static func backgroundWork(_ health: HealthSnapshot) -> SlowCause? {
        guard
            let job = health.topCPU.first(where: {
                isNormalJob($0.shortName) && $0.cpu >= indexerCPU
            }),
            let note = ProcessNotes.note(for: job.shortName)
        else {
            return nil
        }

        return SlowCause(
            id: "background-work",
            title: "Background work is running",
            detail: note,
            confidence: .low,
            target: .none
        )
    }

    private static func longUptime(_ health: HealthSnapshot) -> SlowCause? {
        guard health.restartSuggested, let uptime = health.uptimeSummary else {
            return nil
        }

        return SlowCause(
            id: "uptime",
            title: "The Mac has not restarted in a while",
            detail: "\(uptime). A restart frees memory that apps never gave back.",
            confidence: .low,
            target: .none
        )
    }

    private static func isNormalJob(_ name: String) -> Bool {
        normalJobs.contains(name)
    }
}
