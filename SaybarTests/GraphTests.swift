import AppKit
import SwiftUI
import Foundation
import Testing
@testable import Saybar

struct GraphBuilderTests {
    let travel = Category(id: UUID(), name: "Travel", colorIndex: 2, createdAt: .now, createdBy: .ai)
    let shopping = Category(id: UUID(), name: "Shopping", colorIndex: 4, createdAt: .now, createdBy: .ai)
    let unused = Category(id: UUID(), name: "Unused", colorIndex: 1, createdAt: .now, createdBy: .user)

    func note(_ text: String) -> Note {
        Note(id: UUID(), text: text, createdAt: .now, updatedAt: .now, source: .typed, embedding: nil, keywords: nil, deletedAt: nil)
    }

    @Test func hubsOnlyForCategoriesWithVisibleNotes() {
        let flights = note("Flights")
        let data = GraphBuilder.build(
            notes: [flights],
            categories: [travel, shopping, unused],
            assignments: [flights.id: [NoteCategory(noteID: flights.id, categoryID: travel.id, isPrimary: true, origin: .ai)]],
            links: []
        )
        #expect(data.nodes.filter(\.isCategory).map(\.id) == [.category(travel.id)])
        #expect(data.nodes.count == 2)
    }

    @Test func notesAreTintedByTheirPrimaryCategoryAndInboxNotesAreNeutral() {
        let flights = note("Flights")
        let milk = note("Milk")
        let data = GraphBuilder.build(
            notes: [flights, milk],
            categories: [travel],
            assignments: [flights.id: [NoteCategory(noteID: flights.id, categoryID: travel.id, isPrimary: true, origin: .ai)]],
            links: []
        )
        let flightsNode = data.nodes[data.index(of: .note(flights.id))!]
        let milkNode = data.nodes[data.index(of: .note(milk.id))!]
        #expect(flightsNode.kind == .note(colorIndex: 2))
        #expect(milkNode.kind == .note(colorIndex: nil))
    }

    @Test func membershipEdgesForEveryFilingAndOneNoteInSeveralCategories() {
        let tripod = note("Tripod")
        let data = GraphBuilder.build(
            notes: [tripod],
            categories: [travel, shopping],
            assignments: [tripod.id: [
                NoteCategory(noteID: tripod.id, categoryID: shopping.id, isPrimary: true, origin: .ai),
                NoteCategory(noteID: tripod.id, categoryID: travel.id, isPrimary: false, origin: .ai),
            ]],
            links: []
        )
        #expect(data.edges.count == 2)
        #expect(data.edges.contains { $0.kind == .membership(isPrimary: true) && data.nodes[$0.b].id == .category(shopping.id) })
        #expect(data.edges.contains { $0.kind == .membership(isPrimary: false) && data.nodes[$0.b].id == .category(travel.id) })
    }

    @Test func linksBetweenVisibleNotesKeepTheirStyle() {
        let a = note("a"), b = note("b"), hidden = note("hidden")
        let links = [
            Link(noteAID: a.id, noteBID: b.id, origin: .ai, score: 0.4, status: .suggested),
            Link(noteAID: a.id, noteBID: hidden.id, origin: .user, score: nil, status: .confirmed),
        ]
        let data = GraphBuilder.build(notes: [a, b], categories: [], assignments: [:], links: links)
        #expect(data.edges.map(\.kind) == [.suggested])

        let confirmed = [Link(noteAID: a.id, noteBID: b.id, origin: .ai, score: 0.4, status: .confirmed)]
        #expect(GraphBuilder.build(notes: [a, b], categories: [], assignments: [:], links: confirmed).edges.map(\.kind) == [.confirmed])
    }

    @Test func dismissedLinksAreNotDrawn() {
        let a = note("a"), b = note("b")
        let links = [Link(noteAID: a.id, noteBID: b.id, origin: .user, score: 0.4, status: .dismissed)]
        #expect(GraphBuilder.build(notes: [a, b], categories: [], assignments: [:], links: links).edges.isEmpty)
    }
}

struct ForceLayoutTests {
    @Test func coolsToRestWithinItsTicks() {
        var layout = ForceLayout(positions: [SIMD2(0, 0), SIMD2(1, 0)], charges: [-30, -30], springs: [], ticks: 50)
        var ticks = 0
        while !layout.isSettled {
            layout.tick()
            ticks += 1
        }
        #expect(ticks <= 51)
    }

