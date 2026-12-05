import MacDoctorCore
import SwiftUI

private enum StartupFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case loginItems = "Login"
    case agents = "Agents"
    case system = "System"
    case missing = "Missing"

    var id: String { rawValue }

    func includes(_ item: StartupItem) -> Bool {
        switch self {
        case .all:
            return true
        case .loginItems:
            return item.scope == "Login Item"
        case .agents:
            return item.scope == "User Agent"
        case .system:
            return item.needsAdmin
        case .missing:
            return item.status == .missing
        }
    }
}

struct StartupView: View {
    let store: StartupStore
    @State private var filter: StartupFilter = .all
    @State private var selection: StartupItem.ID?
    @State private var query = ""
    @State private var pendingRemoval: StartupItem?

    /// A login item is simply removed, so it asks first. An agent or daemon plist goes to the Trash
    /// at once, with the administrator prompt for system-wide ones as the confirmation.
    private func requestRemoval(_ item: StartupItem) {
        if item.removalWording.kind == .remove {
            pendingRemoval = item
        }
        else {
            Task { await store.remove(item) }
        }
    }

    private var shown: [StartupItem] {
        store.items.filter(filter.includes)
            .matching(query) { [$0.label, $0.path, $0.program] }
    }

    private var selected: StartupItem? {
        store.items.first { $0.id == selection }
    }

    /// The one place to act: says what is selected and offers a clearly labelled Remove button.
    private var actionBar: some View {
        let broken = store.items.filter { $0.status == .missing }.count
        return HStack(spacing: 16) {
            BarSummary(
                title: "\(store.items.count) items · \(broken) with a missing program",
                hint: hint,
                result: store.message
            )
            Spacer()
            Button {
                if let item = selected { requestRemoval(item) }
            } label: {
                Label(
                    selected.map { $0.removalWording.button } ?? "Remove…",
                    systemImage: "minus.circle"
                )
            }
            .removalStyle(selected?.removalWording.kind ?? .remove)
            .disabled(selected == nil)
        }
        .glassBar()
    }

    private var hint: String {
        guard let selected else {
            return "Select an item to remove it."
        }
        return selected.needsAdmin
            ? "System-wide: removing asks for your administrator password."
            : "Removing moves its plist to the Trash."
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.scannedAt == nil {
                ProgressView("Reading startup items…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            else {
                Table(shown, selection: $selection) {
                    TableColumn("Item") { item in
                        VStack(alignment: .leading) {
                            Text(item.label).lineLimit(1)
                            Text(item.program).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(
                                    1
                                )
                                .truncationMode(.middle)
                        }
                    }
                    TableColumn("Scope") { Text($0.scope) }.width(100)
                    TableColumn("Status") { item in
                        if item.status == .missing {
                            StatusLabel(
                                item.status.rawValue,
                                symbol: "exclamationmark.triangle",
                                tint: .orange
                            )
                        }
                        else {
                            Text(item.status.rawValue).foregroundStyle(.secondary)
                        }
                    }
                    .width(120)
                }
                .pageTable()
                .overlay {
                    if shown.isEmpty {
                        ContentUnavailableView("Nothing here", systemImage: "power")
                    }
                }
                .contextMenu(forSelectionType: StartupItem.ID.self) { ids in
                    if let item = store.items.first(where: { $0.id == ids.first }) {
                        ShowInFinderButton(
                            path: item.scope == "Login Item" ? nil : item.path
                        )
                        Button(item.removalWording.button, role: .destructive) {
                            pendingRemoval = item
                        }
                    }
                }
                actionBar
            }
        }
        .navigationTitle("Startup")
        .searchable(text: $query, prompt: "Search startup items")
        .onChange(of: query) {
            if !shown.contains(where: { $0.id == selection }) { selection = nil }
        }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Startup Items",
                scan: { Task { await store.scan() } },
                showInFinder: selected.flatMap { item in
                    item.scope == "Login Item" ? nil : { revealInFinder(item.path) }
                },
                destructiveTitle: selected.map { $0.removalWording.button },
                destructive: selected.map { item in { requestRemoval(item) } }
            )
        )
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $filter) {
                    ForEach(StartupFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        .task { await store.scan() }
        .onChange(of: selection) { store.message = nil }
        .removalDialog(
            pendingRemoval?.removalWording ?? RemovalWording(.remove, subject: "item"),
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }
            ),
            details: "It will no longer open when you log in."
        ) {
            if let item = pendingRemoval {
                Task { await store.remove(item) }
            }
        }
    }
}
