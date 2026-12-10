import MacDoctorCore
import SwiftUI

struct MaintenanceView: View {
    let store: MaintenanceStore
    @State private var pending: MaintenanceTask?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(Maintenance.tasks) { task in
                    card(task)
                }
            }
            .padding(WindowLayout.pageInset)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Maintenance")
        .confirmationDialog(
            pending.map { "\($0.title)?" } ?? "", isPresented: isPending, titleVisibility: .visible
        ) {
            Button("Run") {
                if let task = pending { Task { await store.run(task) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let pending {
                Text(pending.expect + (pending.needsAdmin ? " macOS asks for your password." : ""))
            }
        }
    }

    private var isPending: Binding<Bool> {
        Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
    }

    private func card(_ task: MaintenanceTask) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Label(task.title, systemImage: task.icon)
                    .font(.headline)
                Text(task.helpsWhen)
                    .foregroundStyle(.secondary)

                if let message = store.messages[task.id], store.running != task.id {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()

            if store.running == task.id {
                ProgressView().controlSize(.small).accessibilityLabel("Running")
            }

            Button(task.button) { pending = task }
                .buttonStyle(.bordered)
                .disabled(store.running != nil)
                .accessibilityLabel(task.title)
        }
        .padding(WindowLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            .quaternary.opacity(0.5),
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
    }
}

#Preview("Maintenance") {
    MaintenanceView(store: MaintenanceStore())
}
