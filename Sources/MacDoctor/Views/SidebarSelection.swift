import SwiftUI

enum MainScreen: String, CaseIterable, Identifiable {
    case health = "Health"
    case disk = "Disk"
    case clean = "Clean"
    case apps = "Apps"
    case leftovers = "Leftovers"
    case startup = "Startup"
    case wifi = "Wi-Fi Networks"
    case downloads = "Downloads"
    case developerData = "Developer Data"
    case networkServices = "Network Services"
    case systemLeftovers = "System Leftovers"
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
        case .leftovers:
            return "tray.full"
        case .startup:
            return "power"
        case .wifi:
            return "wifi"
        case .downloads:
            return "arrow.down.circle"
        case .developerData:
            return "wrench.and.screwdriver"
        case .networkServices:
            return "network"
        case .systemLeftovers:
            return "gearshape.2"
        case .doctors:
            return "stethoscope"
        }
    }
}

/// What the sidebar can select: a main screen, one doctor check, or one privacy permission list.
enum SidebarItem: Hashable {
    case screen(MainScreen)
    case check(String)
    case permission(String)
}
