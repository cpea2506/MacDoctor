import SwiftUI

/// The Page menu: the toolbar actions of whichever page is in front, with their shortcuts.
struct PageCommands: Commands {
    @FocusedValue(\.pageActions) private var actions

    var body: some Commands {
        CommandMenu("Page") {
            Button(actions?.scanTitle ?? "Refresh") { actions?.scan?() }
                .keyboardShortcut("r")
                .disabled(actions?.scan == nil)
            Button("Show in Finder") { actions?.showInFinder?() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(actions?.showInFinder == nil)
            Divider()
            Button(actions?.destructiveTitle ?? "Move to Trash…") {
                actions?.destructive?()
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(actions?.destructive == nil)
        }
    }
}
