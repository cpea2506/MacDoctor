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

/// The message a table shows in place of its rows, since a search can empty it too.
struct EmptyRows: View {
    let query: String
    let title: String
    var systemImage = "checkmark.seal"

    /// Fills the height a table would, so the bar below it stays pinned to the bottom.
    var body: some View {
        Group {
            if query.isEmpty {
                ContentUnavailableView(title, systemImage: systemImage)
            } else {
                ContentUnavailableView.search(text: query)
            }
        }
        .frame(maxHeight: .infinity)
    }
}
