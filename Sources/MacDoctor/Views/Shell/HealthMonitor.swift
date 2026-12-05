import AppKit
import SwiftUI

/// Tells the model whether the Health screen is on screen, so sampling can speed up or slow down.
/// It owns `scenePhase` on purpose: reading it in the main window view re-rendered the whole
/// sidebar on every focus change, which made the icons blink.
struct HealthMonitor: View {
    let model: SystemModel
    let isHealthSelected: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .task(id: isHealthSelected && scenePhase != .background) {
                model.health.healthVisible = isHealthSelected && scenePhase != .background
                if model.health.healthVisible {
                    model.privacy.checkFullDiskAccess()
                }
            }
            .onDisappear { model.health.healthVisible = false }
            // Re-check after the user comes back from System Settings.
            .onReceive(
                NotificationCenter.default.publisher(
                    for: NSApplication.didBecomeActiveNotification
                )
            ) { _ in
                model.privacy.checkFullDiskAccess()
                model.disk.refreshStorage()
            }
    }
}
