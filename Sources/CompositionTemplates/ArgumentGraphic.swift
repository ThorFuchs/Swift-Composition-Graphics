// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// An argument as a picture: a strategy house, points of equal rank, or steps that build on each other.
///
/// The document says what belongs together and what supports what. The arrangement is only a preference, so the same
/// content can be drawn as a house or as rows.
///
/// ```json
/// { "schemaVersion": 1,
///   "argument": {
///     "message": "Regular guests carry the café through the winter",
///     "units": [
///       { "id": "goal", "text": "Half of the guests come every week" },
///       { "id": "pillars", "group": "peers", "items": [
///         { "id": "menu", "title": "Menu", "text": "A new soup every day" },
///         { "id": "place", "title": "Place", "text": "Warm seats by the window" } ] } ],
///     "relations": [ { "kind": "supports", "from": "pillars", "to": "goal" } ],
///     "layout": { "prefer": "house" } },
///   "frame": { "width": 640, "height": 360, "unit": "pt" } }
/// ```
///
/// The graphic never gets higher than its frame and never cuts a text. ``ProfileTemplates/Result/alternatives`` says how
/// it gives way.
public struct ArgumentGraphic: Sendable, Equatable {
    /// One statement.
    public struct Point: Sendable, Equatable {
        /// The name that relations use. It is not drawn.
        public var id: String
        /// A few words above the text.
        public var title: String?
        /// The statement.
        public var text: String?
        /// The author's shorter wording of ``text``, for when the whole text has no room.
        public var short: String?
        /// The name of an icon beside the words.
        public var icon: String?

        /// A statement with a title, a text or both.
        public init(id: String, title: String? = nil, text: String? = nil, short: String? = nil, icon: String? = nil) {
            self.id = id; self.title = title; self.text = text; self.short = short; self.icon = icon
        }
    }

    /// How the points of a group belong together.
    public enum Grouping: String, Sendable, CaseIterable {
        /// Points of equal rank. Their order says nothing, and they all look alike.
        case peers
        /// Points in an order, from the first to the last. That one causes the next is not said.
        case steps
    }

    /// A part of the argument: one statement or a group of them.
    public enum Unit: Sendable, Equatable {
        /// One statement.
        case point(Point)
        /// Several statements that belong together.
        case group(id: String, Grouping, items: [Point])

        /// The name that relations use.
        public var id: String {
            switch self { case .point(let point): point.id; case .group(let id, _, _): id }
        }
    }

    /// What one unit does for another.
    public struct Relation: Sendable, Equatable {
        /// The meaning of a relation.
        public enum Kind: String, Sendable, CaseIterable {
            /// The first is a reason for the second.
            case supports
            /// The first makes the second possible.
            case enables
        }
        /// What the first unit does.
        public var kind: Kind
        /// The ID of the first unit.
        public var from: String
        /// The ID of the second unit.
        public var to: String

        /// A relation between two units that stand next to each other.
        public init(_ kind: Kind, from: String, to: String) { self.kind = kind; self.from = from; self.to = to }
    }

    /// Where the points of the group stand.
    public enum Arrangement: String, Sendable, CaseIterable {
        /// A goal as the roof, peers as pillars, and what carries them as the base.
        case house
        /// Peers side by side.
        case columns
        /// Peers in two or three columns, row by row.
        case grid
        /// Steps as arrows from left to right.
        case phases
        /// Steps as a staircase that goes up to the right.
        case stairs
        /// Steps as layers that become narrower towards the last.
        case pyramid
        /// Peers or steps below each other.
        case rows

        /// The groups that the arrangement can show.
        public var groupings: [Grouping] {
            switch self {
            case .house, .columns, .grid: [.peers]
            case .phases, .stairs, .pyramid: [.steps]
            case .rows: [.peers, .steps]
            }
        }
    }

    /// The title above the graphic.
    public var title: String?
    /// The statement of the whole graphic, in a sentence.
    public var message: String?
    /// The BCP 47 tag that selects the words for the relations: English, German or French.
    public var locale: String?
    /// The parts from top to bottom. One of them is a group.
    public let units: [Unit]
    /// What the units do for each other.
    public let relations: [Relation]
    /// The preferred arrangement: the one of the document, or columns, a grid or phases.
    public let arrangement: Arrangement
    /// The smallest and the preferred size of the points' text, in points.
    public let fontSize: ClosedRange<Double>

