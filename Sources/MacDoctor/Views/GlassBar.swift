import SwiftUI

extension View {
    /// Status and action bars float on a glass layer above the content, as the Liquid Glass
    /// guidelines ask for controls. Content itself (tables, cards) never uses glass.
    func glassBar() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.horizontal, WindowLayout.pageInset)
            .padding(.vertical, 10)
    }
}
