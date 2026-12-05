import MacDoctorCore
import SwiftUI

extension View {
    /// Confirms only removals the Trash cannot undo, because alerts for undoable actions are
    /// discouraged. The confirm button stays plain since red would overstate the risk.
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
