import SwiftUI

/// The actions a page offers to the menu bar, because people can hide the toolbar and every
/// toolbar item must also exist as a menu command.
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
