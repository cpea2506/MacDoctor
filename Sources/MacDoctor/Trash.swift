import AppKit
import MacDoctorCore

/// The way files are removed so they can always be put back.
enum Trash {
    /// Returns a failure as text so callers can show it without handling errors.
    static func recycle(_ paths: [String]) async -> String? {
        if let refusal = paths.lazy.compactMap({ DeletionGuard.rejection(for: $0) }).first {
            Log.trash.error("Refused to move to the Trash: \(refusal, privacy: .public)")

            return refusal
        }

        let error: Error? = await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle(paths.map { URL(fileURLWithPath: $0) }) { _, error in
                continuation.resume(returning: error)
            }
        }

        if let error {
            Log.trash.error(
                "Could not move to the Trash: \(error.localizedDescription, privacy: .public)")
        }

        return error?.localizedDescription
    }
}
