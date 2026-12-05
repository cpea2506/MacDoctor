import MacDoctorCore
import SwiftUI

/// The page for what Homebrew, Docker and Xcode can remove, each in its own section. Every
/// removal is permanent, so each one asks first.
struct ToolsView: View {
    let store: DeveloperStore
    @State private var pending: Reclaim?

    /// A removal that goes through a tool and cannot be undone.
    private enum Reclaim: Identifiable {
        case simulators
        case runtime(SimulatorRuntime)
        case dockerCache
        case dockerImages
        case brewAutoremove
        case brewCleanup

        var id: String {
            switch self {
            case .simulators: "simulators"
            case .runtime(let runtime): runtime.id
            case .dockerCache: "dockerCache"
            case .dockerImages: "dockerImages"
            case .brewAutoremove: "brewAutoremove"
            case .brewCleanup: "brewCleanup"
            }
        }
    }

    private func wording(for reclaim: Reclaim) -> RemovalWording {
        switch reclaim {
        case .simulators:
            RemovalWording(
                .delete,
                subject: RemovalWording.subject(
                    count: store.unavailableSimulators, singular: "simulator",
                    plural: "simulators"))
        case .runtime(let runtime):
            RemovalWording(
                .delete, subject: "the \(runtime.name) simulator (\(formatBytes(runtime.bytes)))")
        case .dockerCache:
            RemovalWording(
                .delete,
                subject: "the Docker build cache (up to \(formatBytes(store.dockerBuildCache)))")
        case .brewAutoremove:
            RemovalWording(
                .delete,
                subject: RemovalWording.subject(
                    count: store.brewUnneeded.count, singular: "unused Homebrew dependency",
                    plural: "unused Homebrew dependencies"))
        case .brewCleanup:
            RemovalWording(
                .delete,
                subject:
                    "old Homebrew downloads and versions (up to \(formatBytes(store.brewCleanupBytes)))"
            )
        case .dockerImages:
            RemovalWording(
                .delete,
                subject:
                    "dangling Docker images (up to \(formatBytes(store.dockerDanglingImages)))")
        }
    }

    private func details(for reclaim: Reclaim) -> String {
        switch reclaim {
        case .simulators: "They do not work with the Xcode you have selected."
        case .runtime: "Simulators that use it stop working. Xcode can download it again."
        case .dockerCache: "Docker rebuilds it when needed. Containers and volumes are not touched."
        case .brewAutoremove:
            "Removes " + store.brewUnneeded.prefix(5).joined(separator: ", ")
                + (store.brewUnneeded.count > 5 ? " and more" : "")
                + ". brew install brings any back."
        case .brewCleanup: "Removes every old version and cached download. Versions in use stay."
        case .dockerImages: "Images that no tag points to. Containers and volumes are not touched."
        }
    }

    private func title(for reclaim: Reclaim) -> String {
        switch reclaim {
        case .simulators: "Unavailable simulators (\(store.unavailableSimulators))"
        case .runtime(let runtime): "\(runtime.name) simulator"
        case .dockerCache: "Build cache"
        case .dockerImages: "Dangling images"
        case .brewAutoremove: "Unused dependencies (\(store.brewUnneeded.count))"
        case .brewCleanup: "Old downloads and versions"
        }
    }

    private func size(of reclaim: Reclaim) -> Int64? {
        switch reclaim {
        case .simulators, .brewAutoremove: nil
        case .runtime(let runtime): runtime.bytes
        case .dockerCache: store.dockerBuildCache
        case .dockerImages: store.dockerDanglingImages
        case .brewCleanup: store.brewCleanupBytes
        }
    }

    private func run(_ reclaim: Reclaim) {
        Task {
            switch reclaim {
            case .simulators: await store.deleteUnavailableSimulators()
            case .runtime(let runtime): await store.delete(runtime)
            case .dockerCache: await store.prune(.buildCache)
            case .dockerImages: await store.prune(.images)
            case .brewAutoremove:
                await store.run(.autoremove, subject: wording(for: reclaim).subject)
            case .brewCleanup:
                await store.run(.cleanup, subject: wording(for: reclaim).subject)
            }
        }
    }

