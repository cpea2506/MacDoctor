import SwiftUI

/// Shown instead of an empty table until the person explicitly runs a scan.
struct ScanPromptView: View {
    let icon: String
    let title: String
    let message: String
    let isScanning: Bool
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
                .symbolEffect(.pulse, isActive: isScanning)
        } description: {
            Text(message)
        } actions: {
            if isScanning {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }
}
