import SwiftUI

/// The left side of every action bar: what the page holds, then one line saying what to do next.
/// After an action, its result takes the place of the instruction until the selection changes.
struct BarSummary: View {
    let title: String
    let hint: String
    var result: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(result ?? hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
