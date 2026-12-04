import SwiftUI

/// "Show in Finder" for a context menu. When there is nothing to show, it stays visible but
/// disabled and says why in its own title, so the person is never left guessing.
struct ShowInFinderButton: View {
    let path: String?
    /// Why there is nothing to show, for example "login items are not files".
    let reason: String

    private var existing: String? {
        path.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
    }

    var body: some View {
        Button(existing == nil ? "Show in Finder (\(reason))" : "Show in Finder") {
            if let existing { revealInFinder(existing) }
        }
        .disabled(existing == nil)
    }
}
