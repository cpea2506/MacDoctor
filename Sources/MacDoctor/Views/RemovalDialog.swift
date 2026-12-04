import MacDoctorCore
import SwiftUI

extension View {
    /// The one confirmation for removals that cannot be undone from the Trash. Apple says to avoid
    /// an alert for undoable actions, so moves to the Trash do not use this. The confirm button is
    /// plain, not red: the person chose the action on purpose, and the verb names what it does.
    func removalDialog(
        _ wording: RemovalWording, isPresented: Binding<Bool>, details: String,
        action: @escaping () -> Void
    ) -> some View {
        confirmationDialog(wording.dialogTitle, isPresented: isPresented, titleVisibility: .visible)
        {
            Button(wording.confirm, action: action)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(wording.message(details))
        }
    }
}
