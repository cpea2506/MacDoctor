import AppKit
import MacDoctorCore

/// Moving files to the Trash, from where they can be put back.
enum Trash {
    /// Returns the reason it failed, or nil when everything moved.
    static func recycle(_ paths: [String]) async -> String? {
        if let refusal = paths.lazy.compactMap({ DeletionGuard.rejection(for: $0) }).first
        {
            Log.trash.error("Refused to move to the Trash: \(refusal, privacy: .public)")
            return refusal
        }
        let error: Error? = await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle(paths.map { URL(fileURLWithPath: $0) }) {
                _,
                error in
                continuation.resume(returning: error)
            }
        }
        if let error {
            Log.trash.error(
                "Could not move to the Trash: \(error.localizedDescription, privacy: .public)"
            )
        }
        return error?.localizedDescription
    }
}
