import AppKit
import MacDoctorCore
import SwiftUI

extension Verdict {
    /// Different shapes, not just colours, so the menu bar icon reads without colour vision.
    var menuBarSymbol: String {
        switch self {
        case .ok:
            return "checkmark.circle"
        case .warn:
            return "exclamationmark.triangle"
        case .critical:
            return "xmark.octagon"
        }
    }

    var menuBarTitle: String {
        switch self {
        case .ok:
            return "Running well"
        case .warn:
            return "Memory is under pressure"
        case .critical:
            return "Memory is critically short"
        }
    }
}

/// The menu bar popover: the answer to "why is my Mac slow?" and the fixes, without opening the window.
struct MenuBarView: View {
    let model: SystemModel
    @Environment(\.openWindow) private var openWindow

    private var heavyProcesses: [ProcessSample] {
        let health = model.health.snapshot
        var seen: Set<Int> = []
        return (health.topCPU.prefix(2) + health.topMem.prefix(2))
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.cpu > $1.cpu }
    }

    var body: some View {
        let health = model.health.snapshot
        let warnings = MenuBarSummary.warnings(
            health: health,
            brokenStartupItems: model.startup.items.filter { $0.status == .missing }.count
        )

        VStack(alignment: .leading, spacing: 16) {
            header(health)
            numbers(health)

            if !warnings.isEmpty || health.lowPowerMode {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(warnings, id: \.self) { MenuBarWarningRow(text: $0) }
                    if health.lowPowerMode {
                        Button("Turn off Low Power Mode…") {
                            Task { await model.health.turnOffLowPowerMode() }
                        }
                        .controlSize(.small)
                    }
                }
            }

            if !heavyProcesses.isEmpty {
                section("Using the most right now") {
                    ForEach(heavyProcesses) {
                        MenuBarHeavyProcessRow(store: model.health, sample: $0)
                    }
                }
            }

            section("Quick fixes") {
                fixes(health)
            }

            Divider()
            footer
        }
        .padding(16)
        .frame(width: 360)
        .onAppear {
            model.health.popoverVisible = true
        }
        .onDisappear { model.health.popoverVisible = false }
        .task {
            await model.health.refreshHealth()
            await model.startup.scan()
        }
    }

    private func header(_ health: HealthSnapshot) -> some View {
        HStack(spacing: 12) {
            Image(systemName: health.verdict.menuBarSymbol)
                .font(.title)
                .foregroundStyle(health.verdict.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(health.verdict.menuBarTitle).font(.headline)
                Text(health.verdictText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func numbers(_ health: HealthSnapshot) -> some View {
        HStack {
            stat("Memory", health.pressure.label)
            stat(
                "CPU load",
                health.loadAverage.split(separator: " ").first.map(String.init) ?? "—"
            )
            stat("Swap", "\(health.swapUsedMB) MB")
            stat(
                "Disk free",
                health.diskFreeFraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
            )
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.callout.weight(.semibold)).monospacedDigit()
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func fixes(_ health: HealthSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Relaunch Finder") {
                    Task { await model.health.relaunch("Finder") }
                }
                .help("Fixes a laggy or stuck desktop. Finder restarts by itself.")
                Button("Relaunch Dock") { Task { await model.health.relaunch("Dock") } }
                    .help(
                        "Fixes a stuck Dock or Mission Control. The Dock restarts by itself."
                    )
            }
            HStack {
                Button("Flush DNS…") { Task { await model.health.flushDNS() } }
                    .help(
                        "Clears the DNS cache when sites will not load. Asks for your password."
                    )
                if health.pressure != .normal {
                    Button("Free memory…") {
                        Task { await model.health.freeInactiveMemory() }
                    }
                    .help(
                        "Empties the file cache. It often helps only briefly. Asks for your password."
                    )
                }
            }
            if let message = model.health.actionMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
        .controlSize(.small)
    }

    private var footer: some View {
        HStack {
            Button("Open MacDoctor") {
                openWindow(id: "main")
                NSApp.activate()
            }
            Button("Activity Monitor") {
                NSWorkspace.shared.open(
                    URL(
                        fileURLWithPath:
                            "/System/Applications/Utilities/Activity Monitor.app"
                    )
                )
            }
            Spacer()
            SettingsLink { Image(systemName: "gearshape") }
                .help("Settings")
            Button("Quit") { NSApp.terminate(nil) }
        }
        .controlSize(.small)
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    )
        -> some View
    {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
            content()
        }
    }
}
