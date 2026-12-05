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

    /// Uses the standard bar material, because glass is for controls floating over content.
    func infoBar() -> some View {
        padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, WindowLayout.gap)
            .background(.bar)
    }
}

extension View {
    /// Aligns the table with the cards above it, because `Table` insets itself by about 10 pt.
    func pageTable() -> some View {
        tableStyle(.inset(alternatesRowBackgrounds: true))
            .padding(.horizontal, WindowLayout.pageInset - 10)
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
