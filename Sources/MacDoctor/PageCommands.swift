import SwiftUI

struct PageCommands: Commands {
    @FocusedValue(\.pageActions) private var actions

    var body: some Commands {
        CommandMenu("Page") {
            Button(actions?.scanTitle ?? "Refresh") { PageCommand.scan.send() }
                .keyboardShortcut("r")
                .disabled(actions?.canScan != true)
            Button("Show in Finder") { PageCommand.showInFinder.send() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(actions?.canShowInFinder != true)
            Divider()
            Button(actions?.destructiveTitle ?? "Move to Trash") { PageCommand.destructive.send() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(actions?.canDestructive != true)
        }
    }
}
