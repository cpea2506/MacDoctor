import AppKit
import SwiftUI

/// The look the app uses, either following macOS or always light or dark.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    /// The name shown for each look, where the system one is called Auto.
    var title: String {
        self == .system ? "Auto" : rawValue
    }

    /// Nil makes every window follow macOS again.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// A drawn miniature of a window on a wallpaper, in one look.
/// Drawing it avoids shipping pictures, and nothing on the user's Mac ends up in them.
private struct AppearanceThumbnail: View {
    let isDark: Bool

    private var window: Color { isDark ? Color(white: 0.16) : Color(white: 0.98) }
    private var sidebar: Color { isDark ? Color(white: 0.24) : Color(white: 0.90) }
    private var line: Color { isDark ? Color(white: 0.42) : Color(white: 0.72) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: isDark
                    ? [
                        Color(red: 0.16, green: 0.20, blue: 0.40),
                        Color(red: 0.36, green: 0.22, blue: 0.46),
                    ]
                    : [
                        Color(red: 0.45, green: 0.66, blue: 0.95),
                        Color(red: 0.74, green: 0.60, blue: 0.92),
                    ],
                startPoint: .topLeading, endPoint: .bottomTrailing)

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { _ in
                            Circle().fill(line).frame(width: 3, height: 3)
                        }
                    }
                    Capsule().fill(Color.accentColor).frame(height: 3)
                    ForEach(0..<2, id: \.self) { _ in
                        Capsule().fill(line).frame(height: 3)
                    }
                }
                .padding(5)
                .frame(width: 26)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(sidebar)

                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(line).frame(width: 22, height: 3)
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2).fill(sidebar).frame(height: 6)
                    }
                }
                .padding(5)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .background(window)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .padding(.leading, 12)
            .padding(.top, 10)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        }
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
            // Light on the left and dark on the right for Auto.
            AppearanceThumbnail(isDark: true)
                .overlay {
                    AppearanceThumbnail(isDark: false)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: 42)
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
                            .frame(width: 84, height: 58, alignment: .topLeading)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        selection == appearance
                                            ? Color.accentColor : Color.secondary.opacity(0.3),
                                        lineWidth: selection == appearance ? 3 : 1)
                            }
                        Text(appearance.title)
                            .font(.callout)
                    }
                }
                .buttonStyle(SteadyButtonStyle())
                .accessibilityLabel(appearance.title)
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
