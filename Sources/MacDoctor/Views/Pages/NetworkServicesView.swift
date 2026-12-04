import MacDoctorCore
import SwiftUI

/// Network services and the apps that own them. A VPN service whose app is gone can be removed;
/// real hardware (Wi-Fi, Ethernet, Thunderbolt) and services of installed apps never can.
struct NetworkServicesView: View {
    let store: NetworkStore
    @State private var selection: Set<String> = []
    @State private var confirmRemoval = false

    private var removable: Set<String> {
        selection.intersection(store.stale)
    }

    private var wording: RemovalWording {
        RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: removable.count, singular: "service", plural: "services"))
    }

    @ViewBuilder private func status(_ service: NetworkService) -> some View {
        if store.stale.contains(service.name) {
            StatusLabel("App not found", symbol: "questionmark.circle", tint: .orange)
        } else {
            Text(service.ownerBundleID == nil ? "Built-in" : "App installed")
                .foregroundStyle(.secondary)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !store.isLoaded {
                ProgressView("Reading network services…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Network Services")
        .task { await store.load() }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Reload Services",
                scan: store.isLoading ? nil : { Task { await store.load() } },
                destructiveTitle: removable.isEmpty ? "Remove Services…" : wording.button,
                destructive: removable.isEmpty ? nil : { confirmRemoval = true })
        )
        .removalDialog(
            wording, isPresented: $confirmRemoval,
            details: "Their apps are gone. macOS asks for your administrator password."
        ) {
            let names = removable
            selection = []
            Task { await store.remove(names) }
        }
    }

    private var table: some View {
        Table(store.entries, selection: $selection) {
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
                status(service)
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
                "\(store.entries.count) services · \(store.stale.count) not found"
            )
            .font(.callout.weight(.medium))
            .monospacedDigit()
            Text(store.message ?? "Only services whose app is gone can be removed.")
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
