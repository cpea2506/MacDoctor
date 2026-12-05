import AppKit
import MacDoctorCore

/// The way files are removed so they can always be put back.
enum Trash {
    /// Returns a failure as text so callers can show it without handling errors. What moved is
    /// written to the history, with where each item went so it can be put back.
    @MainActor
    static func recycle(_ paths: [String], page: String, bytes: Int64 = 0) async -> String? {
        if let refusal = paths.lazy.compactMap({ DeletionGuard.rejection(for: $0) }).first {
            Log.trash.error("Refused to move to the Trash: \(refusal, privacy: .public)")

            return refusal
        }

        let (moved, error): ([URL: URL], Error?) = await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle(paths.map { URL(fileURLWithPath: $0) }) { moved, error in
                continuation.resume(returning: (moved, error))
            }
        }

        if !moved.isEmpty {
            HistoryStore.shared.record(
                page: page, kind: .trash, count: moved.count, bytes: bytes,
                names: moved.keys.map(\.lastPathComponent).sorted(),
                moves: moved.map { .init(original: $0.path, trashed: $1.path) })
        }

        if let error {
            Log.trash.error(
                "Could not move to the Trash: \(error.localizedDescription, privacy: .public)")
        }

        return error?.localizedDescription
    }
}
