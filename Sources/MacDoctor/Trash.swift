import AppKit

/// Moving files to the Trash, from where they can be put back.
enum Trash {
    /// Returns the reason it failed, or nil when everything moved.
    static func recycle(_ paths: [String]) async -> String? {
        let error: Error? = await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle(paths.map { URL(fileURLWithPath: $0) }) { _, error in
                continuation.resume(returning: error)
            }
        }
        return error?.localizedDescription
    }
}