    @Test func repulsionPushesUnlinkedNodesApart() {
        var layout = ForceLayout(positions: [SIMD2(-1, 0), SIMD2(1, 0)], charges: [-30, -30], springs: [])
        layout.run()
        let p = layout.positions
        #expect(abs(p[0].x - p[1].x) > 10)
    }

    @Test func springsHoldLinkedNodesNearTheirLength() {
        let spring = ForceLayout.Spring(a: 0, b: 1, length: 50, stiffness: 1)
        var layout = ForceLayout(positions: [SIMD2(-200, 0), SIMD2(200, 0)], charges: [-1, -1], springs: [spring])
        layout.run()
        let p = layout.positions
        let distance = ((p[0].x - p[1].x) * (p[0].x - p[1].x) + (p[0].y - p[1].y) * (p[0].y - p[1].y)).squareRoot()
        #expect(distance > 30 && distance < 90)
    }

    @Test func coincidentNodesSeparateWithoutNaN() {
        var layout = ForceLayout(positions: Array(repeating: SIMD2(5, 5), count: 20), charges: Array(repeating: -30, count: 20), springs: [])
        layout.run()
        #expect(layout.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        #expect(Set(layout.positions.map { "\(Int($0.x)),\(Int($0.y))" }).count > 1)
    }

    @Test func barnesHutMatchesExactRepulsionForASmallGraph() {
        // With few nodes every cell is a leaf, so the result is exact and stays symmetric.
        var layout = ForceLayout(positions: [SIMD2(-10, 0), SIMD2(10, 0), SIMD2(0, 10)], charges: [-30, -30, -30], springs: [])
        layout.run()
        let p = layout.positions
        #expect(abs(p[0].x + p[1].x) < 0.001)
        #expect(abs(p[0].y - p[1].y) < 0.001)
    }
}

struct GraphLayoutPlannerTests {
    func graph(notes: Int) -> GraphData {
        let hub = UUID()
        var data = GraphData(nodes: [GraphNode(id: .category(hub), kind: .category(name: "Hub", colorIndex: 0, noteCount: notes))])
        for _ in 0..<notes {
            data.edges.append(GraphEdge(a: data.nodes.count, b: 0, kind: .membership(isPrimary: true)))
            data.nodes.append(GraphNode(id: .note(UUID()), kind: .note(colorIndex: 0)))
        }
        return data
    }

    @Test func newNotesStartNearTheirHub() {
        let data = graph(notes: 5)
        let plan = GraphLayoutPlanner.plan(for: data, cached: [data.nodes[0].id: SIMD2(300, 300)])
        for index in 1..<data.nodes.count {
            let offset = plan.start[index] - SIMD2(300, 300)
            #expect((offset * offset).sum().squareRoot() < 60)
        }
        #expect(!plan.isUnchanged)
    }

    @Test func knownPositionsAreKeptAndAFullyKnownGraphNeedsNoLayout() {
        let data = graph(notes: 3)
        var cached: [GraphNodeID: SIMD2<Double>] = [:]
        for (index, node) in data.nodes.enumerated() { cached[node.id] = SIMD2(Double(index), 0) }
        let plan = GraphLayoutPlanner.plan(for: data, cached: cached)
        #expect(plan.isUnchanged)
        #expect(plan.start == data.nodes.indices.map { SIMD2(Double($0), 0) })
    }

    @Test func addingOneNoteToALargeGraphIsAGentleAdjustment() {
        let data = graph(notes: 40)
        var cached: [GraphNodeID: SIMD2<Double>] = [:]
        for node in data.nodes.dropLast() { cached[node.id] = SIMD2(0, 0) }
        let plan = GraphLayoutPlanner.plan(for: data, cached: cached)
        #expect(plan.isIncremental)
        #expect(!plan.isUnchanged)
    }

    @Test func settlesEveryNodeToAFinitePosition() {
        let data = graph(notes: 30)
        let positions = GraphLayoutPlanner.settle(GraphLayoutPlanner.plan(for: data, cached: [:]))
        #expect(positions.count == data.nodes.count)
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite })
    }
}

struct NotesModelGraphTests {
    @Test func graphFollowsTheScopeAndHubClicksFilter() throws {
        let store = try NoteStore.inMemory()
        let model = NotesModel(store: store, processor: NoteProcessor(store: store))
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        let flights = try store.createNote(text: "Flights", source: .typed)
        _ = try store.createNote(text: "Milk", source: .typed)
        try store.applySorting(noteID: flights.id, primary: travel.id, secondary: [])
        model.reload()

        #expect(model.graphData.nodes.count == 3)
        model.showCategory(travel.id)
        #expect(model.scope == .category(travel.id))
        #expect(model.graphData.nodes.count == 2)
    }

