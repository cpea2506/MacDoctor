import SwiftUI

/// The placeholder a page shows while it finds its first results. Only the slow Disk scan
/// waits for the user, so every other page has nothing to press.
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
