import MacDoctorCore
import SwiftUI

struct StartupView: View {
    let model: SystemModel
    @State private var selection: StartupItem.ID?
    @State private var pendingRemoval: StartupItem?

    private var selected: StartupItem? {
        model.startup.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.startupScannedAt == nil {
                ScanPromptView(
                    icon: "power",
                    title: "Startup items",
                    message:
                        "Launch agents and daemons that start at login or boot. Broken ones are flagged.",
                    isScanning: false,
                    actionTitle: "Scan Startup Items",
                    action: { Task { await model.scanStartup() } }
                )
            } else {
                Table(model.startup, selection: $selection) {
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
                .contextMenu(forSelectionType: StartupItem.ID.self) { ids in
                    if let item = model.startup.first(where: { $0.id == ids.first }) {
                        if item.scope != "Login Item" {
                            Button("Show in Finder") { revealInFinder(item.path) }
                        }
                        Button("Remove…", role: .destructive) { pendingRemoval = item }
                    }
                }
                Divider()
                let broken = model.startup.filter { $0.status == .missing }.count
                HStack {
                    Text("\(model.startup.count) items · \(broken) with a missing program")
                    Spacer()
                    if selected?.needsAdmin == true {
                        Text("System-wide: removing asks for your administrator password.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, WindowLayout.pageInset)
                .padding(.vertical, WindowLayout.barInset)
                .background(.bar)
            }
        }
        .navigationTitle("Startup")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    pendingRemoval = selected
                } label: {
                    Label("Remove", systemImage: "minus.circle")
                }
                .disabled(selected == nil)
                .help("Remove the selected startup item")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.scanStartup() }
                } label: {
                    Label("Scan", systemImage: "arrow.clockwise")
                }
            }
        }
        .confirmationDialog(
            "Remove \(pendingRemoval?.label ?? "item")?",
            isPresented: Binding(
                get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { item in
            Button("Remove", role: .destructive) {
                Task { await model.removeStartupItem(item) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(
                item.scope == "Login Item"
                    ? "It will no longer open when you log in."
                    : item.needsAdmin
                        ? "System-wide item. macOS will ask for your administrator password. The plist moves to the Trash."
                        : "It is unloaded now and its plist moves to the Trash, so you can put it back."
            )
        }
    }
}
