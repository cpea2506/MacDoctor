import MacDoctorCore
import SwiftUI

extension View {
    /// Bars that hold a control float on a glass layer above the content, as the Liquid Glass
    /// guidelines ask for controls. Content itself (tables, cards) never uses glass.
    func glassBar() -> some View {
        padding(.horizontal, WindowLayout.cardPadding)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: WindowLayout.cardRadius))
            .padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, WindowLayout.gap)
    }

    /// A bar that only reports, with no control in it. Liquid Glass is for controls floating over
    /// content, so this one uses the standard bar material.
    func infoBar() -> some View {
        padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, WindowLayout.gap)
            .background(.bar)
    }
}

extension View {
    /// Striped table whose rows line up with the cards and bars above it. `Table` insets itself
    /// by about 10 pt, so the extra padding brings it to the shared page margin.
    func pageTable() -> some View {
        tableStyle(.inset(alternatesRowBackgrounds: true))
            .padding(.horizontal, WindowLayout.pageInset - 10)
    }
}

extension View {
    /// The main remove button of a bar. Red marks an action that cannot be undone; a move to the
    /// Trash can be put back, so it keeps the accent colour. Every bar uses the same size.
    func removalStyle(_ kind: RemovalKind) -> some View {
        buttonStyle(.glassProminent)
            .tint(kind == .trash ? nil : .red)
            .controlSize(.large)
    }
}
