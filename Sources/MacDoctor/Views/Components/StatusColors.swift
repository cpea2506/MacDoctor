import MacDoctorCore
import SwiftUI

extension Verdict {
    var color: Color {
        switch self {
        case .ok:
            return .green
        case .warn:
            return .orange
        case .critical:
            return .red
        }
    }
}

extension CheckStatus {
    var color: Color {
        switch self {
        case .ok:
            return .green
        case .warn:
            return .orange
        case .critical:
            return .red
        case .skipped:
            return .secondary
        }
    }

    var label: String {
        switch self {
        case .ok:
            return "Passed"
        case .warn:
            return "Needs attention"
        case .critical:
            return "Critical"
        case .skipped:
            return "Skipped"
        }
    }

    var symbol: String {
        switch self {
        case .ok:
            return "checkmark.circle.fill"
        case .warn:
            return "exclamationmark.triangle.fill"
        case .critical:
            return "xmark.octagon.fill"
        case .skipped:
            return "minus.circle"
        }
    }
}
