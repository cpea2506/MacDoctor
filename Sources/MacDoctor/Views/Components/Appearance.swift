import SwiftUI

/// Which look the app uses: follow macOS, or always light or dark. Chosen in Settings.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private struct AppAppearance: ViewModifier {
    @AppStorage("appearance") private var appearance = Appearance.system

    func body(content: Content) -> some View {
        content.preferredColorScheme(appearance.colorScheme)
    }
}

extension View {
    /// Applies the appearance chosen in Settings. Every window and the menu bar popover use it.
    func appAppearance() -> some View {
        modifier(AppAppearance())
    }
}
