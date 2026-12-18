import Foundation

nonisolated enum GraphNodeID: Hashable, Sendable {
    case category(UUID)
    case note(UUID)
}

/// A node in the graph: categories are hubs, notes hang off them.
nonisolated struct GraphNode: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case category(name: String, colorIndex: Int, noteCount: Int)
        /// `colorIndex` is the primary category's colour; nil for a note in Inbox.
        case note(colorIndex: Int?)
    }

    let id: GraphNodeID
    let kind: Kind

    var isCategory: Bool {
        if case .category = kind { true } else { false }
    }
}

nonisolated struct GraphEdge: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// A note filed under a category: solid hairline.
        case membership(isPrimary: Bool)
        /// Notes the app thinks are related: dashed, half strength.
        case suggested
        /// Notes the user linked or confirmed: solid.
        case confirmed
    }

    /// Indexes into `GraphData.nodes`.
    let a: Int
    let b: Int
    let kind: Kind

    var isNoteLink: Bool {
        if case .membership = kind { false } else { true }
    }
}

nonisolated struct GraphData: Equatable, Sendable {
    var nodes: [GraphNode] = []
    var edges: [GraphEdge] = []

    var isEmpty: Bool { nodes.isEmpty }

    func index(of id: GraphNodeID) -> Int? {
        nodes.firstIndex { $0.id == id }
    }
}

/// Builds the graph for a set of visible notes: their categories as hubs, a membership edge for
/// each filing, and links between visible notes.
nonisolated enum GraphBuilder {
    static func build(
        notes: [Note],
        categories: [Category],
        assignments: [UUID: [NoteCategory]],
        links: [Link]
    ) -> GraphData {
        let categoriesByID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        var data = GraphData()
        var noteIndex: [UUID: Int] = [:]
        var categoryIndex: [UUID: Int] = [:]

        // Hubs first, in category order, for the categories visible notes are filed under.
        var counts: [UUID: Int] = [:]
        for note in notes {
            for assignment in assignments[note.id] ?? [] where categoriesByID[assignment.categoryID] != nil {
                counts[assignment.categoryID, default: 0] += 1
            }
        }
        for category in categories {
            guard let count = counts[category.id] else { continue }
            categoryIndex[category.id] = data.nodes.count
            data.nodes.append(GraphNode(id: .category(category.id), kind: .category(name: category.displayName, colorIndex: category.colorIndex, noteCount: count)))
        }

        for note in notes {
            let primary = assignments[note.id]?.first(where: \.isPrimary).flatMap { categoriesByID[$0.categoryID] }
            noteIndex[note.id] = data.nodes.count
            data.nodes.append(GraphNode(id: .note(note.id), kind: .note(colorIndex: primary?.colorIndex)))
        }

        for note in notes {
            guard let from = noteIndex[note.id] else { continue }
            for assignment in assignments[note.id] ?? [] {
                guard let hub = categoryIndex[assignment.categoryID] else { continue }
                data.edges.append(GraphEdge(a: from, b: hub, kind: .membership(isPrimary: assignment.isPrimary)))
            }
        }

        for link in links where link.status != .dismissed {
            guard let a = noteIndex[link.noteAID], let b = noteIndex[link.noteBID] else { continue }
            data.edges.append(GraphEdge(a: a, b: b, kind: link.status == .confirmed || link.origin == .user ? .confirmed : .suggested))
        }
        return data
    }
}
