import AppKit
import MacDoctorCore
import SwiftUI

/// Default and minimum window sizes; the window is user-resizable.
enum WindowLayout {
    static let size = CGSize(width: 1080, height: 740)
    static let minSize = CGSize(width: 860, height: 560)
}

@main
struct MacDoctorApp: App {
    init() {
        // Running from Xcode or `swift run` has no app bundle, so ask for a Dock icon and focus explicitly.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("MacDoctor") {
            ContentView()
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowLayout.size)
    }
}

enum Screen: String, CaseIterable, Identifiable {
    case health = "Health"
    case disk = "Disk"
    case clean = "Clean"
    case apps = "Apps"
    case startup = "Startup"
    case doctors = "Overview"

    var id: String {
        rawValue
    }

    var systemImage: String {
        switch self {
        case .health:
            return "waveform.path.ecg"
        case .disk:
            return "internaldrive"
        case .clean:
            return "trash"
        case .apps:
            return "square.grid.2x2"
        case .startup:
            return "power"
        case .doctors:
            return "stethoscope"
        }
    }
}

/// What the sidebar can select: a main screen, or one doctor check on its own page.
enum SidebarItem: Hashable {
    case screen(Screen)
    case check(String)
}

struct ContentView: View {
    @State private var doctor = Doctor()
    @State private var selection: SidebarItem? = .screen(.health)

    @ViewBuilder private var detailContent: some View {
        switch selection {
        case .screen(.disk):
            DiskView(doctor: doctor)
        case .screen(.clean):
            CleanView(doctor: doctor)
        case .screen(.apps):
            AppsView(doctor: doctor)
        case .screen(.startup):
            StartupView(doctor: doctor)
        case .screen(.doctors):
            DoctorsView(doctor: doctor)
        case .check(let id):
            if let check = DoctorChecks.all.first(where: { $0.id == id }) {
                CheckDetailView(doctor: doctor, check: check)
            }
        default:
            HealthView(doctor: doctor)
        }
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(doctor: doctor, selection: $selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
                .navigationTitle("MacDoctor")
        } detail: {
            // Stacked above the content, never over it, and only in the content column.
            VStack(spacing: 0) {
                if !doctor.hasFullDiskAccess {
                    FullAccessBanner(doctor: doctor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // Anchor to the top edge even when the page below is empty or short.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: WindowLayout.minSize.width, minHeight: WindowLayout.minSize.height)
        .background(HealthMonitor(doctor: doctor, isHealthSelected: selection == .screen(.health)))
    }
}

/// Polls health while the Health screen is showing. It owns `scenePhase` on purpose: reading it in
/// ContentView re-rendered the whole sidebar on every focus change, which made the icons blink.
private struct HealthMonitor: View {
    let doctor: Doctor
    let isHealthSelected: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .task(id: isHealthSelected && scenePhase != .background) {
                guard isHealthSelected && scenePhase != .background else {
                    return
                }
                doctor.checkFullDiskAccess()
                while !Task.isCancelled {
                    await doctor.refreshHealth()
                    try? await Task.sleep(for: .seconds(doctor.refreshInterval))
                }
            }
            // Re-check after the user comes back from System Settings.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                doctor.checkFullDiskAccess()
            }
    }
}

/// The sidebar is its own view so it only redraws when the doctor results or the selection change.
private struct SidebarView: View {
    let doctor: Doctor
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Section("Monitor") {
                sidebarRow(.health)
                sidebarRow(.disk)
                sidebarRow(.clean)
            }
            Section("Inventory") {
                sidebarRow(.apps)
                sidebarRow(.startup)
            }
            Section("Doctors") {
                sidebarRow(.doctors)
            }
            ForEach(["Security", "Software", "Hardware"], id: \.self) { group in
                Section(group) {
                    ForEach(DoctorChecks.all.filter { $0.section == group }, id: \.id) { check in
                        CheckSidebarRow(check: check, result: doctor.checks.first { $0.id == check.id })
                            .tag(SidebarItem.check(check.id))
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }
}

private func sidebarRow(_ screen: Screen) -> some View {
    Label(screen.rawValue, systemImage: screen.systemImage).tag(SidebarItem.screen(screen))
}

/// Sidebar entry for one doctor check, with a status dot once it has run.
private struct CheckSidebarRow: View {
    let check: DoctorCheck
    let result: CheckResult?

    var body: some View {
        Label {
            HStack {
                Text(check.title).lineLimit(1)
                Spacer()
                if let result {
                    Circle().fill(result.status.color).frame(width: 8, height: 8)
                }
            }
        } icon: {
            Image(systemName: check.icon)
        }
    }
}
