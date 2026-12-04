import MacDoctorCore
import SwiftUI

/// Files in Downloads that have gone untouched for 90 days. Nothing is selected for you.
struct DownloadsView: View {
    let model: SystemModel
    @State private var selection: Set<DownloadItem.ID> = []
    @State private var confirmTrash = false
    @State private var kind: DownloadKind?

    private var shown: [DownloadItem] {
        model.downloads.filter { kind == nil || $0.kind == kind }
    }

    private var selected: [DownloadItem] {
        model.downloads.filter { selection.contains($0.id) }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: selected.count, size: formatBytes(selected.reduce(0) { $0 + $1.bytes })))
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.downloadsScannedAt == nil {
                ProgressView("Looking through Downloads…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Downloads")
        .task { if model.downloadsScannedAt == nil { await model.scanDownloads() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Downloads",
                scan: model.isScanningDownloads ? nil : { Task { await model.scanDownloads() } },
                showInFinder: selected.first.map { item in { revealInFinder(item.path) } },
                destructiveTitle: selected.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selected.isEmpty ? nil : { confirmTrash = true })
        )
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Kind", selection: $kind) {
                    Text("All").tag(DownloadKind?.none)
                    ForEach(DownloadKind.allCases, id: \.self) {
                        Text($0.rawValue).tag(DownloadKind?.some($0))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.scanDownloads() }
                } label: {
                    if model.isScanningDownloads {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                    }
                }
                .disabled(model.isScanningDownloads)
            }
        }
        .confirmationDialog(
            wording.dialogTitle, isPresented: $confirmTrash, titleVisibility: .visible
        ) {
            Button(wording.confirm, role: .destructive) {
                let ids = selection
                selection = []
                Task { await model.trashDownloads(ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(wording.message("Review them first: this is your own files."))
        }
    }

    private var table: some View {
        Table(shown, selection: $selection) {
            TableColumn("Name") { item in
                HStack(spacing: 6) {
                    FileIconView(path: item.path, size: 16)
                    Text((item.path as NSString).lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            TableColumn("Kind") { Text($0.kind.rawValue).foregroundStyle(.secondary) }.width(90)
            TableColumn("Last Touched") { item in
                Text(item.lastTouched.formatted(.relative(presentation: .named)))
                    .foregroundStyle(.secondary)
            }
            .width(120)
            TableColumn("Size") { item in
                Text(formatBytes(item.bytes)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(90)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .overlay {
            if shown.isEmpty {
                ContentUnavailableView(
                    "Nothing older than \(DownloadsAudit.staleAfterDays) days",
                    systemImage: "checkmark.seal")
            }
        }
        .contextMenu(forSelectionType: DownloadItem.ID.self) { ids in
            if let path = ids.first {
                ShowInFinderButton(path: path)
            }
        } primaryAction: { ids in
            if let path = ids.first { revealInFinder(path) }
        }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            Text(
                "\(shown.count) items · \(formatBytes(shown.reduce(0) { $0 + $1.bytes }))"
            )
            .font(.callout.weight(.medium))
            .monospacedDigit()
            Text(
                model.downloadsMessage
                    ?? "Not touched for \(DownloadsAudit.staleAfterDays) days, plus any macOS installer in Applications. Select what you no longer need."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer()
            Button(selected.isEmpty ? "Move to Trash…" : wording.button) { confirmTrash = true }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(selected.isEmpty)
        }
        .glassBar()
    }
}
