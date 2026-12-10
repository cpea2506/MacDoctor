import SwiftUI

/// The fixed tile colours, richer than the adaptive system tints, that stay the same in light
/// and dark mode.
enum TileColor {
    static let blue = Color(red: 0.00, green: 0.48, blue: 1.00)
    static let cyan = Color(red: 0.20, green: 0.68, blue: 0.90)
    static let teal = Color(red: 0.19, green: 0.69, blue: 0.78)
    static let green = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let orange = Color(red: 1.00, green: 0.58, blue: 0.00)
    static let red = Color(red: 1.00, green: 0.23, blue: 0.19)
    static let pink = Color(red: 1.00, green: 0.18, blue: 0.33)
    static let purple = Color(red: 0.69, green: 0.32, blue: 0.87)
    static let indigo = Color(red: 0.35, green: 0.34, blue: 0.84)
    static let gray = Color(red: 0.56, green: 0.56, blue: 0.58)
}

/// A sidebar icon that shows a white symbol on a coloured rounded square. It is decoration for
/// assistive technology, since the text beside it carries the meaning.
struct SidebarIcon: View {
    let systemName: String
    let tint: Color
    @ScaledMetric(relativeTo: .caption2) private var glyphSize = 10.5

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: glyphSize, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(
                LinearGradient(
                    colors: [tint.mix(with: .white, by: 0.18), tint],
                    startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 5.5, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

extension MainScreen {
    var tint: Color {
        switch self {
        case .health: TileColor.red
        case .disk: TileColor.gray
        case .clean: TileColor.orange
        case .apps: TileColor.indigo
        case .leftovers: TileColor.purple
        case .startup: TileColor.green
        case .downloads: TileColor.cyan
        case .largeOld: TileColor.blue
        case .developerData: TileColor.teal
        case .tools: TileColor.indigo
        case .networkServices: TileColor.blue
        case .systemLeftovers: TileColor.gray
        case .maintenance: TileColor.orange
        case .overview: TileColor.pink
        }
    }
}
