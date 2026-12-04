import MacDoctorCore
import SwiftUI

struct CleanView: View {
    /// What a clean can touch. One sentence, reused by the prompt, the scan and the confirmation.
    static let scope =
        "logs, Discord and Slack caches (logins kept), Xcode build caches while Xcode is closed, and the aerial wallpaper cache."

    let model: SystemModel
    @State private var showConfirm = false
    @State private var selection: CleanTarget.ID?

    private var wording: RemovalWording {
        RemovalWording(
            .delete,
            subject: RemovalWording.subject(count: model.cleanTargets.count, size: totalSize))
    }

    private var totalSize: String {
        formatBytes(model.cleanTargets.reduce(0) { $0 + $1.bytes })
    }

    /// True while the "run a scan" or "scanning" screen replaces the results.
    private var showsScanPrompt: Bool {
        model.cleanTargets.isEmpty && (model.isScanningClean || model.cleanScannedAt == nil)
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
                footer
            }
        }
        .navigationTitle("Clean")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Scan for Caches",
                scan: model.isScanningClean ? nil : { Task { await model.scanClean() } },
                showInFinder: selection.map { id in { reveal([id]) } },
                destructiveTitle: wording.button,
                destructive: model.cleanTargets.isEmpty || model.isScanningClean
                    ? nil : { showConfirm = true })
        )
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.scanClean() }
                } label: {
                    if model.isScanningClean {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(model.isScanningClean)

            }
        }
        .confirmationDialog(
            wording.dialogTitle,
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                Task { await model.clean() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(wording.message("It clears \(CleanView.scope) Apps rebuild them as needed."))
        }
    }

    @ViewBuilder private var emptyState: some View {
        if model.isScanningClean {
            ScanPromptView(
                icon: "trash",
                title: "Scanning…",
                message: "Measuring \(CleanView.scope)",
                isScanning: true,
                actionTitle: "Scan Now",
                action: {}
            )
        } else if model.cleanScannedAt == nil {
            ScanPromptView(
                icon: "trash",
                title: "No scan yet",
                message:
                    "Finds \(CleanView.scope)",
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

    /// The one place to act: what will be deleted, and a clearly labelled button to do it.
    private var footer: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.cleanTargets.count) items · \(totalSize)")
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                Text("Double-click a row to show it in Finder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.lastCleanFailures > 0 {
                Label(
                    "\(model.lastCleanFailures) could not be deleted",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.callout)
                .foregroundStyle(.orange)
                .help("They are in use or protected. Quit the app that owns them and scan again.")
            }
            if let freed = model.lastFreedMB {
                Label("Freed \(freed) MB", systemImage: "sparkles")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Button {
                showConfirm = true
            } label: {
                Label(wording.button, systemImage: "trash")
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .controlSize(.large)
            .disabled(model.cleanTargets.isEmpty || model.isScanningClean)
        }
        .glassBar()
    }
}
