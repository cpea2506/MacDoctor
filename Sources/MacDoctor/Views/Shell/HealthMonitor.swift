import AppKit
import SwiftUI

/// The view that tells the model whether Health is on screen so sampling can adapt. It owns
/// `scenePhase` because reading it in the main window re-rendered the sidebar and blinked icons.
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
            // The user may have changed access while away.
            .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            ) { _ in
                model.privacy.checkFullDiskAccess()
                model.disk.refreshStorage()
            }
    }
}
