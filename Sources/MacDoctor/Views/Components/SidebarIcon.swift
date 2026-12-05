import SwiftUI

/// A sidebar icon in the System Settings style: a white symbol on a coloured rounded square. The
/// text beside it carries the meaning, so the icon is decoration for VoiceOver.
struct SidebarIcon: View {
    let systemName: String
    let tint: Color

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(
                tint.gradient, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

extension MainScreen {
    var tint: Color {
        switch self {
        case .health: .red
        case .disk: .blue
        case .clean: .teal
        case .apps: .indigo
        case .leftovers: .brown
        case .startup: .green
        case .wifi: .cyan
        case .downloads: .blue
        case .developerData: .orange
        case .networkServices: .purple
        case .systemLeftovers: .gray
        case .doctors: .pink
        }
    }
}
