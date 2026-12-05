import ServiceManagement
import SwiftUI

/// The standard Settings window (⌘,).
struct SettingsView: View {
    @Bindable var store: HealthStore
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @AppStorage("nudges") private var nudges = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Menu bar") {
                Toggle("Show MacDoctor in the menu bar", isOn: $showInMenuBar)
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            }
                            else {
                                try SMAppService.mainApp.unregister()
                            }
                        }
                        catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
            Section("Monitoring") {
                Picker("Refresh every", selection: $store.refreshInterval) {
                    ForEach([1.0, 2.0, 3.0, 5.0], id: \.self) {
                        Text("\(Int($0)) seconds").tag($0)
                    }
                }
                Toggle("Tell me when my Mac is struggling", isOn: $nudges)
                    .onChange(of: nudges) { _, enabled in
                        if enabled {
                            NudgeDelivery.requestPermission()
                        }
                    }
                Text(
                    "A notification appears only after memory is critical or one app is busy for two minutes."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .appAppearance()
    }
}
