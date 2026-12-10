import AppKit
import SwiftUI

enum WindowLayout {
    static let size = CGSize(width: 1120, height: 820)
    static let pageInset: CGFloat = 24
    static let cardPadding: CGFloat = 16
    static let gap: CGFloat = 12
    static let cardRadius: CGFloat = 16
    static let minSize = CGSize(width: 960, height: 560)
}

/// The delegate that keeps the app running when the window closes while the menu bar item is on.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: "showInMenuBar") as? Bool ?? true)
    }

    /// Hides the Dock icon only while the menu bar item is on, since it is the way back in.
    @MainActor static func updateDockIcon() {
        let defaults = UserDefaults.standard
        let hidden =
            defaults.bool(forKey: "hideDockIcon")
            && (defaults.object(forKey: "showInMenuBar") as? Bool ?? true)

        NSApplication.shared.setActivationPolicy(hidden ? .accessory : .regular)
        NSApplication.shared.activate()
    }
}

/// The menu item opens the window first because the answer is shown in an alert there.
private struct UpdateCommand: Commands {
    let update: UpdateStore
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") {
                openWindow(id: "main")
                Task { await update.check(userInitiated: true) }
            }
        }
    }
}

@main
struct MacDoctorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @State private var model: SystemModel

    init() {
        // Running from Xcode has no app bundle, so ask for the Dock icon and focus explicitly.
        AppDelegate.updateDockIcon()
        let model = SystemModel()
        model.health.startMonitoring()
        Task { await model.update.checkAutomaticallyIfDue() }
        Task { await model.privacy.load() }
        _model = State(initialValue: model)
    }

    var body: some Scene {
        // One window, reopened from the menu bar by id instead of piling up copies.
        Window("MacDoctor", id: "main") {
            MainWindowView(model: model)
                .appAppearance()
        }
        .commands {
            PageCommands()
            UpdateCommand(update: model.update)
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowLayout.size)

        MenuBarExtra(isInserted: $showInMenuBar) {
            MenuBarView(model: model)
                .appAppearance()
        } label: {
            Image(systemName: model.health.snapshot.verdict.menuBarSymbol)
                .accessibilityLabel("MacDoctor, \(model.health.snapshot.verdict.menuBarTitle)")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: model.health, update: model.update)
        }
    }
}
