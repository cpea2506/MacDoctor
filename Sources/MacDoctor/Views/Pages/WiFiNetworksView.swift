import MacDoctorCore
import SwiftUI

/// Every Wi-Fi network this Mac remembers. There are no last-used dates to go by, so the user chooses
/// by name; the connected network is never removed.
struct WiFiNetworksView: View {
    let store: WiFiStore
    @State private var selection: Set<String> = []
    @State private var query = ""
    @State private var confirmRemoval = false

    /// What a remove would act on: the selection without the connected network.
    private var removable: Set<String> {
        selection.subtracting([store.connectedName].compactMap { $0 })
    }

    private var wording: RemovalWording {
        RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: removable.count, singular: "network", plural: "networks"))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !store.isLoaded {
                ProgressView("Reading saved networks…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.adapter == nil {
                ContentUnavailableView("No Wi-Fi on this Mac", systemImage: "wifi.slash")
            } else {
                table
                bar
            }
        }
        .navigationTitle("Wi-Fi Networks")
        .searchable(text: $query, prompt: "Search")
        .onChange(of: query) { selection.formIntersection(rows.map(\.id)) }
        .task { await store.load() }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Reload Networks",
                scan: store.isLoading ? nil : { Task { await store.load() } },
                destructiveTitle: removable.isEmpty ? "Remove Networks…" : wording.button,
                destructive: removable.isEmpty ? nil : { confirmRemoval = true })
        )
        .removalDialog(
            wording, isPresented: $confirmRemoval,
            details:
                "macOS asks for your administrator password. iCloud Keychain may bring a network back."
        ) {
            let names = removable
            selection = []
            Task { await store.remove(names) }
        }
    }

    private struct Row: Identifiable {
        let name: String
        var id: String { name }
    }

    private var rows: [Row] {
        store.saved.matching(query) { [$0] }.map(Row.init)
    }

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn("Network") { row in
                Label(row.name, systemImage: "wifi").lineLimit(1)
            }
            TableColumn("Status") { row in
                if row.name == store.connectedName {
                    StatusLabel("Connected now", symbol: "checkmark.circle.fill", tint: .green)
                } else {
                    Text("Saved").foregroundStyle(.secondary)
                }
            }
            .width(120)
        }
        .pageTable()
        .overlay {
            if store.saved.isEmpty {
                ContentUnavailableView("No saved networks", systemImage: "wifi")
            }
        }
        .contextMenu(forSelectionType: String.self) { _ in
            ShowInFinderButton(path: nil)
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: "\(store.saved.count) saved networks",
                hint:
                    "Select networks you no longer use, or press ⌘A for all of them, then remove them.",
                result: store.message)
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
