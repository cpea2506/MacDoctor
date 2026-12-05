import Foundation

/// What a remove button does, which decides its verb everywhere in the app.
public enum RemovalKind: Sendable {
    /// Goes to the Trash and can be put back.
    case trash
    /// Gone for good.
    case delete
    /// An entry is reset or removed, with nothing to put back from the Trash.
    case remove
}

/// One wording for every remove button, its confirmation dialog and its result, so the same action
/// never reads three different ways. Pages build one of these and use its strings.
public struct RemovalWording: Sendable {
    public let kind: RemovalKind
    /// "“Slack”", "3 items", "12 items (640 MB)" or "56 entries".
    public let subject: String

    public init(_ kind: RemovalKind, subject: String) {
        self.kind = kind
        self.subject = subject
    }

    /// One item by name, otherwise a count and a noun, with the size in brackets when known.
    public static func subject(
        name: String? = nil,
        count: Int,
        singular: String = "item",
        plural: String = "items",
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

    /// The confirm button in the dialog: the bare verb.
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

    /// First line of the dialog message: what happens, and whether it can be undone.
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

    /// The dialog message: the outcome, then the page's own details.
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
