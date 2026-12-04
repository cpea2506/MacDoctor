import SwiftUI

/// "Show in Finder" for a context menu. With no file to show it stays visible but faded, which
/// says enough on its own.
struct ShowInFinderButton: View {
    let path: String?

    private var existing: String? {
        path.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
    }

    var body: some View {
        Button("Show in Finder") {
            if let existing { revealInFinder(existing) }
        }
        .disabled(existing == nil)
    }
}
