import Foundation
import MacDoctorCore
import Observation

/// The paths the user asked never to be offered again, kept on this Mac.
@Observable
@MainActor
final class IgnoreStore {
    static let shared = IgnoreStore()

    private(set) var list = IgnoreList.load()

    func contains(_ path: String) -> Bool {
        list.contains(path)
    }

    func add(_ paths: [String]) {
        for path in paths {
            list.add(path)
        }

        list.save()
    }

    func remove(_ path: String) {
        list.remove(path)
        list.save()
    }
}

extension IgnoreList {
    private static var fileURL: URL {
        URL.applicationSupportDirectory.appending(path: "MacDoctor/ignored.json")
    }

    static func load() -> IgnoreList {
        (try? JSONDecoder().decode(IgnoreList.self, from: Data(contentsOf: fileURL)))
            ?? IgnoreList()
    }

    func save() {
        try? FileManager.default.createDirectory(
            at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.fileURL, options: .atomic)
    }
}
