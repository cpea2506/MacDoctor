import AppKit
import SwiftUI

/// Opens Finder at the item so its real location is visible.
func revealInFinder(_ path: String) {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
}
