import SwiftUI

/// The context menu item that hides items for good. It takes the paths of the selection and a
/// closure that drops them from the page at once.
struct NeverSuggestButton: View {
    let paths: [String]
    let hide: () -> Void

    var body: some View {
        Button("Never Suggest") {
            IgnoreStore.shared.add(paths)
            hide()
        }
    }
}