    @Test func draggingOneNoteOntoAnotherLinksThem() throws {
        let store = try NoteStore.inMemory()
        let model = NotesModel(store: store, processor: NoteProcessor(store: store))
        let a = try store.createNote(text: "a", source: .typed)
        let b = try store.createNote(text: "b", source: .typed)
        model.reload()
        model.linkNotes(a.id, b.id)
        let link = try #require(try store.link(between: a.id, and: b.id))
        #expect(link.origin == .user)
        #expect(link.status == .confirmed)
        #expect(model.graphData.edges.map(\.kind) == [.confirmed])
    }
}

struct GraphViewLabelTests {
    @Test func categoryNamesKeepTheirFullSizeAtAnyZoom() {
        let hub = UUID()
        let data = GraphData(
            nodes: [
                GraphNode(id: .category(hub), kind: .category(name: "studio", colorIndex: 0, noteCount: 1)),
                GraphNode(id: .note(UUID()), kind: .note(colorIndex: 0)),
            ],
            edges: [GraphEdge(a: 1, b: 0, kind: .membership(isPrimary: true))]
        )
        let view = GraphView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        view.apply(data, positions: [SIMD2(0, 0), SIMD2(40, 0)], animated: false)
        let needed = GraphView.labelSize("studio")
        for factor in [1.0, 3.0, 3.0, 0.1] {
            view.zoom(by: factor, around: CGPoint(x: 200, y: 150))
            let size = view.labelSizeOnScreen(forCategory: hub)
            #expect(abs((size?.width ?? 0) - needed.width) < 0.5, "at zoom step \(factor)")
            #expect(abs((size?.height ?? 0) - needed.height) < 0.5, "at zoom step \(factor)")
        }
    }
}

struct GraphGeometryTests {
    @Test func hubsGrowWithTheirNotesWithinTwentyTwoToFortyFourPoints() {
        let sizes = [1, 2, 5, 10, 40, 400].map { GraphGeometry.hubDiameter(noteCount: $0, minimum: 22, maximum: 44, fullAt: 40) }
        #expect(sizes.first! >= 22 && sizes.last! == 44)
        #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(sizes.allSatisfy { $0 >= 22 && $0 <= 44 })
    }

    @Test func notesBloomNearestFirstAndAllStartWithinTheSpread() {
        let delays = GraphGeometry.entranceDelays(distances: [30, 10, 50, 20], start: 0.12, spread: 0.2)
        #expect(delays[1] == 0.12)
        #expect(abs(delays[2] - 0.32) < 1e-9)
        #expect(delays[3] < delays[0] && delays[0] < delays[2])
        #expect(GraphGeometry.entranceDelays(distances: [5], start: 0.12, spread: 0.2) == [0.12])
    }

    @Test func centringPutsTheNoteAtTheTarget() {
        let pan = GraphGeometry.pan(centring: [100, -40], at: [-180, 0], zoom: 2)
        // view point = centre + pan + world * zoom
        #expect(pan + SIMD2(100, -40) * 2 == SIMD2(-180, 0))
    }

    @Test func driftIsSmallAndDifferentPerNode() {
        let a = GraphGeometry.drift(for: 1, amplitude: 1.5, shortestPeriod: 7, longestPeriod: 11)
        let b = GraphGeometry.drift(for: 2, amplitude: 1.5, shortestPeriod: 7, longestPeriod: 11)
        #expect(a.dx <= 2 && a.dy <= 2)
        #expect(a.periodX >= 7 && a.periodX <= 11)
        #expect(a.periodX != b.periodX)
    }
}

/// each note pulled firmly to its own hub, hubs repel each other, and
/// suggested links exert no force.
struct GraphLayoutForceTests {
    func clusteredGraph(hubs: Int, notesPerHub: Int, crossSuggestions: Int) -> (GraphData, [Int: Int]) {
        var data = GraphData()
        var hubIndexes: [Int] = []
        for hub in 0..<hubs {
            hubIndexes.append(data.nodes.count)
            data.nodes.append(GraphNode(id: .category(UUID()), kind: .category(name: "H\(hub)", colorIndex: hub, noteCount: notesPerHub)))
        }
        var ownHub: [Int: Int] = [:]
        for hub in 0..<hubs {
            for _ in 0..<notesPerHub {
                let index = data.nodes.count
                ownHub[index] = hubIndexes[hub]
                data.nodes.append(GraphNode(id: .note(UUID()), kind: .note(colorIndex: hub)))
                data.edges.append(GraphEdge(a: index, b: hubIndexes[hub], kind: .membership(isPrimary: true)))
            }
        }
        let notes = Array(ownHub.keys).sorted()
        for i in 0..<crossSuggestions {
            let a = notes[(i * 7) % notes.count], b = notes[(i * 13 + notesPerHub) % notes.count]
            if a != b, ownHub[a] != ownHub[b] { data.edges.append(GraphEdge(a: a, b: b, kind: .suggested)) }
        }
        return (data, ownHub)
    }

