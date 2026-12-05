import SwiftUI

/// Shown while a page finds its first results. Pages scan on their own when they open, so there
/// is nothing to press; only the Disk page, whose scan is slow, waits for the user.
struct ScanningView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
                .symbolEffect(.pulse)
        } description: {
            Text(message)
        } actions: {
            ProgressView()
                .controlSize(.small)
        }
    }
}
