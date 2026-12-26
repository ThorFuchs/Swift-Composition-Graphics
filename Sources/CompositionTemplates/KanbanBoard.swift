// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// A Kanban board: pieces of work as cards, in one column for each state.
///
/// The columns stand side by side and are equally wide and high, so that a full column stands out.
/// Every heading shows how many cards its column holds. Cards keep the order they are given in.
///
/// ```json
/// { "schemaVersion": 1,
///   "kanban": {
///     "columns": ["Ideas", "Recording", "Published"],
///     "cards": [ { "column": "Ideas", "card": "Night trains" },
///                { "column": "Recording", "card": "Ferry captains", "assignee": "Mia",
///                  "ticket": "POD-6", "priority": "high" } ] },
///   "frame": { "width": 640, "height": 320, "unit": "pt" } }
/// ```
public struct KanbanBoard: Sendable, Equatable {
    /// How urgent a card is.
    public enum Priority: String, Sendable, CaseIterable {
        /// More urgent than ``high``.
        case veryHigh
        /// More urgent than most.
        case high
        /// Less urgent than most.
        case low
        /// Less urgent than ``low``.
        case veryLow
    }

    /// One piece of work.
    public struct Card: Sendable, Equatable {
        /// The state the work is in: one of ``KanbanBoard/columns``.
        public var column: String
        /// The piece of work. Each stands on the board once.
        public var card: String
        /// Who works on it.
        public var assignee: String?
        /// Its number elsewhere.
        public var ticket: String?
        /// How urgent it is.
        public var priority: Priority?

        /// A card in `column`.
        public init(column: String, card: String, assignee: String? = nil, ticket: String? = nil, priority: Priority? = nil) {
            self.column = column; self.card = card; self.assignee = assignee; self.ticket = ticket; self.priority = priority
        }
    }

    /// The title above the board.
    public var title: String?
    /// The BCP 47 tag that selects the words for the priority: English, German or French.
    public var locale: String?
    /// The columns from left to right, including empty ones.
    public let columns: [String]
    /// The cards, from top to bottom in each column.
    public let cards: [Card]

    /// The most columns and cards a board admits.
    public static let maximumColumns = 24, maximumCards = 500
    /// The narrowest a column gets, in points. A board that needs more room is wider than its frame.
    public static let minimumColumnWidth = 132.0
    static let gap = 12.0

    // MARK: Decoding

