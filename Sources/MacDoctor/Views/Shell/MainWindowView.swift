import MacDoctorCore
import SwiftUI

struct MainWindowView: View {
    let model: SystemModel
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var selection: SidebarItem? = MainWindowView.launchSelection

    private static var launchSelection: SidebarItem {
        #if DEBUG
            if let page = ProcessInfo.processInfo.environment["MACDOCTOR_PAGE"]?.lowercased() {
                if page.hasPrefix("check:") {
                    return .check(String(page.dropFirst(6)))
                }

                if page.hasPrefix("permission:") {
                    let service = ProcessInfo.processInfo.environment["MACDOCTOR_PAGE"]!.dropFirst(
                        11)

                    return .permission(String(service))
                }

                if let screen = MainScreen.allCases.first(where: {
                    $0.rawValue.lowercased() == page
                }) {
                    return .screen(screen)
                }
            }
        #endif

        return .screen(.overview)
    }

    @ViewBuilder private var detailContent: some View {
        switch selection {
        case .screen(.disk):
            DiskView(store: model.disk)
        case .screen(.clean):
            CleanView(store: model.clean)
        case .screen(.apps):
            AppsView(store: model.apps)
        case .screen(.leftovers):
            LeftoversView(store: model.leftovers)
        case .screen(.downloads):
            DownloadsView(store: model.downloads)
        case .screen(.largeOld):
            LargeOldView(store: model.largeOld)
        case .screen(.tools):
            ToolsView(store: model.developer)
        case .screen(.developerData):
            DeveloperDataView(store: model.developer)
        case .screen(.networkServices):
            NetworkServicesView(store: model.network)
        case .screen(.systemLeftovers):
            SystemLeftoversView(store: model.systemLeftovers)
        case .screen(.startup):
            StartupView(store: model.startup)
        case .screen(.maintenance):
            MaintenanceView(store: model.maintenance)
        case .screen(.overview):
            ChecksOverviewView(
                overview: model.overview, store: model.checks,
                openPage: { selection = .screen($0) }, open: { selection = .check($0) })
        case .permission(let service):
            PermissionListView(store: model.privacy, service: service)
        case .check(let id):
            if let check = DoctorChecks.all.first(where: { $0.id == id }) {
                CheckDetailView(store: model.checks, check: check)
            }
        default:
            HealthView(store: model.health)
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            SidebarView(model: model, selection: $selection)
                .navigationSplitViewColumnWidth(250)
                .navigationTitle("MacDoctor")
        } detail: {
            VStack(spacing: 0) {
                if !model.privacy.hasFullDiskAccess, case .screen(let screen) = selection,
                    screen.needsFullDiskAccess
                {
                    FullAccessBanner(store: model.privacy)
                        .padding(.horizontal, WindowLayout.pageInset)
                        .padding(.vertical, WindowLayout.gap)
                }

                if selection == .screen(.overview), let release = model.update.announced {
                    UpdateBanner(
                        release: release,
                        currentVersion: model.update.currentVersion,
                        install: { Task { await model.update.install(release) } },
                        dismiss: { model.update.dismiss(release) }
                    )
                    .padding(.horizontal, WindowLayout.pageInset)
                    .padding(.vertical, WindowLayout.gap)
                }

                if selection == .screen(.disk), let storage = model.disk.storage {
                    StorageBanner(storage: storage)
                        .padding(.horizontal, WindowLayout.pageInset)
                        .padding(.vertical, WindowLayout.gap)
                }

                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: WindowLayout.minSize.width, minHeight: WindowLayout.minSize.height)
        .task {
            while !Task.isCancelled {
                model.disk.refreshStorage()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .alert(
            model.update.answer?.title ?? "",
            isPresented: Binding(
                get: { model.update.answer != nil },
                set: { if !$0 { model.update.answer = nil } }
            ),
            presenting: model.update.answer
        ) { answer in
            if let release = answer.release {
                Button("Install") { Task { await model.update.install(release) } }
                Button("Later", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: { answer in
            Text(answer.message)
        }
        .background(HealthMonitor(model: model, isHealthSelected: selection == .screen(.health)))
    }
}
