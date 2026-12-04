import MacDoctorCore
import SwiftUI

/// Network services and the apps that own them. A VPN service whose app is gone can be removed;
/// real hardware (Wi-Fi, Ethernet, Thunderbolt) and services of installed apps never can.
struct NetworkServicesView: View {
    let model: SystemModel
    @State private var selection: Set<String> = []
    @State private var confirmRemoval = false

    private var removable: Set<String> {
        selection.intersection(model.staleNetworkServices)
    }

    private var wording: RemovalWording {
        RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: removable.count, singular: "service", plural: "services"))
    }

    private func status(_ service: NetworkService) -> (text: String, color: Color) {
        if model.staleNetworkServices.contains(service.name) {
            return ("App not found", .orange)
        }
        return service.ownerBundleID == nil
            ? ("Built-in", .secondary) : ("App installed", .secondary)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !model.networkLoaded {
                ProgressView("Reading network services…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Network Services")
        .task { await model.loadNetworkServices() }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Reload Services",
                scan: model.isLoadingNetwork ? nil : { Task { await model.loadNetworkServices() } },
                destructiveTitle: removable.isEmpty ? "Remove Services…" : wording.button,
                destructive: removable.isEmpty ? nil : { confirmRemoval = true })
        )
        .confirmationDialog(
            wording.dialogTitle, isPresented: $confirmRemoval, titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                let names = removable
                selection = []
                Task { await model.removeNetworkServices(names) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                wording.message(
                    "Their apps can no longer be found. macOS asks for your administrator password."
                ))
        }
    }

    private var table: some View {
        Table(model.networkServices, selection: $selection) {
            TableColumn("Service") { service in
                Label(
                    service.name,
                    systemImage: service.device.isEmpty
                        ? "network.badge.shield.half.filled" : "network"
                )
                .lineLimit(1)
            }
            TableColumn("Owner") { service in
                Text(service.ownerBundleID ?? service.hardwarePort)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            TableColumn("Status") { service in
                Text(status(service).text).foregroundStyle(status(service).color)
            }
            .width(120)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: String.self) { _ in
            ShowInFinderButton(path: nil)
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            Text(
                "\(model.networkServices.count) services · \(model.staleNetworkServices.count) not found"
            )
            .font(.callout.weight(.medium))
            .monospacedDigit()
            Text(model.networkMessage ?? "Only services whose app is gone can be removed.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button(removable.isEmpty ? "Remove Services…" : wording.button) {
                confirmRemoval = true
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .disabled(removable.isEmpty)
        }
        .glassBar()
    }
}
