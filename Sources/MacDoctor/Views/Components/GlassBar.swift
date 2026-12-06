import MacDoctorCore
import SwiftUI

extension View {
    /// Floats a control bar on glass above the content, because content itself never uses glass.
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
