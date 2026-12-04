import MacDoctorCore
import SwiftUI

private enum StartupFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case loginItems = "Login items"
    case agents = "Agents"
    case system = "System-wide"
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
    let model: SystemModel
    @State private var filter: StartupFilter = .all
    @State private var selection: StartupItem.ID?
    @State private var pendingRemoval: StartupItem?

    private var shown: [StartupItem] {
        model.startup.filter(filter.includes)
    }

    private var selected: StartupItem? {
        model.startup.first { $0.id == selection }
    }

    /// The one place to act: says what is selected and offers a clearly labelled Remove button.
    private var actionBar: some View {
        let broken = model.startup.filter { $0.status == .missing }.count
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.startup.count) items · \(broken) with a missing program")
                    .font(.callout.weight(.medium))
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                pendingRemoval = selected
            } label: {
                Label(
                    selected.map { $0.removalWording.button } ?? "Remove…",
                    systemImage: "minus.circle"
                )
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .controlSize(.large)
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
            if model.startupScannedAt == nil {
                ProgressView("Reading startup items…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(shown, selection: $selection) {
                    TableColumn("Item") { item in
                        VStack(alignment: .leading) {
                            Text(item.label).lineLimit(1)
                            Text(item.program).font(.caption).foregroundStyle(.secondary).lineLimit(
                                1
                            )
                            .truncationMode(.middle)
                        }
                    }
                    TableColumn("Scope") { Text($0.scope) }.width(100)
                    TableColumn("Status") { item in
                        Text(item.status.rawValue)
                            .foregroundStyle(item.status == .missing ? .orange : .secondary)
                    }
                    .width(120)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .overlay {
                    if shown.isEmpty {
                        ContentUnavailableView("Nothing here", systemImage: "power")
                    }
                }
                .contextMenu(forSelectionType: StartupItem.ID.self) { ids in
                    if let item = model.startup.first(where: { $0.id == ids.first }) {
                        ShowInFinderButton(
                            path: item.scope == "Login Item" ? nil : item.path)
                        Button(item.removalWording.button, role: .destructive) {
                            pendingRemoval = item
                        }
                    }
                }
                actionBar
            }
        }
        .navigationTitle("Startup")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Startup Items", scan: { Task { await model.scanStartup() } },
                showInFinder: selected.flatMap { item in
                    item.scope == "Login Item" ? nil : { revealInFinder(item.path) }
                },
                destructiveTitle: selected.map { $0.removalWording.button },
                destructive: selected.map { item in { pendingRemoval = item } })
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
        // Reading a few plists is instant, so the list refreshes itself whenever the page opens.
        .task { await model.scanStartup() }
        .confirmationDialog(
            pendingRemoval?.removalWording.dialogTitle ?? "Remove item?",
            isPresented: Binding(
                get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { item in
            Button(item.removalWording.confirm, role: .destructive) {
                Task { await model.removeStartupItem(item) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(
                item.removalWording.message(
                    item.scope == "Login Item"
                        ? "It will no longer open when you log in."
                        : item.needsAdmin
                            ? "It is a system-wide item, so macOS asks for your administrator password."
                            : "It is switched off now and its plist is moved."))
        }
    }
}
