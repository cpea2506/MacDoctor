import Foundation

/// A simulator system image that Xcode downloaded, often several gigabytes.
public struct SimulatorRuntime: Identifiable, Sendable, Equatable {
    public let id: String
    public let platform: String
    public let version: String
    public let bytes: Int64
    public let lastUsed: Date?

    public init(id: String, platform: String, version: String, bytes: Int64, lastUsed: Date?) {
        self.id = id
        self.platform = platform
        self.version = version
        self.bytes = bytes
        self.lastUsed = lastUsed
    }

    public var name: String {
        "\(platform) \(version)"
    }
}

/// The rules for which simulator runtimes are worth offering for removal.
public enum SimulatorRuntimes {
    public static let unusedAfterDays = 90

    private static let platformNames = [
        "iphonesimulator": "iOS", "appletvsimulator": "tvOS", "watchsimulator": "watchOS",
        "xrsimulator": "visionOS",
    ]

    /// Reads `xcrun simctl runtime list -j`, keeping only runtimes that are ready and that
    /// `simctl` itself says can be deleted.
    public static func parse(json text: String) -> [SimulatorRuntime] {
        guard let data = text.data(using: .utf8),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]]
        else {
            return []
        }

        let formatter = ISO8601DateFormatter()

        return root.values.compactMap { entry in
            guard let id = entry["identifier"] as? String, UUID(uuidString: id) != nil,
                entry["deletable"] as? Bool == true, entry["state"] as? String == "Ready",
                let version = entry["version"] as? String,
                let size = entry["sizeBytes"] as? Int64
                    ?? (entry["sizeBytes"] as? Int).map(Int64.init)
            else {
                return nil
            }

            let platformID =
                (entry["platformIdentifier"] as? String)?.split(separator: ".").last.map(
                    String.init)
                ?? ""

            return SimulatorRuntime(
                id: id, platform: platformNames[platformID] ?? platformID, version: version,
                bytes: size,
                lastUsed: (entry["lastUsedAt"] as? String).flatMap(formatter.date(from:)))
        }
    }

    /// Keeps the newest runtime of each platform and any used lately, because those are the ones
    /// a project is likely to need. Biggest first.
    public static func unused(_ runtimes: [SimulatorRuntime], now: Date = Date())
        -> [SimulatorRuntime]
    {
        let newest = Dictionary(grouping: runtimes, by: \.platform).compactMapValues {
            $0.max { $0.version.compare($1.version, options: .numeric) == .orderedAscending }?.id
        }

        return runtimes.filter { runtime in
            guard newest[runtime.platform] != runtime.id else {
                return false
            }

            let recent =
                runtime.lastUsed.map {
                    now.timeIntervalSince($0) < Double(unusedAfterDays) * 86_400
                } ?? false

            return !recent
        }
        .sorted { $0.bytes > $1.bytes }
    }
}
