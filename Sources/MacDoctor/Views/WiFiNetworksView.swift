import MacDoctorCore
import SwiftUI

/// Every Wi-Fi network this Mac remembers. There are no last-used dates to go by, so you choose by
/// name; the network you are connected to is never removed.
struct WiFiNetworksView: View {
    let model: SystemModel
    @State private var selection: Set<String> = []
    @State private var confirmRemoval = false

    /// What a remove would act on: the selection without the connected network.
    private var removable: Set<String> {
        selection.subtracting([model.wifiConnected].compactMap { $0 })
    }

    private var wording: RemovalWording {
        RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: removable.count, singular: "network", plural: "networks"))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !model.wifiLoaded {
                ProgressView("Reading saved networks…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.wifiDevice == nil {
                ContentUnavailableView("No Wi-Fi on this Mac", systemImage: "wifi.slash")
            } else {
                table
                bar
            }
        }
        .navigationTitle("Wi-Fi Networks")
        .task { await model.loadWiFi() }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Reload Networks",
                scan: model.isLoadingWiFi ? nil : { Task { await model.loadWiFi() } },
                destructiveTitle: removable.isEmpty ? "Remove Networks…" : wording.button,
                destructive: removable.isEmpty ? nil : { confirmRemoval = true })
        )
        .confirmationDialog(
            wording.dialogTitle, isPresented: $confirmRemoval, titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                let names = removable
                selection = []
                Task { await model.removeWiFi(names) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                wording.message(
                    "macOS asks for your administrator password. If you use iCloud Keychain, a removed network can come back from another device."
                ))
        }
    }

    private struct Row: Identifiable {
        let name: String
        var id: String { name }
    }

    private var rows: [Row] {
        model.wifiNetworks.map(Row.init)
    }

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn("Network") { row in
                Label(row.name, systemImage: "wifi").lineLimit(1)
            }
            TableColumn("Status") { row in
                Text(row.name == model.wifiConnected ? "Connected now" : "Saved")
                    .foregroundStyle(row.name == model.wifiConnected ? .green : .secondary)
            }
            .width(120)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .overlay {
            if model.wifiNetworks.isEmpty {
                ContentUnavailableView("No saved networks", systemImage: "wifi")
            }
        }
        .contextMenu(forSelectionType: String.self) { _ in
            ShowInFinderButton(path: nil)
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            Text("\(model.wifiNetworks.count) saved networks")
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(
                model.wifiMessage
                    ?? "Select networks you no longer use, or press ⌘A for all of them."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer()
            Button(removable.isEmpty ? "Remove Networks…" : wording.button) {
                confirmRemoval = true
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .disabled(removable.isEmpty)
        }
        .glassBar()
    }
}
