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
    /// Why the scan found nothing, when it could not run, so that is never shown as a clean result.
    var failure: String?
    var retry: (() -> Void)?

    var body: some View {
        Group {
            if let failure {
                ContentUnavailableView {
                    Label("Could not scan", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    if let retry {
                        Button("Try Again", action: retry)
                    }
                }
            } else if query.isEmpty {
                ContentUnavailableView(title, systemImage: systemImage)
            } else {
                ContentUnavailableView.search(text: query)
            }
        }
        .frame(maxHeight: .infinity)
    }
}
