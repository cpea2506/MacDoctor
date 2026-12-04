import MacDoctorCore
import SwiftUI

struct CheckSummaryRow: View {
    let result: CheckResult

    private var symbol: (name: String, color: Color) {
        switch result.status {
        case .ok:
            return ("checkmark.circle.fill", .green)
        case .warn:
            return ("exclamationmark.triangle.fill", .orange)
        case .critical:
            return ("xmark.octagon.fill", .red)
        case .skipped:
            return ("minus.circle", .secondary)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol.name)
                .foregroundStyle(symbol.color)
                .accessibilityLabel(String(describing: result.status))
            Label(result.title, systemImage: result.icon)
            Spacer()
            Text(result.summary)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    var body: some View {
        if result.details.isEmpty || result.status == .skipped {
            header
        } else {
            DisclosureGroup {
                Text(result.details)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                header
            }
        }
    }
}
