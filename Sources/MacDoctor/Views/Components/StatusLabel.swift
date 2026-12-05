import SwiftUI

/// A status in words, with a tinted symbol and primary-coloured text so colour never carries
/// the meaning alone and the text keeps full contrast.
struct StatusLabel: View {
    let text: String
    let symbol: String
    let tint: Color

    init(_ text: String, symbol: String, tint: Color) {
        self.text = text
        self.symbol = symbol
        self.tint = tint
    }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
    }
}
