import SwiftUI

/// The toolbar's progress indicator for a page that is scanning. The item is always there and only
/// its spinner shows and hides, so the toolbar keeps one height on every page and does not jump
/// when a scan starts or ends. A page with no toolbar item at all gets a shorter title bar.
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
