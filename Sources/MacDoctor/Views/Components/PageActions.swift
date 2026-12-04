import SwiftUI

/// What the current page offers to the menu bar. The HIG asks that every toolbar item also exist as
/// a menu command, because people can hide the toolbar. Each page publishes its own actions.
struct PageActions {
    var scanTitle = "Refresh"
    var scan: (() -> Void)?
    var showInFinder: (() -> Void)?
    var destructiveTitle: String?
    var destructive: (() -> Void)?
}

extension FocusedValues {
    @Entry var pageActions: PageActions?
}
