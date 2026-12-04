import AppKit
import SwiftUI

/// Default and minimum window sizes; the window is user-resizable.
enum WindowLayout {
    static let size = CGSize(width: 1080, height: 740)
    /// Side margin shared by every page, and the vertical padding of footer bars.
    static let pageInset: CGFloat = 24
    static let barInset: CGFloat = 10
    static let minSize = CGSize(width: 860, height: 560)
}

@main
struct MacDoctorApp: App {
    init() {
        // Running from Xcode or `swift run` has no app bundle, so ask for a Dock icon and focus explicitly.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("MacDoctor") {
            MainWindowView()
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowLayout.size)
    }
}
