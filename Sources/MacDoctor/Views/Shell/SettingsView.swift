import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var store: HealthStore
    let update: UpdateStore
    @AppStorage("checkForUpdates") private var checkForUpdates = true
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @AppStorage("hideDockIcon") private var hideDockIcon = false
    @AppStorage("nudges") private var nudges = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Appearance") {
                AppearancePicker(selection: $appearance)
            }
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $checkForUpdates)
                LabeledContent {
                    HStack {
                        if case .available(let release) = update.state {
                            Button("Install") { Task { await update.install(release) } }
                        }

                        Button("Check Now") {
                            Task { await update.check(userInitiated: false) }
                        }
                        .disabled(update.state == .checking || update.state == .installing)
                    }
                } label: {
                    updateStatus
                }
            }
            Section("Menu bar") {
                Toggle("Show MacDoctor in the menu bar", isOn: $showInMenuBar)
                    .onChange(of: showInMenuBar) { AppDelegate.updateDockIcon() }
                Toggle("Hide MacDoctor from the Dock", isOn: $hideDockIcon)
                    .disabled(!showInMenuBar)
                    .onChange(of: hideDockIcon) { AppDelegate.updateDockIcon() }
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                            loginError = error.localizedDescription
                        }
                    }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Monitoring") {
                Picker("Refresh every", selection: $store.refreshInterval) {
                    ForEach([1.0, 2.0, 3.0, 5.0], id: \.self) {
                        Text(
                            Duration.seconds($0), format: .units(allowed: [.seconds], width: .wide)
                        ).tag($0)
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

    @ViewBuilder private var updateStatus: some View {
        switch update.state {
        case .idle:
            Text("Version \(update.currentVersion)")
        case .checking:
            ProgressView().controlSize(.small)
        case .upToDate:
            Text("Up to date (\(update.currentVersion))")
        case .available(let release):
            Text("\(release.version) is available")
        case .installing:
            ProgressView().controlSize(.small)
        case .failed(let reason):
            Text(reason).foregroundStyle(.secondary)
        }
    }
}

#Preview("Settings") {
    SettingsView(store: HealthStore(), update: UpdateStore())
}
