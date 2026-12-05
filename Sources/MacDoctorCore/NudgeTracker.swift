import Foundation

public struct Nudge: Sendable, Equatable {
    public let id: String
    public let title: String
    public let body: String
}

/// Decides when the Mac has been struggling long enough to be worth a notification. A spike is
/// ignored: the trouble must last `sustainedFor` seconds, and each kind stays quiet for
/// `cooldown` seconds after it fires.
public struct NudgeTracker: Sendable {
    public var sustainedFor: TimeInterval = 120
    public var cooldown: TimeInterval = 1_800
    public var cpuThreshold = 90.0

    private var criticalSince: Date?
    private var hogSince: [Int: Date] = [:]
    private var lastSent: [String: Date] = [:]

    public init() {}

    public mutating func evaluate(_ health: HealthSnapshot, now: Date) -> [Nudge] {
        var nudges: [Nudge] = []

        if health.pressure == .critical {
            criticalSince = criticalSince ?? now
        }
        else {
            criticalSince = nil
        }
        if let since = criticalSince, now.timeIntervalSince(since) >= sustainedFor {
            let biggest =
                health.topMem.first.map { " \($0.shortName) uses the most." } ?? ""
            nudges.append(
                Nudge(
                    id: "pressure",
                    title: "Your Mac is short of memory",
                    body:
                        "Memory has been critically short for a couple of minutes.\(biggest)"
                )
            )
        }

        let hogs = health.topCPU.filter { $0.cpu > cpuThreshold }
        hogSince = hogSince.filter { pid, _ in hogs.contains { $0.id == pid } }
        for hog in hogs {
            let since = hogSince[hog.id] ?? now
            hogSince[hog.id] = since
            if now.timeIntervalSince(since) >= sustainedFor {
                let note = ProcessNotes.note(for: hog.name).map { " \($0)" } ?? ""
                nudges.append(
                    Nudge(
                        id: "cpu-\(hog.id)",
                        title: "\(hog.shortName) is using a lot of CPU",
                        body: "It has been busy for a couple of minutes.\(note)"
                    )
                )
            }
        }

        return nudges.filter { nudge in
            if let last = lastSent[nudge.id], now.timeIntervalSince(last) < cooldown {
                return false
            }
            lastSent[nudge.id] = now
            return true
        }
    }
}
