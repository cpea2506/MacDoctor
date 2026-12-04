import MacDoctorCore
import SwiftUI

/// Files in Downloads that have gone untouched for 90 days. Nothing is selected for you.
struct DownloadsView: View {
    let store: DownloadsStore
    @State private var selection: Set<DownloadItem.ID> = []
    @State private var kind: DownloadKind?

    /// Moves the selection to the Trash at once: the Trash is the undo, so no alert asks first.
    private func trashSelection() {
        let ids = selection
        selection = []
        Task { await store.trash(ids) }
    }

    private var shown: [DownloadItem] {
        store.rows.filter { kind == nil || $0.kind == kind }
    }

    private var selected: [DownloadItem] {
        store.rows.filter { selection.contains($0.id) }
    }

    private var wording: RemovalWording {
        RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: selected.count, size: formatBytes(selected.reduce(0) { $0 + $1.bytes })))
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.scannedAt == nil {
                ProgressView("Looking through Downloads…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table
                bar
            }
        }
        .navigationTitle("Downloads")
        .task { if store.scannedAt == nil { await store.scan() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Downloads",
                scan: store.isScanning ? nil : { Task { await store.scan() } },
                showInFinder: selected.first.map { item in { revealInFinder(item.path) } },
                destructiveTitle: selected.isEmpty ? "Move to Trash…" : wording.button,
                destructive: selected.isEmpty ? nil : { trashSelection() })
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
                    Task { await store.scan() }
                } label: {
                    if store.isScanning {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                    }
                }
                .disabled(store.isScanning)
            }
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
                store.message
                    ?? "Not touched for \(DownloadsAudit.staleAfterDays) days, plus any macOS installer in Applications. Select what you no longer need."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer()
            Button(selected.isEmpty ? "Move to Trash…" : wording.button) { trashSelection() }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .disabled(selected.isEmpty)
        }
        .glassBar()
    }
}
