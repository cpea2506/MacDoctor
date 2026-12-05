import Foundation

/// The places the user asked never to see again. Ignoring a folder hides everything inside it.
public struct IgnoreList: Codable, Sendable, Equatable {
    /// Sorted, so the list in Settings does not reshuffle.
    public private(set) var paths: [String] = []

    public init() {}

    public mutating func add(_ path: String) {
        let normal = DeletionGuard.effectivePath(path)

        if !paths.contains(normal) {
            paths = (paths + [normal]).sorted()
        }
    }

    public mutating func remove(_ path: String) {
        paths.removeAll { $0 == path }
    }

    public func contains(_ path: String) -> Bool {
        let normal = DeletionGuard.effectivePath(path)

        return paths.contains { normal == $0 || normal.hasPrefix($0 + "/") }
    }
}
