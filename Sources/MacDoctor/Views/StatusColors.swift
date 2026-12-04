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
}