    /// The most units of a graphic and points of its group.
    public static let maximumUnits = 6, maximumItems = 8
    /// The most pillars of a house.
    public static let maximumPillars = 6
    /// The sizes that text can have, in points.
    public static let fontSizes = [10.0, 12, 14, 16, 18, 20]
    static let sizeNames = ["2xs", "xs", "sm", "md", "lg", "xl"]

    // MARK: Decoding

    /// Reads the `argument` object of a document.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/argument"
        let argument = try DataTable.object(wire, ["title", "message", "locale", "units", "relations", "layout"], at)
        title = try DataTable.optionalText(argument["title"], at + "/title")
        message = try DataTable.optionalText(argument["message"], at + "/message")
        locale = try DataTable.optionalText(argument["locale"], at + "/locale")

        let parts = try DataTable.array(argument, "units", at)
        guard (1...Self.maximumUnits).contains(parts.count) else { throw CompositionError(.schema, "argument.units.count", pointer: at + "/units") }
        var ids: Set<String> = []
        units = try parts.enumerated().map { try Self.unit($1, at + "/units/\($0)", &ids) }
        let groups = units.compactMap { unit -> (grouping: Grouping, count: Int)? in
            if case .group(_, let grouping, let items) = unit { (grouping, items.count) } else { nil }
        }
        guard groups.count == 1, let group = groups.first else { throw CompositionError(.semantic, "argument.group.count", pointer: at + "/units") }

        let places = Dictionary(uniqueKeysWithValues: units.enumerated().map { ($1.id, $0) })
        var linked: Set<Int> = []
        relations = try argument["relations"] == nil ? [] : DataTable.array(argument, "relations", at).enumerated().map { index, value in
            let at = at + "/relations/\(index)", relation = try Self.relation(value, at)
            guard let from = places[relation.from] else { throw CompositionError(.semantic, "argument.relation.unknown", pointer: at + "/from") }
            guard let to = places[relation.to] else { throw CompositionError(.semantic, "argument.relation.unknown", pointer: at + "/to") }
            guard abs(from - to) == 1 else { throw CompositionError(.semantic, "argument.relation.notAdjacent", pointer: at) }
            guard linked.insert(min(from, to)).inserted else { throw CompositionError(.semantic, "argument.relation.duplicate", pointer: at) }
            return relation
        }

