import AppKit
import SwiftUI

/// The look the app uses, either following macOS or always light or dark.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    /// Nil makes every window follow macOS again.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// A drawn miniature of the app window in one look. Drawing it avoids shipping pictures, and
/// nothing on the user's Mac ends up in them.
private struct AppearanceThumbnail: View {
    let isDark: Bool

    private var window: Color { isDark ? Color(white: 0.13) : Color(white: 0.97) }
    private var sidebar: Color { isDark ? Color(white: 0.19) : Color(white: 0.90) }
    private var line: Color { isDark ? Color(white: 0.34) : Color(white: 0.78) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(Color.accentColor).frame(height: 5)
                ForEach(0..<4, id: \.self) { _ in
                    Capsule().fill(line).frame(height: 5)
                }
            }
            .padding(8)
            .frame(width: 38)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(sidebar)

            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(line).frame(width: 34, height: 6)
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3).fill(sidebar).frame(height: 9)
                }
            }
            .padding(8)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(window)
    }
}

/// A button that keeps its look while pressed, so a thumbnail does not dim under the pointer.
private struct SteadyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

/// The three looks as small pictures of the app, so the choice is seen before it is made.
struct AppearancePicker: View {
    @Binding var selection: Appearance

    @ViewBuilder private func thumbnail(_ appearance: Appearance) -> some View {
        switch appearance {
        case .light:
            AppearanceThumbnail(isDark: false)
        case .dark:
            AppearanceThumbnail(isDark: true)
        case .system:
            // Light on the left and dark on the right, as System Settings draws Auto.
            AppearanceThumbnail(isDark: true)
                .overlay {
                    AppearanceThumbnail(isDark: false)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: 55)
                        }
                }
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Appearance.allCases) { appearance in
                Button {
                    selection = appearance
                } label: {
                    VStack(spacing: 6) {
                        thumbnail(appearance)
                            .frame(width: 110, height: 76, alignment: .topLeading)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        selection == appearance
                                            ? Color.accentColor : Color.secondary.opacity(0.3),
                                        lineWidth: selection == appearance ? 3 : 1)
                            }
                        Text(appearance.rawValue)
                            .font(.callout)
                    }
                }
                .buttonStyle(SteadyButtonStyle())
                .accessibilityLabel(appearance.rawValue)
                .accessibilityAddTraits(selection == appearance ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct AppAppearance: ViewModifier {
    @AppStorage("appearance") private var appearance = Appearance.system

    func body(content: Content) -> some View {
        // The app-wide setting is used because going back to the system look through
        // `preferredColorScheme(nil)` leaves some views on the old look until they are redrawn.
        content.onChange(of: appearance, initial: true) {
            NSApp.appearance = appearance.nsAppearance
        }
    }
}

extension View {
    /// Keeps every window and the menu bar popover on the same chosen appearance.
    func appAppearance() -> some View {
        modifier(AppAppearance())
    }
}

#Preview {
    @Previewable @State var appearance = Appearance.dark
    AppearancePicker(selection: $appearance)
}
