import SwiftUI

extension Sequence {
    /// The elements where any of `fields` contains `query`, ignoring case and accents. An empty
    /// query keeps everything.
    func matching(_ query: String, in fields: (Element) -> [String]) -> [Element] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            return Array(self)
        }
        return filter { element in
            fields(element).contains { $0.localizedStandardContains(text) }
        }
    }
}
