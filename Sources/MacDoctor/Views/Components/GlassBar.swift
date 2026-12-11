import MacDoctorCore
import SwiftUI

extension View {
    /// Sets a control bar on glass below the content, since it holds only controls.
    func glassBar() -> some View {
        padding(.horizontal, WindowLayout.cardPadding)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: WindowLayout.cardRadius))
            .padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, WindowLayout.gap)
    }
}

extension View {
    /// Reserves red for removals that cannot be undone, since a Trash move can be put back.
    func removalStyle(_ kind: RemovalKind) -> some View {
        buttonStyle(.glassProminent)
            .tint(kind == .trash ? nil : .red)
            .controlSize(.large)
    }
}
