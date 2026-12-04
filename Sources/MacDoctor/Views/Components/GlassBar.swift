import SwiftUI

extension View {
    /// Bars that hold a control float on a glass layer above the content, as the Liquid Glass
    /// guidelines ask for controls. Content itself (tables, cards) never uses glass.
    func glassBar() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, 10)
    }

    /// A bar that only reports, with no control in it. Liquid Glass is for controls floating over
    /// content, so this one uses the standard bar material.
    func infoBar() -> some View {
        padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, 10)
            .background(.bar)
    }
}
