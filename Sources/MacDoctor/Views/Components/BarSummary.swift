import SwiftUI

/// The left side of every action bar. After an action its result replaces the instruction
/// until the selection changes.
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
