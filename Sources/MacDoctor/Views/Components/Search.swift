import SwiftUI

extension Sequence {
    /// Ignores case and accents and keeps everything for an empty query, so a blank box shows all.
    func matching(_ query: String, in fields: (Element) -> [String]) -> [Element] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            return Array(self)
        }

        return filter { element in fields(element).contains { $0.localizedStandardContains(text) } }
    }
}