    @Test func suggestedLinksExertNoForce() {
        let (data, _) = clusteredGraph(hubs: 2, notesPerHub: 4, crossSuggestions: 6)
        let plan = GraphLayoutPlanner.plan(for: data, cached: [:])
        let suggested = data.edges.filter { $0.kind == .suggested }.count
        #expect(suggested > 0)
        #expect(plan.springs.count == data.edges.count - suggested)
    }

    @Test func notesSettleByTheirOwnHubAndClustersStayApart() {
        let (data, ownHub) = clusteredGraph(hubs: 5, notesPerHub: 30, crossSuggestions: 60)
        let positions = GraphLayoutPlanner.settle(GraphLayoutPlanner.plan(for: data, cached: [:]))
        func distance(_ a: Int, _ b: Int) -> Double {
            let d = positions[a] - positions[b]
            return (d * d).sum().squareRoot()
        }
        let hubs = Array(Set(ownHub.values)).sorted()
        let nearOwn = ownHub.filter { note, own in hubs.allSatisfy { $0 == own || distance(note, own) < distance(note, $0) } }.count
        #expect(Double(nearOwn) / Double(ownHub.count) >= 0.95, "\(nearOwn) of \(ownHub.count) nearest their own hub")
        let reach = ownHub.map { distance($0.key, $0.value) }.sorted()[ownHub.count * 9 / 10]
        let closestHubs = hubs.flatMap { a in hubs.filter { $0 > a }.map { distance(a, $0) } }.min() ?? 0
        #expect(closestHubs > 2 * reach, "hubs \(Int(closestHubs)) apart, clusters reach \(Int(reach))")
    }
}

@MainActor
struct GraphHoverCardTests {
    @Test func aTitleThatWrapsGetsItsFullHeight() {
        let limit = NSSize(width: Tokens.Metrics.graphHoverCardMaxWidth, height: .greatestFiniteMagnitude)
        let short = NSHostingController(rootView: GraphHoverCard(title: "Milk")).sizeThatFits(in: limit)
        let long = NSHostingController(rootView: GraphHoverCard(title: "Remind me to work on the Lumen application before Friday")).sizeThatFits(in: limit)
        #expect(long.width <= Tokens.Metrics.graphHoverCardMaxWidth + 0.5)
        #expect(long.height > short.height * 1.4, "short \(short), long \(long)")
    }
}

@MainActor
struct GraphAccessibilityTests {
    @Test func everyDotIsALabelledButtonThatOpensItsNote() throws {
        let hub = UUID(), note = UUID()
        let data = GraphData(
            nodes: [
                GraphNode(id: .category(hub), kind: .category(name: "Trip", colorIndex: 0, noteCount: 1)),
                GraphNode(id: .note(note), kind: .note(colorIndex: 0)),
            ],
            edges: [GraphEdge(a: 1, b: 0, kind: .membership(isPrimary: true))]
        )
        let view = GraphView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        var opened: UUID?
        var filtered: UUID?
        view.actions = .init(
            selectNote: { opened = $0 }, selectCategory: { filtered = $0 }, link: { _, _ in },
            confirmLink: { _, _ in }, removeLink: { _, _ in },
            noteTitle: { $0 == note ? "Book the train tickets" : nil }, hoverHub: {}
        )
        view.apply(data, positions: [SIMD2(0, 0), SIMD2(40, 0)], animated: false)
        let children = try #require(view.accessibilityChildren() as? [GraphAccessibilityNode])
        #expect(children.map { $0.accessibilityLabel() } == [Strings.Notes.pageLabel("Trip", count: 1), Strings.Notes.graphNoteLabel("Book the train tickets", category: "Trip")])
        #expect(children[1].accessibilityPerformPress())
        #expect(opened == note)
        #expect(children[0].accessibilityPerformPress())
        #expect(filtered == hub)
    }
}