        let layout = try argument["layout"].map { try DataTable.object($0, ["prefer", "fontSize"], at + "/layout") } ?? [:]
        if let value = layout["prefer"] {
            let pointer = at + "/layout/prefer"
            guard let wanted = value.string.flatMap(Arrangement.init(rawValue:)) else { throw CompositionError(.schema, "argument.layout.prefer", pointer: pointer) }
            guard wanted.groupings.contains(group.grouping) else { throw CompositionError(.semantic, "argument.layout.group", pointer: pointer) }
            arrangement = wanted
        } else {
            arrangement = switch group.grouping { case .peers: group.count <= 4 ? .columns : .grid; case .steps: .phases }
        }
        fontSize = try Self.fontSize(layout["fontSize"], at + "/layout/fontSize")
        guard arrangement != .house || (isHouse && group.count <= Self.maximumPillars) else {
            throw CompositionError(.semantic, "argument.layout.house", pointer: at + "/layout/prefer")
        }
    }

    private static func unit(_ wire: JSONValue, _ at: String, _ ids: inout Set<String>) throws -> Unit {
        guard wire.object?["group"] != nil else { return .point(try point(wire, at, &ids)) }
        let o = try DataTable.object(wire, ["id", "group", "items"], at)
        guard let grouping = o["group"]?.string.flatMap(Grouping.init(rawValue:)) else { throw CompositionError(.schema, "argument.group", pointer: at + "/group") }
        let id = try identifier(o["id"], at, &ids), items = try DataTable.array(o, "items", at)
        guard (2...maximumItems).contains(items.count) else { throw CompositionError(.schema, "argument.items.count", pointer: at + "/items") }
        return .group(id: id, grouping, items: try items.enumerated().map { try point($1, at + "/items/\($0)", &ids) })
    }

    private static func point(_ wire: JSONValue, _ at: String, _ ids: inout Set<String>) throws -> Point {
        let o = try DataTable.object(wire, ["id", "title", "text", "short", "icon"], at)
        let point = Point(id: try identifier(o["id"], at, &ids), title: try DataTable.optionalText(o["title"], at + "/title"),
                          text: try DataTable.optionalText(o["text"], at + "/text"), short: try DataTable.optionalText(o["short"], at + "/short"), icon: try DataTable.optionalText(o["icon"], at + "/icon"))
        guard point.title != nil || point.text != nil else { throw CompositionError(.schema, "required", pointer: at + "/text") }
        guard point.short == nil || point.text != nil else { throw CompositionError(.semantic, "argument.short", pointer: at + "/short") }
        return point
    }

    private static func identifier(_ value: JSONValue?, _ at: String, _ ids: inout Set<String>) throws -> String {
        let id = try DataTable.text(value, at + "/id")
        guard ids.insert(id).inserted else { throw CompositionError(.semantic, "argument.id.duplicate", pointer: at + "/id") }
        return id
    }

    private static func relation(_ wire: JSONValue, _ at: String) throws -> Relation {
        let o = try DataTable.object(wire, ["kind", "from", "to"], at)
        guard let kind = o["kind"]?.string.flatMap(Relation.Kind.init(rawValue:)) else { throw CompositionError(.schema, "argument.relation.kind", pointer: at + "/kind") }
        return Relation(kind, from: try DataTable.text(o["from"], at + "/from"), to: try DataTable.text(o["to"], at + "/to"))
    }

    static func fontSize(_ wire: JSONValue?, _ at: String) throws -> ClosedRange<Double> {
        let o = try wire.map { try DataTable.object($0, ["minimum", "preferred"], at) } ?? [:]
        func size(_ key: String) throws -> Double? {
            guard let value = o[key] else { return nil }
            guard let size = value.number?.doubleValue, fontSizes.contains(size) else { throw CompositionError(.schema, "argument.fontSize", pointer: at + "/" + key) }
            return size
        }
        let minimum = try size("minimum"), preferred = try size("preferred")
        let high = preferred ?? max(14, minimum ?? 0), low = minimum ?? min(12, high)
        guard low <= high else { throw CompositionError(.semantic, "argument.fontSize.order", pointer: at + "/minimum") }
        return low...high
    }

    /// Whether the relations say what a house shows: a goal, the peers that support it, and below them what carries each layer.
    private var isHouse: Bool {
        guard units.count >= 2, case .point = units[0], case .group(_, .peers, _) = units[1], relations.count == units.count - 1 else { return false }
        let ids = units.map(\.id)
        return relations.allSatisfy { relation in
            guard let from = ids.firstIndex(of: relation.from), let to = ids.firstIndex(of: relation.to) else { return false }
            return from == to + 1 && (to > 0 || relation.kind == .supports)
        }
    }

    // MARK: Lowering

    /// One way to draw the graphic.
    struct Attempt: Equatable {
        var arrangement: Arrangement
        /// Whether points with a short wording show it. All of them do, so that no point looks more important.
        var short: Bool
        /// The name of the text size.
        var size: String
    }

    /// The ways to draw the graphic, in the order of preference: smaller text before the short wording, and
    /// that before rows in place of the preferred arrangement.
    var attempts: [Attempt] {
        let sizes = zip(Self.fontSizes, Self.sizeNames).filter { fontSize.contains($0.0) }.map(\.1).reversed()
        let points = units.flatMap { unit in
            switch unit { case .point(let point): [point]; case .group(_, _, let items): items }
        }
        let wordings = points.contains { $0.short != nil } ? [false, true] : [false]
        return (arrangement == .rows ? [.rows] : [arrangement, .rows]).flatMap { arrangement in
            wordings.flatMap { short in sizes.map { Attempt(arrangement: arrangement, short: short, size: $0) } }
        }
    }

    /// Lowers the argument to `width` points.
    func element(_ attempt: Attempt, width: Double) -> Node {
        var parts: [Node] = []
        // The message is what the graphic says, so it is the heading, and the title stands above it.
        if let message {
            if let title { parts.append(Node("Caption", ["value": .text(DataTable.literal(title))])) }
            parts.append(Node("Title", ["value": .text(DataTable.literal(message)), "size": "sm"]))
        } else if let title {
            parts.append(Node("Title", ["value": .text(DataTable.literal(title)), "size": "sm"]))
        }
        let body = attempt.arrangement == .house ? house(attempt, width) : stack(attempt, width)
        guard !parts.isEmpty else { return body }
        return Node("Col", ["gap": 3], [Node("Col", ["gap": 0.5], parts), body])
    }

    private func house(_ attempt: Attempt, _ width: Double) -> Node {
        let layers = units.enumerated().map { index, unit in
            switch unit {
            case .point(let point) where index == 0:
                Node("Col", ["gap": 0], [
                    Self.drawing(width: width, height: Self.gable, "0,\(Self.gable) \(width / 2),0 \(width),\(Self.gable)"),
                    Node("Box", ["padding": .literal(.object([("x", .string("16px")), ("bottom", .string("12px")), ("top", .string("2px"))])), "background": "accent-soft"],
                         [Self.statement(point, attempt, centered: true)]),
                ])
            case .point(let point): Self.box(point, attempt, background: "accent-soft", radius: "none", centered: true)
            case .group(_, _, let items):
                Node("Grid", ["columns": .number(Double(items.count)), "gap": .points(Self.gap)],
                     items.map { Self.box($0, attempt, background: "surface-secondary", radius: "none", centered: true) })
            }
        }
        return Node("Col", ["gap": .points(6)], layers)
    }

    /// The units below each other, with a word for every relation.
    private func stack(_ attempt: Attempt, _ width: Double) -> Node {
        var parts: [Node] = []
        for (index, unit) in units.enumerated() {
            if index > 0, let relation = relations.first(where: { Set([$0.from, $0.to]) == [units[index - 1].id, unit.id] }) {
                parts.append(link(relation, upwards: relation.from == unit.id))
            }
            switch unit {
            case .point(let point): parts.append(Self.box(point, attempt, background: "accent-soft", radius: "lg", centered: false))
            case .group(_, let grouping, let items): parts.append(Self.group(items, grouping, attempt, width))
            }
        }
        return parts.count == 1 ? parts[0] : Node("Col", ["gap": .points(8)], parts)
    }

    private func link(_ relation: Relation, upwards: Bool) -> Node {
        let many = units.contains { if case .group(relation.from, _, _) = $0 { true } else { false } }
        return Node("Row", ["gap": 1, "align": "center", "justify": "center"], [
            Node("Icon", ["name": upwards ? "arrow-up" : "arrow-down", "size": "xs", "color": "secondary"]),
            Node("Caption", ["value": .text(Self.word(relation.kind, many: many, NumberText(locale: locale).language)), "size": "sm"]),
        ])
    }

    static func word(_ kind: Relation.Kind, many: Bool, _ language: String) -> String {
        switch kind {
        case .supports: DataTable.word(language, many ? "support" : "supports", de: many ? "stützen" : "stützt", fr: many ? "soutiennent" : "soutient")
        case .enables: DataTable.word(language, many ? "enable" : "enables", de: many ? "ermöglichen" : "ermöglicht", fr: many ? "permettent" : "permet")
        }
    }

    // MARK: Groups

    static let gap = 10.0, gable = 30.0, chevron = 28.0, rise = 22.0

    private static func group(_ items: [Point], _ grouping: Grouping, _ attempt: Attempt, _ width: Double) -> Node {
        func card(_ point: Point) -> Node { box(point, attempt, background: "surface-secondary", radius: "lg", centered: false) }
        let count = Double(items.count)
        switch attempt.arrangement {
        case .house, .columns:
            return Node("Grid", ["columns": .number(count), "gap": .points(gap)], items.map(card))
        case .grid:
            return Node("Grid", ["columns": .number(items.count == 4 || items.count == 2 ? 2 : 3), "gap": .points(gap)], items.map(card))
        case .rows:
            return Node("Col", ["gap": .points(6)], grouping == .peers ? items.map(card) : items.enumerated().map { index, point in
                Node("Row", ["gap": 3, "align": "start", "padding": .points(10), "radius": "lg", "background": "surface-secondary"], [
                    number(index, attempt), Node("Box", ["flex": 1], [statement(point, attempt, centered: false)]),
                ])
            })
        case .phases:
            let gap = 4.0, wide = (width - (count - 1) * gap) / count, tip = 10.0
            return Node("Grid", ["columns": .number(count), "gap": .points(gap)], items.enumerated().map { index, point in
                let notch = index == 0 ? "" : " \(tip),\(chevron / 2)"
                let arrow = "0,0 \(wide - tip),0 \(wide),\(chevron / 2) \(wide - tip),\(chevron) 0,\(chevron)" + notch
                return Node("Col", ["gap": 2], [
                    drawing(width: wide, height: chevron, arrow, label: number(index, attempt, centered: true)),
                    Node("Box", ["padding": .literal(.object([("left", .string("4px")), ("right", .string("8px"))]))], [statement(point, attempt, centered: false)]),
                ])
            })
        case .stairs:
            let gap = 4.0, wide = (width - (count - 1) * gap) / count
            return Node("Row", ["gap": .points(gap), "align": "end"], items.enumerated().map { index, point in
                Node("Col", ["width": .points(wide), "gap": 0], [
                    Node("Box", ["padding": .literal(.object([("x", .string("6px")), ("bottom", .string("6px"))]))], [statement(point, attempt, centered: false)]),
                    Node("Box", ["height": .points(chevron + Double(index) * rise), "padding": .literal(.object([("x", .string("6px")), ("top", .string("2px"))])),
                                 "background": "accent-soft"], [number(index, attempt)]),
                ])
            })
        case .pyramid:
            // The first step carries the others, so it is the widest and stands at the bottom.
            return Node("Col", ["gap": .points(4), "align": "center"], items.enumerated().reversed().map { index, point in
                Node("Box", ["width": .points(width * (1 - 0.6 * Double(index) / (count - 1))), "padding": .points(8), "background": "accent-soft"],
                     [number(index, attempt, centered: true), statement(point, attempt, centered: true)])
            })
        }
    }

    // MARK: Parts

    private static func box(_ point: Point, _ attempt: Attempt, background: Attr, radius: Attr, centered: Bool) -> Node {
        Node("Box", ["padding": .points(10), "radius": radius, "background": background], [statement(point, attempt, centered: centered)])
    }

    private static func statement(_ point: Point, _ attempt: Attempt, centered: Bool) -> Node {
        func words(_ text: String, _ weight: Attr) -> Node {
            Node("Text", ["value": .text(DataTable.literal(text)), "size": .text(attempt.size), "weight": weight, "textAlign": centered ? "center" : "start"])
        }
        let text = attempt.short ? point.short ?? point.text : point.text
        let all = Node("Col", ["gap": 0.5], [point.title.map { words($0, "semibold") }, text.map { words($0, "regular") }].compactMap { $0 })
        guard let icon = point.icon.map(ProfileTemplates.iconMark) else { return all }
        // Rows have room beside the icon, narrow columns only below it.
        return attempt.arrangement == .rows ? Node("Row", ["gap": .points(10), "align": "start"], [icon, Node("Box", ["flex": 1], [all])])
            : Node("Col", ["gap": .points(6)], [Node("Row", ["justify": centered ? "center" : "start"], [icon]), all])
    }

    private static func number(_ index: Int, _ attempt: Attempt, centered: Bool = false) -> Node {
        Node("Text", ["value": .text("\(index + 1)"), "size": "sm", "weight": "semibold", "color": "secondary", "textAlign": centered ? "center" : "start"])
    }

    /// A filled polygon that is as wide as its place, with an optional line of text in its middle.
    private static func drawing(width: Double, height: Double, _ points: String, label: Node? = nil) -> Node {
        var items = [Node("OverlayItem", ["x": 0, "y": 0], [Node("Shape", ["kind": "polygon", "points": .text(points), "fill": "accent-soft", "strokeWidth": 0])])]
        if let label { items.append(Node("OverlayItem", ["x": 0, "y": .number((height - 20) / 2)], [Node("Box", ["width": .points(width)], [label])])) }
        return Node("Overlay", ["width": .points(width), "height": .points(height)], items)
    }
}

