import SwiftUI

/// The menu state of a page, kept to values SwiftUI can compare.
struct PageActions: Equatable {
    var scanTitle = "Refresh"
    var canScan = false
    var canShowInFinder = false
    var destructiveTitle: String?
    var canDestructive = false
}

extension FocusedValues {
    @Entry var pageActions: PageActions?
}

/// A request from the Page menu to the visible page.
enum PageCommand {
    case scan, showInFinder, destructive

    static let name = Notification.Name("MacDoctor.pageCommand")

    func send() {
        NotificationCenter.default.post(name: Self.name, object: self)
    }
}

extension View {
    /// Offers the page's actions to the Page menu.
    func pageActions(
        scanTitle: String = "Refresh",
        scan: (() -> Void)? = nil,
        showInFinder: (() -> Void)? = nil,
        destructiveTitle: String? = nil,
        destructive: (() -> Void)? = nil
    ) -> some View {
        focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: scanTitle, canScan: scan != nil, canShowInFinder: showInFinder != nil,
                destructiveTitle: destructiveTitle, canDestructive: destructive != nil)
        )
        .onReceive(NotificationCenter.default.publisher(for: PageCommand.name)) { note in
            switch note.object as? PageCommand {
            case .scan: scan?()
            case .showInFinder: showInFinder?()
            case .destructive: destructive?()
            case nil: break
            }
        }
    }
}
