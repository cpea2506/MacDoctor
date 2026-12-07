import MacDoctorCore
import SwiftUI

/// The review before an uninstall. Data named after the app starts checked, unless another
/// installed app shares its name.
struct UninstallSheet: View {
    let plan: UninstallPlan
    let wording: RemovalWording
    let confirm: (Set<String>) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String>

    init(plan: UninstallPlan, wording: RemovalWording, confirm: @escaping (Set<String>) -> Void) {
        self.plan = plan
        self.wording = wording
        self.confirm = confirm
        let preselected = plan.items.filter { $0.isExact || plan.nameMatchesAreSafe }
        _selected = State(initialValue: Set(preselected.map(\.path)))
    }

    private var chosenBytes: Int64 {
        plan.items.filter { selected.contains($0.path) }.reduce(0) { $0 + $1.bytes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WindowLayout.gap) {
            Text(wording.dialogTitle)
                .font(.headline)
            Text("Everything checked goes to the Trash, where you can put it back.")
                .font(.callout)
                .foregroundStyle(.secondary)

            List(plan.items) { item in
                row(for: item)
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))

            if let note = plan.keptNote ?? plan.homebrewNote ?? plan.xcodeNote {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("\(selected.count) of \(plan.items.count) · \(formatBytes(chosenBytes))")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(wording.confirm) {
                    confirm(selected)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(WindowLayout.pageInset)
        .frame(minWidth: 560, minHeight: 380)
    }

    private func row(for item: FootprintItem) -> some View {
        let isApp = item.kind == "App"

        return Toggle(isOn: binding(for: item)) {
            HStack(spacing: 8) {
                FileIconView(path: item.path, size: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text((item.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(item.isExact ? item.kind : "\(item.kind) · named like the app")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(formatBytes(item.bytes))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.checkbox)
        // The app is the point of the uninstall, so it cannot be unchecked.
        .disabled(isApp)
    }

    private func binding(for item: FootprintItem) -> Binding<Bool> {
        Binding(
            get: { selected.contains(item.path) },
            set: { isOn in
                if isOn {
                    selected.insert(item.path)
                } else {
                    selected.remove(item.path)
                }
            })
    }
}