extension ProfileTemplates {
    /// An icon on a round ground in the tint of the graphic.
    static func iconMark(_ name: String) -> Node {
        Node("Box", ["width": .points(32), "height": .points(32), "radius": "full", "background": "accent-22", "justify": "center", "align": "center"],
             [Node("Icon", ["name": .text(DataTable.literal(name)), "size": "md"])])
    }

    /// Lowers an argument to a widget tree as wide as the frame. The other ways to draw it are the result's
    /// ``Result/alternatives``, and the frame's height is its ``Result/maximumHeight``.
    public func lower(_ argument: ArgumentGraphic, frame: CompositionFrame) -> Result {
        let padding = frame.padding?.doubleValue ?? 0, width = frame.width.doubleValue ?? 480, height = frame.height.doubleValue
        let results = argument.attempts.map { attempt in
            let root = Node("Box", ["padding": .points(padding), "background": "surface"], [argument.element(attempt, width: width - 2 * padding)])
            var notes: [(Limitation, String)] = []
            if attempt.short { notes.append((.shortWording, "the short wording is shown, because the whole text has no room")) }
            if attempt.arrangement != argument.arrangement {
                notes.append((.otherArrangement, "rows are shown, because the arrangement \(argument.arrangement.rawValue) has no room"))
            }
            return Result(element: root.element, markup: root.markup, width: width, notes: notes.map(\.1), limitations: notes.map(\.0), maximumHeight: height)
        }
        var first = results[0]
        first.alternatives = Array(results.dropFirst())
        return first
    }
}
