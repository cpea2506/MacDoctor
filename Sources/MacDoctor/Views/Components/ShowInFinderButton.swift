import SwiftUI

/// A "Show in Finder" menu item that stays visible but faded when there is no file to show.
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
