import SwiftUI

/// A status in words: a tinted symbol and primary-coloured text. Colour never carries the meaning
/// alone, and the words keep full contrast (orange text on white is only about 2:1, and Apple asks
/// for 4.5:1).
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
