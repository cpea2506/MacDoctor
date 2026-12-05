import ServiceManagement
import SwiftUI

/// The standard Settings window (⌘,).
struct SettingsView: View {
    @Bindable var store: HealthStore
    let update: UpdateStore
    @AppStorage("checkForUpdates") private var checkForUpdates = true
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @AppStorage("nudges") private var nudges = false
    @AppStorage("logSlowMoments") private var logSlowMoments = true
    @AppStorage("keepHistory") private var keepHistory = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $checkForUpdates)
                HStack {
                    updateStatus
                    Spacer()
                    if case .available(let release) = update.state {
                        Button("Download") { update.download(release) }
                    }

                    Button("Check Now") {
                        Task { await update.check(userInitiated: false) }
                    }
                    .disabled(update.state == .checking)
                }
            }
            Section("Menu bar") {
                Toggle("Show MacDoctor in the menu bar", isOn: $showInMenuBar)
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
                        }
                    }
            }
            Section("History") {
                Toggle("Keep a history of what MacDoctor removes", isOn: $keepHistory)
                Button("Clear History") { HistoryStore.shared.clear() }
                    .disabled(HistoryStore.shared.log.entries.isEmpty)
            }
            if !IgnoreStore.shared.list.paths.isEmpty {
                Section("Never suggested") {
                    ForEach(IgnoreStore.shared.list.paths, id: \.self) { path in
                        HStack {
                            Text(path).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button("Remove") { IgnoreStore.shared.remove(path) }
                        }
                    }
                    Text("A removed item shows up again after the next scan.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Monitoring") {
                Picker("Refresh every", selection: $store.refreshInterval) {
                    ForEach([1.0, 2.0, 3.0, 5.0], id: \.self) { Text("\(Int($0)) seconds").tag($0) }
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
                Toggle("Remember when my Mac was slow", isOn: $logSlowMoments)
                Button("Clear Slow Moments") { store.clearSlowMoments() }
                    .disabled(store.slowMoments.moments.isEmpty)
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
        case .failed(let reason):
            Text(reason).foregroundStyle(.secondary)
        }
    }
}
