import AppKit
import SwiftUI

/// Polls health while the Health screen is showing. It owns `scenePhase` on purpose: reading it in
/// ContentView re-rendered the whole sidebar on every focus change, which made the icons blink.
struct HealthMonitor: View {
    let model: SystemModel
    let isHealthSelected: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .task(id: isHealthSelected && scenePhase != .background) {
                guard isHealthSelected && scenePhase != .background else {
                    return
                }
                model.checkFullDiskAccess()
                while !Task.isCancelled {
                    await model.refreshHealth()
                    try? await Task.sleep(for: .seconds(model.refreshInterval))
                }
            }
            // Re-check after the user comes back from System Settings.
            .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            ) { _ in
                model.checkFullDiskAccess()
            }
    }
}