    /// Reads the `kanban` object of a document.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/kanban", board = try DataTable.object(wire, ["title", "locale", "columns", "cards"], at)
        title = try DataTable.optionalText(board["title"], at + "/title")
        locale = try DataTable.optionalText(board["locale"], at + "/locale")
        let rows = try DataTable.array(board, "cards", at)
        guard (1...Self.maximumCards).contains(rows.count) else { throw CompositionError(.schema, "kanban.cards.count", pointer: at + "/cards") }
        cards = try rows.enumerated().map { try Self.card($1, at + "/cards/\($0)") }
        var names: Set<String> = []
        for (index, card) in cards.enumerated() where !names.insert(card.card).inserted {
            throw CompositionError(.semantic, "kanban.card.duplicate", pointer: at + "/cards/\(index)/card")
        }
        var known: Set<String> = []
        if board["columns"] != nil {
            columns = try DataTable.array(board, "columns", at).enumerated().map { index, value in
                let pointer = at + "/columns/\(index)", name = try DataTable.text(value, pointer)
                guard known.insert(name).inserted else { throw CompositionError(.semantic, "kanban.column.duplicate", pointer: pointer) }
                return name
            }
            if let index = cards.firstIndex(where: { !known.contains($0.column) }) {
                throw CompositionError(.semantic, "kanban.column.unknown", pointer: at + "/cards/\(index)/column")
            }
        } else {
            columns = cards.map(\.column).filter { known.insert($0).inserted }
        }
        guard (1...Self.maximumColumns).contains(columns.count) else { throw CompositionError(.schema, "kanban.columns.count", pointer: at + "/columns") }
    }

    private static func card(_ wire: JSONValue, _ at: String) throws -> Card {
        let o = try DataTable.object(wire, ["column", "card", "assignee", "ticket", "priority"], at)
        var card = Card(column: try DataTable.text(o["column"], at + "/column"), card: try DataTable.text(o["card"], at + "/card"),
                        assignee: try DataTable.optionalText(o["assignee"], at + "/assignee"),
                        ticket: try DataTable.optionalText(o["ticket"], at + "/ticket"))
        if let value = o["priority"] {
            guard let priority = value.string.flatMap(Priority.init(rawValue:)) else {
                throw CompositionError(.schema, "kanban.priority", pointer: at + "/priority")
            }
            card.priority = priority
        }
        return card
    }

    // MARK: Lowering

    /// The width the board needs so that no column is narrower than ``minimumColumnWidth``.
    var minimumWidth: Double { Double(columns.count) * Self.minimumColumnWidth + Double(columns.count - 1) * Self.gap }

    var element: Node {
        let language = NumberText(locale: locale).language
        let trays = columns.map { name in
            let cards = cards.filter { $0.column == name }
            let heading = Node("Row", ["gap": 2, "align": "start"], [
                Self.words(name, ["size": "sm", "weight": "semibold", "flex": 1]),
                Node("Text", ["value": .text(String(cards.count)), "size": "sm", "color": "secondary"]),
            ])
            return Node("Col", ["gap": 2, "padding": .points(10), "radius": "lg", "background": "surface-secondary"],
                        [heading] + cards.map { Self.card($0, language) })
        }
        let board = Node("Grid", ["columns": .number(Double(columns.count)), "gap": .points(Self.gap)], trays)
        guard let title else { return board }
        return Node("Col", ["gap": 3], [Node("Title", ["value": .text(DataTable.literal(title)), "size": "sm"]), board])
    }

    private static func card(_ card: Card, _ language: String) -> Node {
        var parts = [words(card.card, ["size": "sm"])]
        if let priority = card.priority {
            let color: Attr = switch priority { case .veryHigh: "danger"; case .high: "warning"; case .low, .veryLow: "secondary" }
            let icon: Attr = switch priority { case .veryHigh, .high: "arrow-up"; case .low, .veryLow: "arrow-down" }
            parts.append(Node("Row", ["gap": 1, "align": "center"], [
                Node("Icon", ["name": icon, "size": "xs", "color": color]),
                Node("Caption", ["value": .text(word(priority, language)), "color": color]),
            ]))
        }
        // Side by side while both fit, one below the other in a narrow column.
        let facts = [card.ticket, card.assignee].compactMap { $0 }
        if !facts.isEmpty {
            parts.append(Node("Row", ["wrap": "wrap", "gap": 2, "rowGap": 0, "justify": "between"], facts.map { Node("Caption", ["value": .text(DataTable.literal($0))]) }))
        }
        return Node("Col", ["gap": 1, "padding": .points(10), "radius": "md", "background": "surface-elevated", "border": 1], parts)
    }

    static func words(_ text: String, _ attributes: [String: Attr]) -> Node {
        Node("Text", attributes.merging(["value": .text(DataTable.literal(text))]) { $1 })
    }

    static func word(_ priority: Priority, _ language: String) -> String {
        switch language {
        case "de": switch priority { case .veryHigh: "Sehr hoch"; case .high: "Hoch"; case .low: "Niedrig"; case .veryLow: "Sehr niedrig" }
        case "fr": switch priority { case .veryHigh: "Très haute"; case .high: "Haute"; case .low: "Basse"; case .veryLow: "Très basse" }
        default: switch priority { case .veryHigh: "Very high"; case .high: "High"; case .low: "Low"; case .veryLow: "Very low" }
        }
    }
}

extension ProfileTemplates {
    /// Lowers a board to a widget tree. It is as wide as the frame, or wider if the columns or their names need it.
    public func lower(_ board: KanbanBoard, frame: CompositionFrame) -> Result {
        let padding = frame.padding?.doubleValue ?? 0
        let root = Node("Box", ["padding": .points(padding), "background": "surface"], [finish == .refined ? board.refined : board.element])
        return Result(element: root.element, markup: root.markup, width: max(frame.width.doubleValue ?? 480, board.minimumWidth + 2 * padding),
                      notes: [], limitations: [], fitCode: "kanban.fit", widens: true)
    }
}
