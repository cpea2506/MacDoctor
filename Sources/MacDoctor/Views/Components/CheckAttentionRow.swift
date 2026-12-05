import MacDoctorCore
import SwiftUI

/// A check that is not green, shown in the overview with its first step. Opens the full page.
struct CheckAttentionRow: View {
    let result: CheckResult
    let remedy: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                Image(systemName: result.status.symbol)
                    .font(.title3)
                    .foregroundStyle(result.status.color)
                VStack(alignment: .leading, spacing: 3) {
                    Text(result.title).font(.headline)
                    Text(result.summary).foregroundStyle(.secondary)
                    Text(remedy).font(.caption).foregroundStyle(.tertiary).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(WindowLayout.cardPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            .quaternary.opacity(0.4),
            in: RoundedRectangle(
                cornerRadius: WindowLayout.cardRadius,
                style: .continuous
            )
        )
    }
}
