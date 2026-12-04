import MacDoctorCore
import SwiftUI

struct CleanView: View {
    let model: SystemModel
    @State private var showConfirm = false
    @State private var selection: CleanTarget.ID?

    /// True while the "run a scan" or "scanning" screen replaces the results.
    private var showsScanPrompt: Bool {
        model.cleanTargets.isEmpty && (model.isBusy || model.cleanScannedAt == nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.cleanTargets.isEmpty {
                emptyState
            } else {
                Table(model.cleanTargets, selection: $selection) {
                    TableColumn("Target") { target in
                        HStack(spacing: 6) {
                            FileIconView(path: target.path.path, size: 14)
                            Text(target.path.path)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    TableColumn("Size") { target in
                        Text(target.sizeText)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(100)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contextMenu(forSelectionType: CleanTarget.ID.self) { ids in
                    Button("Show in Finder") {
                        reveal(ids)
                    }
                } primaryAction: { ids in
                    reveal(ids)
                }
            }
            // The footer belongs to results. It stays hidden while the scan prompt is on screen.
            if !showsScanPrompt {
                Divider()
                footer
            }
        }
        .navigationTitle("Clean")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await model.scanClean() }
                } label: {
                    if model.isBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(model.isBusy)

                Button(role: .destructive) {
                    showConfirm = true
                } label: {
                    Label("Clean", systemImage: "trash")
                }
                .disabled(model.cleanTargets.isEmpty || model.isBusy)
            }
        }
        .confirmationDialog(
            "Delete \(model.cleanTargets.count) items (\(formatBytes(model.cleanTargets.reduce(0) { $0 + $1.bytes })))?",
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await model.clean() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Logs, Discord and Slack caches (logins kept), and the aerial wallpaper cache. Apps rebuild them as needed."
            )
        }
    }

    @ViewBuilder private var emptyState: some View {
        if model.isBusy {
            ScanPromptView(
                icon: "trash",
                title: "Scanning…",
                message: "Measuring logs, app caches, and the aerial wallpaper cache.",
                isScanning: true,
                actionTitle: "Scan Now",
                action: {}
            )
        } else if model.cleanScannedAt == nil {
            ScanPromptView(
                icon: "trash",
                title: "No scan yet",
                message:
                    "Finds logs, Discord and Slack caches (logins kept), and the aerial wallpaper cache.",
                isScanning: false,
                actionTitle: "Scan Now",
                action: { Task { await model.scanClean() } }
            )
        } else {
            ContentUnavailableView("Nothing to clean", systemImage: "checkmark.seal")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func reveal(_ ids: Set<CleanTarget.ID>) {
        guard let id = ids.first, let target = model.cleanTargets.first(where: { $0.id == id })
        else {
            return
        }
        revealInFinder(target.path.path)
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Text("\(model.cleanTargets.count) targets")
            if !model.cleanTargets.isEmpty {
                Text("Double-click to show in Finder")
            }
            Spacer()
            if let freed = model.lastFreedMB {
                Label("Freed \(freed) MB", systemImage: "sparkles")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.vertical, WindowLayout.barInset)
        .background(.bar)
    }
}
