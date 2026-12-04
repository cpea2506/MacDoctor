import SwiftUI

/// One true cause of slowness in the menu bar, such as heat or a nearly full disk.
struct MenuBarWarningRow: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(.callout)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}
