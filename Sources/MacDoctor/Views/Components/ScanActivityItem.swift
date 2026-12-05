import SwiftUI

/// A permanent toolbar item that shows a spinner only while scanning, so the toolbar keeps one
/// height on every page and does not jump.
struct ScanActivityItem: ToolbarContent {
    let isActive: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            ProgressView()
                .controlSize(.small)
                .frame(width: 20, height: 20)
                .opacity(isActive ? 1 : 0)
                .accessibilityHidden(!isActive)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
