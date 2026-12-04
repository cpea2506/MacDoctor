import MacDoctorCore
import SwiftUI

/// The sidebar is its own view so it only redraws when the doctor results or the selection change.
struct SidebarView: View {
    let model: SystemModel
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
                sidebarRow(.leftovers)
                sidebarRow(.startup)
            }
            Section("Stale Data") {
                sidebarRow(.wifi)
                sidebarRow(.downloads)
                sidebarRow(.developerData)
                sidebarRow(.networkServices)
                sidebarRow(.systemLeftovers)
            }
            if !model.permissionServices.isEmpty || model.permissionsAccessDenied {
                Section("Privacy") {
                    ForEach(model.permissionServices, id: \.self) { service in
                        Label(
                            PermissionServices.name(for: service), systemImage: "lock.shield"
                        )
                        .badge(model.notFoundCount(for: service))
                        .tag(SidebarItem.permission(service))
                    }
                    if model.permissionsAccessDenied {
                        Label("Needs Full Disk Access", systemImage: "lock.shield")
                            .tag(SidebarItem.permission(""))
                    }
                }
            }
            Section("Doctors") {
                sidebarRow(.doctors)
            }
            ForEach(["Security", "Software", "Hardware"], id: \.self) { group in
                Section(group) {
                    ForEach(DoctorChecks.all.filter { $0.section == group }, id: \.id) { check in
                        CheckSidebarRow(
                            check: check, result: model.checks.results.first { $0.id == check.id }
                        )
                        .tag(SidebarItem.check(check.id))
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }
}

private func sidebarRow(_ screen: MainScreen) -> some View {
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
                        .accessibilityLabel(result.status.label)
                }
            }
        } icon: {
            Image(systemName: check.icon)
        }
    }
}
