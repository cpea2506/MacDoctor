import MacDoctorCore
import SwiftUI

/// The page that lists network services and the apps that own them. Only a VPN service whose
/// app is gone can be removed, never real hardware or services of installed apps.
struct NetworkServicesView: View {
    let store: NetworkStore
    @State private var selection: Set<String> = []
    @State private var query = ""
    @State private var confirmRemoval = false

    private var entries: [NetworkService] {
        store.entries.matching(query) { [$0.name, $0.hardwarePort] }
    }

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
        .toolbar { ScanActivityItem(isActive: store.isLoading) }
        .searchable(text: $query, prompt: "Search services")
        .onChange(of: query) { selection.formIntersection(entries.map(\.id)) }
        .task { if !store.isLoaded { await store.load() } }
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
        Table(entries, selection: $selection) {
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
        .pageTable()
        .contextMenu(forSelectionType: String.self) { _ in
            ShowInFinderButton(path: nil)
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: "\(store.entries.count) services · \(store.stale.count) not found",
                hint:
                    "Select services marked not found, then remove them. Others cannot be removed.",
                result: store.message)
            Spacer()
            Button(removable.isEmpty ? "Remove Services…" : wording.button) {
                confirmRemoval = true
            }
            .removalStyle(.remove)
            .disabled(removable.isEmpty)
        }
        .glassBar()
    }
}

#Preview("Network Services") {
    let store = NetworkStore()
    store.entries = [
        NetworkService(name: "Wi-Fi", hardwarePort: "Wi-Fi", device: "en0", isDisabled: false),
        NetworkService(
            name: "Example VPN", hardwarePort: "com.example.vpn", device: "", isDisabled: false),
    ]
    store.stale = ["Example VPN"]
    store.isLoaded = true

    return NetworkServicesView(store: store)
}
