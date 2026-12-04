import SwiftUI

/// One true cause of slowness in the menu bar, such as heat or a nearly full disk.
struct MenuBarWarningRow: View {
    let text: String

    var body: some View {
        StatusLabel(text, symbol: "exclamationmark.circle", tint: .orange)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
    }
}
