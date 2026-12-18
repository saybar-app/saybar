import Foundation

/// What the category chip shows.
enum ChipState: Equatable {
    case sorting
    case inbox
    case filed(Category)

    var name: String {
        switch self {
        case .sorting: Strings.Toast.sorting
        case .inbox: Strings.Toast.inbox
        case .filed(let category): category.displayName
        }
    }

    /// `nil` for Inbox and while sorting.
    var categoryID: UUID? {
        if case .filed(let category) = self { category.id } else { nil }
    }
}

/// A related note in a different category, for the toast's "Related to …" line.
struct RelatedNote: Equatable {
    let noteID: UUID
    let text: String
    let categoryName: String
}

/// A button on a message toast, such as "Open Settings".
struct ToastAction: Equatable {
    let id = UUID()
    let title: String
    let perform: () -> Void

    static func == (lhs: ToastAction, rhs: ToastAction) -> Bool {
        lhs.id == rhs.id
    }
}

enum ToastPauseReason: Hashable {
    case hover
    case picker
    case drag
}

struct ToastItem: Identifiable, Equatable {
    let id = UUID()
    /// `nil` for a plain message, such as a save failure.
    let noteID: UUID?
    var text: String
    var chip: ChipState
    var related: RelatedNote?
    var timer: ToastTimer
    var pauseReasons: Set<ToastPauseReason> = []
    var action: ToastAction?

    var isNote: Bool { noteID != nil }
}
