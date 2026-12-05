import Foundation

/// What a remove button does, which decides its verb everywhere in the app.
public enum RemovalKind: Sendable {
    /// An item sent to the Trash, which can be put back.
    case trash
    /// A removal that cannot be undone.
    case delete
    /// A reset or removal with nothing to put back from the Trash.
    case remove
}

/// One wording for every remove button, its confirmation dialog and its result, so the same action
/// never reads three different ways. Pages build one of these and use its strings.
public struct RemovalWording: Sendable {
    public let kind: RemovalKind
    /// The subject of the sentence, such as a quoted name, a count of items or a count with a size.
    public let subject: String

    public init(_ kind: RemovalKind, subject: String) {
        self.kind = kind
        self.subject = subject
    }

    public static func subject(
        name: String? = nil, count: Int, singular: String = "item", plural: String = "items",
        size: String? = nil
    ) -> String {
        if count == 1, let name {
            return "“\(name)”"
        }

        let noun = count == 1 ? singular : plural

        return "\(count) \(noun)" + (size.map { " (\($0))" } ?? "")
    }

    /// The red button. The ellipsis is always there, because a confirmation follows.
    public var button: String {
        switch kind {
        case .trash:
            return "Move \(subject) to Trash…"
        case .delete:
            return "Delete \(subject)…"
        case .remove:
            return "Remove \(subject)…"
        }
    }

    public var dialogTitle: String {
        switch kind {
        case .trash:
            return "Move \(subject) to the Trash?"
        case .delete:
            return "Delete \(subject)?"
        case .remove:
            return "Remove \(subject)?"
        }
    }

    public var confirm: String {
        switch kind {
        case .trash:
            return "Move to Trash"
        case .delete:
            return "Delete"
        case .remove:
            return "Remove"
        }
    }

    /// The first line of the dialog message, which says whether the action can be undone.
    public var outcome: String {
        switch kind {
        case .trash:
            return "You can put it back from the Trash."
        case .delete:
            return "This cannot be undone."
        case .remove:
            return ""
        }
    }

    /// Builds the dialog message so every page states the outcome before its own details.
    public func message(_ details: String) -> String {
        [outcome, details].filter { !$0.isEmpty }.joined(separator: " ")
    }

    public var done: String {
        switch kind {
        case .trash:
            return "Moved \(subject) to the Trash."
        case .delete:
            return "Deleted \(subject)."
        case .remove:
            return "Removed \(subject)."
        }
    }

    public func failure(_ reason: String) -> String {
        switch kind {
        case .trash:
            return "Could not move \(subject) to the Trash: \(reason)"
        case .delete:
            return "Could not delete \(subject): \(reason)"
        case .remove:
            return "Could not remove \(subject): \(reason)"
        }
    }
}