    private var brewRemovals: [Reclaim] {
        (store.brewUnneeded.isEmpty ? [] : [.brewAutoremove])
            + (store.brewCleanupBytes > 0 ? [.brewCleanup] : [])
    }

    private var dockerRemovals: [Reclaim] {
        (store.dockerBuildCache > 0 ? [.dockerCache] : [])
            + (store.dockerDanglingImages > 0 ? [.dockerImages] : [])
    }

    private var xcodeRemovals: [Reclaim] {
        (store.unavailableSimulators > 0 ? [.simulators] : [])
            + store.unusedRuntimes.map(Reclaim.runtime)
    }

    private var removalCount: Int {
        brewRemovals.count + dockerRemovals.count + xcodeRemovals.count
    }

    private func row(_ reclaim: Reclaim) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title(for: reclaim))
                Text(details(for: reclaim))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let bytes = size(of: reclaim) {
                Text(formatBytes(bytes))
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
            }

            Button("Delete…", role: .destructive) { pending = reclaim }
                .buttonStyle(.bordered)
                .accessibilityLabel("Delete \(title(for: reclaim))")
        }
        .padding(.vertical, 10)
    }

    /// Draws one tool as a card, with its removals as rows or the reason there are none.
    private func card(
        _ title: String, icon: String, empty: String, _ removals: [Reclaim]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(title, systemImage: icon)
                .font(.headline)
                .padding(.bottom, 6)

            if removals.isEmpty {
                Label(empty, systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }

            ForEach(Array(removals.enumerated()), id: \.element.id) { index, reclaim in
                if index > 0 {
                    Divider()
                }

                row(reclaim)
            }
        }
        .padding(WindowLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            .quaternary.opacity(0.5),
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
    }

    private var dockerEmpty: String {
        switch store.dockerState {
        case .missing: "Docker is not installed."
        case .stopped: "Docker is not running. Start it to see what it can free."
        case .running: "Nothing to remove."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.toolsScannedAt == nil {
                ProgressView("Asking Homebrew, Docker and Xcode…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        card(
                            "Homebrew", icon: "mug",
                            empty: store.brewInstalled
                                ? "Nothing to remove." : "Homebrew is not installed.",
                            brewRemovals)
                        card("Docker", icon: "shippingbox", empty: dockerEmpty, dockerRemovals)
                        card(
                            "Xcode simulators", icon: "hammer",
                            empty: "No unused simulators or runtimes.", xcodeRemovals)
                    }
                    .padding(WindowLayout.pageInset)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                bar
            }
        }
        .navigationTitle("Tools")
        .task { if store.toolsScannedAt == nil { await store.scanTools() } }
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Rescan Tools",
                scan: store.isScanningTools ? nil : { Task { await store.scanTools() } })
        )
        .removalDialog(
            pending.map(wording(for:)) ?? RemovalWording(.delete, subject: "item"),
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            details: pending.map(details(for:)) ?? ""
        ) {
            if let pending { run(pending) }
        }
        .toolbar { ScanActivityItem(isActive: store.isScanningTools) }
    }

    private var bar: some View {
        HStack(spacing: 16) {
            BarSummary(
                title: removalCount == 0
                    ? "Nothing to remove" : counted(removalCount, "removal") + " available",
                hint: "Everything here is deleted for good, so each one asks first.",
                result: store.toolsMessage)
            Spacer()
        }
        .glassBar()
    }
}

#Preview("Tools") {
    let store = DeveloperStore()
    store.brewInstalled = true
    store.brewUnneeded = ["libexample", "tool-helper"]
    store.brewCleanupBytes = 1_500_000_000
    store.dockerState = .running
    store.dockerBuildCache = 3_000_000_000
    store.unavailableSimulators = 4
    store.unusedRuntimes = [
        SimulatorRuntime(
            id: "11111111-1111-1111-1111-111111111111", platform: "iOS", version: "25.0",
            bytes: 8_000_000_000, lastUsed: nil)
    ]
    store.toolsScannedAt = Date()

    return ToolsView(store: store)
}
