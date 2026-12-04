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

/// With the menu bar item on, closing the window must not quit the app.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: "showInMenuBar") as? Bool ?? true)
    }
}

@main
struct MacDoctorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @State private var model: SystemModel

    init() {
        // Running from Xcode has no app bundle, so ask for a Dock icon and focus explicitly.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
        let model = SystemModel()
        model.startMonitoring()
        Task { await model.loadPermissions() }
        _model = State(initialValue: model)
    }

    var body: some Scene {
        // One window, reopened from the menu bar by id instead of piling up copies.
        Window("MacDoctor", id: "main") {
            MainWindowView(model: model)
        }
        .commands { PageCommands() }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowLayout.size)

        MenuBarExtra(isInserted: $showInMenuBar) {
            MenuBarView(model: model)
        } label: {
            Image(systemName: model.health.verdict.menuBarSymbol)
                .accessibilityLabel("MacDoctor")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
