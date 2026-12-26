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
        /// A number that stands large above the words, as it should be written.
        public var figure: String?
        /// What belongs to the statement, such as the initiatives of a pillar or the parts of a step.
        public var points: [String]

        /// A statement with a title, a text or both.
        public init(id: String, title: String? = nil, text: String? = nil, short: String? = nil, icon: String? = nil, figure: String? = nil, points: [String] = []) {
            self.id = id; self.title = title; self.text = text; self.short = short; self.icon = icon; self.figure = figure; self.points = points
        }
    }

    /// How the points of a group belong together.
    public enum Grouping: String, Sendable, CaseIterable {
        /// Points of equal rank. Their order says nothing, and they all look alike.
        case peers
        /// Points in the order of their importance, the most important first. They have numbers.
        case ranking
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
        /// The same as a house, but in layers without a roof.
        case layers
        /// Peers or a ranking side by side.
        case columns
        /// Peers or a ranking in two or three columns, row by row.
        case grid
        /// Steps as arrows from left to right.
        case phases
        /// Steps as a staircase that goes up to the right.
        case stairs
        /// Steps that go down to the one where it turns, and up again.
        case valley
        /// Steps as layers that become narrower towards the last.
        case pyramid
        /// Peers or steps below each other.
        case rows

        /// The groups that the arrangement can show.
        public var groupings: [Grouping] {
            switch self {
            case .house, .layers: [.peers]
            case .columns, .grid: [.peers, .ranking]
            case .phases, .stairs, .valley, .pyramid: [.steps]
            case .rows: [.peers, .ranking, .steps]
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
    /// The ID of the step that is reached, and of the one that is aimed at.
    public let current: String?, target: String?
    /// The ID of the lowest step of a valley.
    public let turn: String?
    /// The preferred arrangement: the one of the document, or columns, a grid or phases.
    public let arrangement: Arrangement
    /// The smallest and the preferred size of the points' text, in points.
    public let fontSize: ClosedRange<Double>

    /// The most units of a graphic and points of its group.
    public static let maximumUnits = 6, maximumItems = 8
    /// The most points below one statement.
    public static let maximumPoints = 6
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

        let place = units.firstIndex { if case .group = $0 { true } else { false } } ?? 0, stated = parts[place].object ?? [:]
        let steps = if case .group(_, .steps, let items) = units[place] { items.map(\.id) } else { [String]() }
        func step(_ key: String) throws -> String? {
            let at = at + "/units/\(place)/" + key
            guard let id = try DataTable.optionalText(stated[key], at) else { return nil }
            guard steps.contains(id) else { throw CompositionError(.semantic, "argument.step.unknown", pointer: at) }
            return id
        }
        (current, target, turn) = (try step("current"), try step("target"), try step("turn"))
        guard turn == nil || (turn != steps.first && turn != steps.last) else { throw CompositionError(.semantic, "argument.turn.end", pointer: at + "/units/\(place)/turn") }

        let layout = try argument["layout"].map { try DataTable.object($0, ["prefer", "fontSize"], at + "/layout") } ?? [:]
        if let value = layout["prefer"] {
            let pointer = at + "/layout/prefer"
            guard let wanted = value.string.flatMap(Arrangement.init(rawValue:)) else { throw CompositionError(.schema, "argument.layout.prefer", pointer: pointer) }
            guard wanted.groupings.contains(group.grouping) else { throw CompositionError(.semantic, "argument.layout.group", pointer: pointer) }
            arrangement = wanted
        } else {
            arrangement = switch group.grouping { case .peers, .ranking: group.count <= 4 ? .columns : .grid; case .steps: .phases }
        }
        fontSize = try Self.fontSize(layout["fontSize"], at + "/layout/fontSize")
        guard arrangement != .valley || turn != nil else { throw CompositionError(.schema, "required", pointer: at + "/units/\(place)/turn") }
        guard (arrangement != .house && arrangement != .layers) || (isHouse && group.count <= Self.maximumPillars) else {
            throw CompositionError(.semantic, "argument.layout.house", pointer: at + "/layout/prefer")
        }
    }

    private static func unit(_ wire: JSONValue, _ at: String, _ ids: inout Set<String>) throws -> Unit {
        guard wire.object?["group"] != nil else { return .point(try point(wire, at, &ids)) }
        let o = try DataTable.object(wire, ["id", "group", "items", "current", "target", "turn"], at)
        guard let grouping = o["group"]?.string.flatMap(Grouping.init(rawValue:)) else { throw CompositionError(.schema, "argument.group", pointer: at + "/group") }
        let id = try identifier(o["id"], at, &ids), items = try DataTable.array(o, "items", at)
        guard (2...maximumItems).contains(items.count) else { throw CompositionError(.schema, "argument.items.count", pointer: at + "/items") }
        return .group(id: id, grouping, items: try items.enumerated().map { try point($1, at + "/items/\($0)", &ids) })
    }

    private static func point(_ wire: JSONValue, _ at: String, _ ids: inout Set<String>) throws -> Point {
        let o = try DataTable.object(wire, ["id", "title", "text", "short", "icon", "figure", "points"], at)
        let points = try o["points"] == nil ? [] : DataTable.array(o, "points", at).enumerated().map { try DataTable.text($1, at + "/points/\($0)") }
        guard o["points"] == nil || (1...maximumPoints).contains(points.count) else { throw CompositionError(.schema, "argument.points.count", pointer: at + "/points") }
        let point = Point(id: try identifier(o["id"], at, &ids), title: try DataTable.optionalText(o["title"], at + "/title"),
                          text: try DataTable.optionalText(o["text"], at + "/text"), short: try DataTable.optionalText(o["short"], at + "/short"), icon: try DataTable.optionalText(o["icon"], at + "/icon"),
                          figure: try DataTable.optionalText(o["figure"], at + "/figure"), points: points)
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
        let body = [.house, .layers].contains(attempt.arrangement) ? house(attempt, width) : stack(attempt, width)
        guard !parts.isEmpty else { return body }
        return Node("Col", ["gap": 3], [Node("Col", ["gap": 0.5], parts), body])
    }

    private func house(_ attempt: Attempt, _ width: Double) -> Node {
        // Layers have no roof, so their parts look like the cards of the other arrangements.
        let isHouse = attempt.arrangement == .house, radius: Attr = isHouse ? "none" : "lg"
        let layers = units.enumerated().map { index, unit in
            switch unit {
            case .point(let point) where index == 0 && !isHouse: Self.box(point, attempt, background: "accent-30", radius: radius, centered: true)
            case .point(let point) where index == 0:
                Node("Col", ["gap": 0], [
                    Self.drawing(width: width, height: Self.gable, "0,\(Self.gable) \(width / 2),0 \(width),\(Self.gable)"),
                    Node("Box", ["padding": .literal(.object([("x", .string("16px")), ("bottom", .string("12px")), ("top", .string("2px"))])), "background": "accent-soft"],
                         [Self.statement(point, attempt, centered: true)]),
                ])
            case .point(let point): Self.box(point, attempt, background: "accent-soft", radius: radius, centered: true)
            case .group(_, _, let items):
                Node("Grid", ["columns": .number(Double(items.count)), "gap": .points(Self.gap)],
                     items.map { Self.box($0, attempt, background: "surface-secondary", radius: radius, centered: true) })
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
            case .group(_, let grouping, let items): parts.append(group(items, grouping, attempt, width))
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

    private func group(_ items: [Point], _ grouping: Grouping, _ attempt: Attempt, _ width: Double) -> Node {
        let count = Double(items.count), gap = Self.gap, chevron = Self.chevron
        func statement(_ point: Point, centered: Bool = false) -> Node { Self.statement(point, attempt, centered: centered) }
        /// The number of a step, and whether it is reached or aimed at.
        func number(_ index: Int, centered: Bool = false) -> Node {
            let language = NumberText(locale: locale).language, id = items[index].id
            let now = id == current ? [DataTable.word(language, "now", de: "jetzt", fr: "actuel")] : [], goal = id == target ? [DataTable.word(language, "goal", de: "Ziel", fr: "objectif")] : []
            return Self.number((["\(index + 1)"] + now + goal).joined(separator: " · "), centered: centered, stands: !(now + goal).isEmpty)
        }
        func ground(_ index: Int, _ usual: Attr = "accent-soft") -> Attr { items[index].id == current ? "accent-40" : items[index].id == target ? "accent-26" : usual }
        let cards = items.enumerated().map { index, point in
            guard grouping == .ranking else { return Self.box(point, attempt, background: "surface-secondary", radius: "lg", centered: false) }
            return Node("Box", ["padding": .points(10), "radius": "lg", "background": "surface-secondary"], [Node("Col", ["gap": 1], [number(index), statement(point)])])
        }
        switch attempt.arrangement {
        case .house, .layers, .columns:
            return Node("Grid", ["columns": .number(count), "gap": .points(gap)], cards)
        case .grid:
            return Node("Grid", ["columns": .number(items.count == 4 || items.count == 2 ? 2 : 3), "gap": .points(gap)], cards)
        case .rows:
            return Node("Col", ["gap": .points(6)], grouping == .peers ? cards : items.enumerated().map { index, point in
                Node("Row", ["gap": 3, "align": "start", "padding": .points(10), "radius": "lg", "background": ground(index, "surface-secondary")], [
                    number(index), Node("Box", ["flex": 1], [statement(point)]),
                ])
            })
        case .phases:
            let gap = 4.0, wide = (width - (count - 1) * gap) / count, tip = 10.0
            return Node("Grid", ["columns": .number(count), "gap": .points(gap)], items.enumerated().map { index, point in
                let notch = index == 0 ? "" : " \(tip),\(chevron / 2)"
                let arrow = "0,0 \(wide - tip),0 \(wide),\(chevron / 2) \(wide - tip),\(chevron) 0,\(chevron)" + notch
                return Node("Col", ["gap": 2], [
                    Self.drawing(width: wide, height: chevron, arrow, fill: ground(index), label: number(index, centered: true)),
                    Node("Box", ["padding": .literal(.object([("left", .string("4px")), ("right", .string("8px"))]))], [statement(point)]),
                ])
            })
        case .stairs, .valley:
            let lowest = attempt.arrangement == .stairs ? 0 : items.firstIndex { $0.id == turn } ?? 0
            let gap = 4.0, wide = (width - (count - 1) * gap) / count
            return Node("Row", ["gap": .points(gap), "align": "end"], items.enumerated().map { index, point in
                Node("Col", ["width": .points(wide), "gap": 0], [
                    Node("Box", ["padding": .literal(.object([("x", .string("6px")), ("bottom", .string("6px"))]))], [statement(point)]),
                    Node("Box", ["height": .points(chevron + Double(abs(index - lowest)) * Self.rise), "padding": .literal(.object([("x", .string("6px")), ("top", .string("2px"))])),
                                 "background": ground(index)], [number(index)]),
                ])
            })
        case .pyramid:
            // The first step carries the others, so it is the widest and stands at the bottom.
            return Node("Col", ["gap": .points(4), "align": "center"], items.enumerated().reversed().map { index, point in
                Node("Box", ["width": .points(width * (1 - 0.6 * Double(index) / (count - 1))), "padding": .points(8), "background": ground(index)],
                     [number(index, centered: true), statement(point, centered: true)])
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
        let figure = point.figure.map { Node("Title", ["value": .text(DataTable.literal($0)), "size": "lg", "textAlign": centered ? "center" : "start"]) }
        let size = fontSizes[sizeNames.firstIndex(of: attempt.size) ?? 2], top = Int(((size * 1.42 - 5) / 2).rounded())
        // A list reads from its dots, so it is not centered.
        let list = point.points.isEmpty ? nil : Node("Col", ["gap": .points(4), "padding": .literal(.object([("top", .string("6px"))]))], point.points.map { text in
            Node("Row", ["gap": .points(8), "align": "start"], [
                Node("Box", ["padding": .literal(.object([("top", .string("\(top)px"))]))], [Node("Box", ["width": .points(5), "height": .points(5), "radius": "full", "background": "secondary"])]),
                Node("Box", ["flex": 1], [Node("Text", ["value": .text(DataTable.literal(text)), "size": .text(attempt.size)])]),
            ])
        })
        let all = Node("Col", ["gap": 0.5], [figure, point.title.map { words($0, "semibold") }, text.map { words($0, "regular") }, list].compactMap { $0 })
        guard let icon = point.icon.map(ProfileTemplates.iconMark) else { return all }
        // Rows have room beside the icon, narrow columns only below it.
        return attempt.arrangement == .rows ? Node("Row", ["gap": .points(10), "align": "start"], [icon, Node("Box", ["flex": 1], [all])])
            : Node("Col", ["gap": .points(6)], [Node("Row", ["justify": centered ? "center" : "start"], [icon]), all])
    }

    private static func number(_ text: String, centered: Bool, stands: Bool) -> Node {
        var attributes: [String: Attr] = ["value": .text(text), "size": "sm", "weight": "semibold", "textAlign": centered ? "center" : "start"]
        // Grey is only readable on a light ground.
        if !stands { attributes["color"] = "secondary" }
        return Node("Text", attributes)
    }

    /// A filled polygon that is as wide as its place, with an optional line of text in its middle.
    private static func drawing(width: Double, height: Double, _ points: String, fill: Attr = "accent-soft", label: Node? = nil) -> Node {
        var items = [Node("OverlayItem", ["x": 0, "y": 0], [Node("Shape", ["kind": "polygon", "points": .text(points), "fill": fill, "strokeWidth": 0])])]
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
