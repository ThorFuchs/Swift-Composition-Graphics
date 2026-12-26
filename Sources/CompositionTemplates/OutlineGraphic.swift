// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// Points in words as a picture: levels, rings, groups, a hub, a cycle, people, quotes, a hierarchy, milestones,
/// a table of statements, changes, a roadmap, a portfolio, a chain of statements, reasons, choices, drivers, questions or
/// a process with what carries it.
///
/// Every form reads the same list of items, so a form can change without new data. The fields `group`, `parent` and
/// `period` say how the items belong together, and each form takes only the fields that it shows.
///
/// ```json
/// { "schemaVersion": 1,
///   "outline": {
///     "message": "Daily habits carry the rare occasions",
///     "form": "pyramid",
///     "items": [
///       { "title": "Feast", "text": "Once a month" },
///       { "title": "Dinner with friends", "text": "Every weekend" },
///       { "title": "Bread, soup, salad", "text": "Every day" } ] },
///   "frame": { "width": 640, "height": 360, "unit": "pt" } }
/// ```
///
/// The width of the frame is kept, and the height follows from the content. No text is cut:
/// ``ProfileTemplates/Result/alternatives`` says how the drawing gives way.
public struct OutlineGraphic: Sendable, Equatable {
    /// What the picture says about its items.
    public enum Form: String, Sendable, CaseIterable {
        /// Levels from top to bottom. ``Direction`` says where the tip is.
        case pyramid
        /// Layers around a core, the first in the middle.
        case rings
        /// Four groups in two columns and two rows.
        case fields
        /// Groups with their points.
        case groups
        /// Points around the subject they belong to.
        case hub
        /// Steps that begin again after the last.
        case cycle
        /// Two groups against each other, such as reasons for and against.
        case sides
        /// People or things with a picture, a name and a few words.
        case people
        /// What several people say, each with their name.
        case quotes
        /// Who reports to whom.
        case organization
        /// A hierarchy as blocks: a part is as wide as what stands below it.
        case blocks
        /// Events in their order, with a time and a few words.
        case milestones
        /// Several things described by the same aspects: a column for each thing, a row for each aspect.
        case matrix
        /// What changes, each with how it was and how it will be.
        case shifts
        /// Plans in lanes over rough periods.
        case roadmap
        /// Things placed by two judgements, and by their size if they have one.
        case portfolio
        /// Statements in a row, with words between them that say how one leads to the next.
        case chain
        /// Several reasons that carry one conclusion together.
        case reasons
        /// Questions with their options, of which some are chosen.
        case choices
        /// A quantity and the quantities that it comes from.
        case drivers
        /// A question and the smaller questions that answer it.
        case questions
        /// Steps, and below them what carries all of them.
        case process

        /// The arrangements that the form can have. The first is the preferred one, and rows always have room.
        public var arrangements: [Arrangement] {
            switch self {
            case .pyramid: [.inside, .beside, .rows]
            case .rings: [.beside, .rows]
            case .hub, .cycle: [.radial, .rows]
            case .organization: [.columns, .hanging, .rows]
            case .milestones: [.columns, .alternating, .rows]
            case .portfolio: [.inside, .beside, .rows]
            case .fields, .groups, .sides, .people, .quotes, .blocks, .matrix, .shifts, .roadmap, .chain, .reasons, .choices, .drivers, .questions, .process: [.columns, .rows]
            }
        }
        /// How many items the form can show.
        public var counts: ClosedRange<Int> {
            switch self {
            case .pyramid: 2...8
            case .rings: 2...5
            case .hub: 3...10
            case .cycle: 3...8
            case .people: 1...24
            case .quotes: 2...12
            case .milestones: 2...16
            case .shifts: 1...10
            case .matrix, .choices: 2...80
            case .portfolio: 1...20
            case .chain: 2...6
            case .reasons: 2...8
            case .drivers, .questions: 2...40
            case .process: 3...13
            case .fields, .groups, .sides, .organization, .blocks, .roadmap: 1...60
            }
        }
        var groupCounts: ClosedRange<Int>? {
            switch self { case .fields: 4...4; case .sides: 2...2; case .groups: 2...8; case .roadmap: 1...10; default: nil }
        }
        var itemKeys: Set<String> {
            switch self {
            case .fields, .sides: ["id", "title", "text", "group"]
            case .groups: ["id", "title", "text", "group", "stressed"]
            case .people, .quotes: ["id", "title", "role", "text", "picture"]
            case .organization: ["id", "title", "role", "parent", "picture", "assistant"]
            case .blocks: ["id", "title", "text", "parent"]
            case .milestones: ["id", "title", "text", "period"]
            case .hub: ["id", "title", "text", "icon"]
            case .matrix: ["id", "text", "column", "row"]
            case .shifts: ["id", "title", "before", "after"]
            case .roadmap: ["id", "title", "text", "group", "start", "end", "milestone"]
            case .portfolio: ["id", "title", "text", "x", "y", "size"]
            case .chain: ["id", "title", "text", "link"]
            case .choices: ["id", "text", "row", "chosen"]
            case .drivers: ["id", "title", "parent", "value", "combine"]
            case .questions: ["id", "title", "text", "parent", "answer"]
            case .process: ["id", "title", "text", "part"]
            case .pyramid, .rings, .cycle, .reasons: ["id", "title", "text"]
            }
        }
        var options: Set<String> {
            switch self {
            case .pyramid, .blocks: ["direction"]
            case .hub: ["center", "arrows", "headings"]
            case .cycle: ["center", "headings"]
            case .sides: ["marks", "headings"]
            case .groups: ["headings", "numbers"]
            case .portfolio: ["axes", "zones", "highlight", "size"]
            case .reasons: ["conclusion"]
            case .people, .quotes: ["crop"]
            case .organization: ["crop", "levels"]
            case .fields: ["columns", "rows", "center", "headings"]
            case .matrix: ["columns", "rows", "highlight"]
            case .shifts: ["columns"]
            case .roadmap: ["periods"]
            case .rings, .milestones, .chain, .choices, .drivers, .questions, .process: []
            }
        }
    }

    /// Where the words stand.
    public enum Arrangement: String, Sendable, CaseIterable {
        /// In the levels of a pyramid, or at the marks of a portfolio. Only for items without a text.
        case inside
        /// To the right of the figure: at the height of a level or ring, or as a numbered list.
        case beside
        /// In cards around the middle.
        case radial
        /// Side by side.
        case columns
        /// By turns above and below a line, so that every text has the room of two.
        case alternating
        /// The first level side by side, everything below it in a list.
        case hanging
        /// Below each other.
        case rows
    }

    /// One item.
    public struct Item: Sendable, Equatable {
        /// The name that ``parent`` uses: the document's `id`, otherwise the title.
        public var id: String?
        /// A few words that name the item.
        public var title: String?
        /// The statement or a description.
        public var text: String?
        /// The group that the item belongs to.
        public var group: String?
        /// The ``id`` of the item above this one; nil at the top.
        public var parent: String?
        /// The function of a person.
        public var role: String?
        /// When an event is, as it should be written.
        public var period: String?
        /// The ID of an asset with the picture.
        public var picture: String?
        /// The name of an icon.
        public var icon: String?
        /// Whether a position assists the one above it instead of leading a part of the organization. It stands beside
        /// the line, belongs to no level, and nobody reports to it.
        public var isAssistant = false
        /// The thing that a statement of a matrix is about, and the aspect.
        public var column: String?, row: String?
        /// How it was, and how it will be.
        public var before: String?, after: String?
        /// The first and the last period of a plan, as places in ``OutlineGraphic/periods``.
        public var span: ClosedRange<Int>?
        /// Whether a plan is an event within its period instead of work that lasts.
        public var isMilestone = false
        /// Where a thing stands between the low end (0) and the high end (100) of the two axes.
        public var place: Place?
        /// What the area of a mark shows.
        public var size: Double?
        /// How a statement of a chain follows from the one before.
        public var link: String?
        /// Whether an option is chosen.
        public var isChosen = false
        /// The value of a driver, as it should be written.
        public var value: String?
        /// How the drivers below an item give its value.
        public var combine: Combine?
        /// What the answer to a question is so far.
        public var answer: Answer?
        /// Whether an item carries the steps of a process instead of being one.
        public var isSupport = false
        /// Whether a point stands out in its group.
        public var isStressed = false
        /// The number of a point that is counted through all groups.
        var number: Int?
    }

    /// A place between the low end (0) and the high end (100) of two axes.
    public struct Place: Sendable, Equatable {
        /// From left to right, and from bottom to top.
        public var x: Double, y: Double
    }
    /// How the drivers below an item give its value. The first stands before the sign: first minus second.
    public enum Combine: String, Sendable, CaseIterable {
        /// The sum of all drivers.
        case add
        /// The first without the others.
        case subtract
        /// The product of all drivers.
        case multiply
        /// The first divided by the second.
        case divide
        /// The sign between two drivers.
        public var sign: String { switch self { case .add: "+"; case .subtract: "\u{2212}"; case .multiply: "×"; case .divide: "÷" } }
    }
    /// What the answer to a question is so far.
    public enum Answer: String, Sendable, CaseIterable {
        /// Yes.
        case yes
        /// No.
        case no
        /// Not answered yet.
        case open
    }
    /// One axis of a portfolio: what it judges, and the names of its two ends.
    public struct Axis: Sendable, Equatable {
        /// What the axis judges, and the names of its two ends.
        public var title: String, low: String, high: String
    }

    /// Which way a pyramid points, and where the root of the blocks stands.
    public enum Direction: String, Sendable, CaseIterable {
        /// The tip at the top, or the root at the bottom.
        case up
        /// The tip at the bottom, or the root at the top.
        case down
    }
    /// The arrows between a hub and its points.
    public enum Arrows: String, Sendable, CaseIterable {
        /// Plain lines.
        case none
        /// From the points to the hub.
        case `in`
        /// From the hub to the points.
        case out
    }
    /// The signs of two sides.
    public enum Marks: String, Sendable, CaseIterable {
        /// No signs.
        case none
        /// A plus for the first side and a minus for the second.
        case plusMinus = "plus-minus"
    }
    /// How the name of a group, a point or a step stands in its card.
    public enum Headings: String, Sendable, CaseIterable {
        /// In bold above the points.
        case plain
        /// In a bar of its own, tinted from edge to edge.
        case bar
    }
    /// The shape of a picture.
    public enum Crop: String, Sendable, CaseIterable {
        /// A circle.
        case round
        /// A square with soft corners.
        case square
    }

    /// The title above the graphic.
    public var title: String?
    /// The statement of the whole graphic, in a sentence.
    public var message: String?
    /// The BCP 47 tag that selects the graphic's own words: English, German or French.
    public var locale: String?
    /// What the picture says.
    public let form: Form
    /// The items in the order they are read.
    public let items: [Item]
    /// The subject in the middle of a hub, a cycle or four fields.
    public let center: String?
    /// Which way a pyramid points, or where the root of the blocks stands.
    public let direction: Direction
    /// The arrows of a hub.
    public let arrows: Arrows
    /// The signs of two sides.
    public let marks: Marks
    /// How the names of groups, fields, sides, points and steps stand in their cards.
    public let headings: Headings
    /// The shape of the pictures.
    public let crop: Crop
    /// The names of the two columns and the two rows of four fields, or of how it was and how it will be; empty without names.
    /// In a matrix all of its things and aspects in their order; empty for the order in which the items name them.
    public let columnNames: [String], rowNames: [String]
    /// The names of an organization's levels from top to bottom; empty without names.
    public let levelNames: [String]
    /// The periods of a roadmap from the first to the last.
    public let periods: [String]
    /// The axes of a portfolio, from left to right and from bottom to top.
    public let axes: [Axis]
    /// The names of a portfolio's four fields: top left, top right, bottom left, bottom right; empty without names.
    public let zones: [String]
    /// What the area of the marks in a portfolio shows.
    public let sizeName: String?
    /// What the reasons carry together.
    public let conclusion: String?
    /// The column of a matrix or the field of a portfolio that stands out.
    public let highlight: String?
    /// The preferred arrangement.
    public let arrangement: Arrangement
    /// The most things and aspects of a matrix.
    public static let maximumColumns = 7, maximumRows = 16
    /// The most options of a question, and the most steps of a process.
    public static let maximumOptions = 6, maximumSteps = 7
    /// The smallest and the preferred size of the items' text, in points.
    public let fontSize: ClosedRange<Double>

    // MARK: Decoding

    /// Reads the `outline` object of a document. A field that the form does not show is an error.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/outline"
        guard let kind = wire.object?["form"] else { throw CompositionError(.schema, "required", pointer: at + "/form") }
        guard let form = kind.string.flatMap(Form.init(rawValue:)) else { throw CompositionError(.schema, "outline.form", pointer: at + "/form") }
        self.form = form
        let o = try DataTable.object(wire, form.options.union(["title", "message", "locale", "form", "items", "layout"]), at)
        title = try DataTable.optionalText(o["title"], at + "/title")
        message = try DataTable.optionalText(o["message"], at + "/message")
        locale = try DataTable.optionalText(o["locale"], at + "/locale")
        center = try DataTable.optionalText(o["center"], at + "/center")
        guard form != .hub || center != nil else { throw CompositionError(.schema, "required", pointer: at + "/center") }
        direction = try Self.choice(o["direction"], "outline.direction", at + "/direction") ?? (form == .pyramid ? .up : .down)
        arrows = try Self.choice(o["arrows"], "outline.arrows", at + "/arrows") ?? .none
        marks = try Self.choice(o["marks"], "outline.marks", at + "/marks") ?? .none
        headings = try Self.choice(o["headings"], "outline.headings", at + "/headings") ?? .plain
        crop = try Self.choice(o["crop"], "outline.crop", at + "/crop") ?? .round
        /// Two names, or the order of a matrix, which has any number.
        func names(_ key: String) throws -> [String] {
            guard o[key] != nil else { return [] }
            let names = try DataTable.array(o, key, at)
            guard names.count == 2 || form == .matrix && !names.isEmpty else { throw CompositionError(.schema, "outline.names.count", pointer: at + "/" + key) }
            return try names.enumerated().map { try DataTable.text($1, at + "/\(key)/\($0)") }
        }
        columnNames = try names("columns")
        rowNames = try names("rows")
        levelNames = try o["levels"] == nil ? [] : DataTable.array(o, "levels", at).enumerated().map { try DataTable.text($1, at + "/levels/\($0)") }

        let periods = try form != .roadmap ? [] : DataTable.array(o, "periods", at).enumerated().map { try DataTable.text($1, at + "/periods/\($0)") }
        guard form != .roadmap || (2...12).contains(periods.count) else { throw CompositionError(.schema, "outline.periods.count", pointer: at + "/periods") }
        guard Set(periods).count == periods.count else { throw CompositionError(.semantic, "outline.periods.duplicate", pointer: at + "/periods") }
        self.periods = periods
        highlight = try DataTable.optionalText(o["highlight"], at + "/highlight")

        axes = try form != .portfolio ? [] : {
            let both = try DataTable.object(o["axes"] ?? .null, ["x", "y"], at + "/axes")
            return try ["x", "y"].map { key in
                let at = at + "/axes/" + key, axis = try DataTable.object(both[key] ?? .null, ["title", "low", "high"], at)
                return Axis(title: try DataTable.text(axis["title"], at + "/title"), low: try DataTable.text(axis["low"], at + "/low"), high: try DataTable.text(axis["high"], at + "/high"))
            }
        }()
        zones = try o["zones"] == nil ? [] : DataTable.array(o, "zones", at).enumerated().map { try DataTable.text($1, at + "/zones/\($0)") }
        guard zones.isEmpty && o["zones"] == nil || zones.count == 4 else { throw CompositionError(.schema, "outline.zones.count", pointer: at + "/zones") }
        guard Set(zones).count == zones.count else { throw CompositionError(.semantic, "outline.zones.duplicate", pointer: at + "/zones") }
        guard form != .portfolio || highlight.map(zones.contains) ?? true else { throw CompositionError(.semantic, "outline.highlight.unknown", pointer: at + "/highlight") }
        sizeName = try DataTable.optionalText(o["size"], at + "/size")
        conclusion = try DataTable.optionalText(o["conclusion"], at + "/conclusion")
        guard form != .reasons || conclusion != nil else { throw CompositionError(.schema, "required", pointer: at + "/conclusion") }
        let isNumbered = try Self.flag(o["numbers"], "outline.numbers", at + "/numbers")

        let wires = try DataTable.array(o, "items", at)
        guard form.counts.contains(wires.count) else { throw CompositionError(.schema, "outline.items.count", pointer: at + "/items") }
        var items = try wires.enumerated().map { try Self.item($1, form, periods, at + "/items/\($0)") }
        if isNumbered {
            // Counted in the order they are read: group by group.
            var next = 1
            for name in items.compactMap(\.group).reduce(into: [String](), { if !$0.contains($1) { $0.append($1) } }) {
                for index in items.indices where items[index].group == name { items[index].number = next; next += 1 }
            }
        }
        self.items = items
        if let counts = form.groupCounts {
            guard counts.contains(Set(items.compactMap(\.group)).count) else { throw CompositionError(.semantic, "outline.groups.count", pointer: at + "/items") }
        }
        if form == .matrix {
            let things = Set(items.compactMap(\.column))
            guard (1...Self.maximumColumns).contains(things.count) else { throw CompositionError(.semantic, "outline.columns.count", pointer: at + "/items") }
            guard Set(items.compactMap(\.row)).count <= Self.maximumRows else { throw CompositionError(.semantic, "outline.rows.count", pointer: at + "/items") }
            guard highlight.map(things.contains) ?? true else { throw CompositionError(.semantic, "outline.highlight.unknown", pointer: at + "/highlight") }
            // An order that leaves something out would hide it.
            for (key, order, named) in [("columns", columnNames, things), ("rows", rowNames, Set(items.compactMap(\.row)))] where !order.isEmpty {
                guard Set(order) == named, order.count == named.count else { throw CompositionError(.semantic, "outline.order", pointer: at + "/" + key) }
            }
        }
        switch form {
        case .portfolio:
            // Areas say nothing without the name of what they show, and a name says nothing without areas.
            guard (sizeName != nil) == items.contains(where: { $0.size != nil }) else { throw CompositionError(.semantic, "required", pointer: at + "/size") }
            if sizeName != nil, let index = items.firstIndex(where: { $0.size == nil }) { throw CompositionError(.semantic, "required", pointer: at + "/items/\(index)/size") }
        case .chain:
            guard items[0].link == nil else { throw CompositionError(.semantic, "outline.link.first", pointer: at + "/items/0/link") }
        case .choices:
            let rows = Dictionary(grouping: items) { $0.row ?? "" }
            guard rows.count <= Self.maximumRows else { throw CompositionError(.semantic, "outline.rows.count", pointer: at + "/items") }
            guard rows.values.allSatisfy({ (2...Self.maximumOptions).contains($0.count) }) else { throw CompositionError(.semantic, "outline.options.count", pointer: at + "/items") }
        case .process:
            let steps = items.filter { !$0.isSupport }.count
            guard (2...Self.maximumSteps).contains(steps) else { throw CompositionError(.semantic, "outline.steps.count", pointer: at + "/items") }
            guard (1...6).contains(items.count - steps) else { throw CompositionError(.semantic, "outline.supports.count", pointer: at + "/items") }
        case .drivers:
            for (index, item) in items.enumerated() {
                guard let combine = item.combine else { continue }
                let parts = items.filter { $0.parent != nil && $0.parent == item.id }.count
                guard parts > 1, combine != .divide || parts == 2 else { throw CompositionError(.semantic, "outline.combine.count", pointer: at + "/items/\(index)/combine") }
            }
        default: break
        }
        try Self.checkParents(items, at + "/items")

        let layout = try o["layout"].map { try DataTable.object($0, ["prefer", "fontSize"], at + "/layout") } ?? [:]
        let plain = items.allSatisfy { $0.title == nil || $0.text == nil }
        if let wanted: Arrangement = try Self.choice(layout["prefer"], "outline.layout.prefer", at + "/layout/prefer") {
            guard form.arrangements.contains(wanted), wanted != .inside || plain else {
                throw CompositionError(.semantic, "outline.layout.form", pointer: at + "/layout/prefer")
            }
            arrangement = wanted
        } else {
            // From five events on, the columns are too narrow to read well.
            arrangement = (form == .pyramid || form == .portfolio) && !plain ? .beside : form == .milestones && items.count > 4 ? .alternating : form.arrangements[0]
        }
        fontSize = try ArgumentGraphic.fontSize(layout["fontSize"], at + "/layout/fontSize")
        guard levelNames.isEmpty || levelNames.count == roots.map(\.depth).max() else { throw CompositionError(.semantic, "outline.levels.count", pointer: at + "/levels") }
    }

    private static func choice<T: RawRepresentable<String>>(_ wire: JSONValue?, _ code: String, _ at: String) throws -> T? {
        guard let wire else { return nil }
        guard let value = wire.string.flatMap(T.init(rawValue:)) else { throw CompositionError(.schema, code, pointer: at) }
        return value
    }

    private static func flag(_ wire: JSONValue?, _ code: String, _ at: String) throws -> Bool {
        guard let wire else { return false }
        guard let value = wire.bool else { throw CompositionError(.schema, code, pointer: at) }
        return value
    }

    private static func item(_ wire: JSONValue, _ form: Form, _ periods: [String], _ at: String) throws -> Item {
        let o = try DataTable.object(wire, form.itemKeys, at)
        func text(_ key: String) throws -> String? { try DataTable.optionalText(o[key], at + "/" + key) }
        var item = Item(id: try text("id"), title: try text("title"), text: try text("text"), group: try text("group"), parent: try text("parent"),
                        role: try text("role"), period: try text("period"), picture: try text("picture"), icon: try text("icon"))
        if let assistant = o["assistant"] {
            guard let value = assistant.bool else { throw CompositionError(.schema, "outline.assistant", pointer: at + "/assistant") }
            guard !value || item.parent != nil else { throw CompositionError(.schema, "required", pointer: at + "/parent") }
            item.isAssistant = value
        }
        (item.column, item.row, item.before, item.after) = (try text("column"), try text("row"), try text("before"), try text("after"))
        (item.link, item.value) = (try text("link"), try text("value"))
        item.combine = try choice(o["combine"], "outline.combine", at + "/combine")
        item.answer = try choice(o["answer"], "outline.answer", at + "/answer")
        item.isChosen = try flag(o["chosen"], "outline.chosen", at + "/chosen")
        item.isStressed = try flag(o["stressed"], "outline.stressed", at + "/stressed")
        if let part = try text("part") {
            guard ["step", "support"].contains(part) else { throw CompositionError(.schema, "outline.part", pointer: at + "/part") }
            item.isSupport = part == "support"
        }
        if form == .portfolio {
            func number(_ key: String, _ allowed: (Double) -> Bool) throws -> Double {
                guard let wire = o[key] else { throw CompositionError(.schema, "required", pointer: at + "/" + key) }
                guard let value = wire.number?.doubleValue, value.isFinite, allowed(value) else { throw CompositionError(.schema, "outline." + key, pointer: at + "/" + key) }
                return value
            }
            item.place = Place(x: try number("x") { (0...100).contains($0) }, y: try number("y") { (0...100).contains($0) })
            if o["size"] != nil { item.size = try number("size") { $0 > 0 } }
        }
        for key in ["column", "row", "before", "after", "start"] where form.itemKeys.contains(key) {
            guard o[key] != nil else { throw CompositionError(.schema, "required", pointer: at + "/" + key) }
        }
        if let milestone = o["milestone"] {
            guard let value = milestone.bool else { throw CompositionError(.schema, "outline.milestone", pointer: at + "/milestone") }
            item.isMilestone = value
        }
        if form == .roadmap {
            func place(_ key: String) throws -> Int? {
                guard let name = try text(key) else { return nil }
                guard let place = periods.firstIndex(of: name) else { throw CompositionError(.semantic, "outline.period.unknown", pointer: at + "/" + key) }
                return place
            }
            let start = try place("start") ?? 0, end = try place("end")
            // An event stands in one period, so an end would say something that the drawing does not show.
            guard end == nil || !item.isMilestone else { throw CompositionError(.semantic, "outline.milestone.end", pointer: at + "/end") }
            guard (end ?? start) >= start else { throw CompositionError(.semantic, "outline.period.order", pointer: at + "/end") }
            item.span = start...(end ?? start)
        }
        item.id = item.id ?? item.title
        let named = form == .people || form == .quotes || form == .organization || form == .roadmap || form == .portfolio || form == .drivers || form == .questions
        guard item.title != nil || (!named && item.text != nil) || form == .shifts else { throw CompositionError(.schema, "required", pointer: at + "/title") }
        guard item.group != nil || form.groupCounts == nil else { throw CompositionError(.schema, "required", pointer: at + "/group") }
        guard item.text != nil || form != .quotes else { throw CompositionError(.schema, "required", pointer: at + "/text") }
        guard item.period != nil || form != .milestones else { throw CompositionError(.schema, "required", pointer: at + "/period") }
        return item
    }

    /// Every parent is one item, and nobody stands above themselves.
    private static func checkParents(_ items: [Item], _ at: String) throws {
        let places = Dictionary(grouping: items.indices.filter { items[$0].id != nil }) { items[$0].id! }
        for (index, item) in items.enumerated() {
            guard let parent = item.parent else { continue }
            guard let found = places[parent] else { throw CompositionError(.semantic, "outline.parent.unknown", pointer: at + "/\(index)/parent") }
            guard found.count == 1 else { throw CompositionError(.semantic, "outline.parent.ambiguous", pointer: at + "/\(index)/parent") }
            guard !items[found[0]].isAssistant else { throw CompositionError(.semantic, "outline.parent.assistant", pointer: at + "/\(index)/parent") }
            var above: Int? = found[0], steps = 0
            while let current = above, steps <= items.count { above = items[current].parent.flatMap { places[$0]?.first }; steps += 1 }
            guard above == nil else { throw CompositionError(.semantic, "outline.parent.loop", pointer: at + "/\(index)/parent") }
        }
    }

    /// The groups with their items, in the order of their first item.
    var groups: [(name: String, items: [Item])] {
        var out: [(name: String, items: [Item])] = []
        for item in items {
            guard let name = item.group else { continue }
            if let index = out.firstIndex(where: { $0.name == name }) { out[index].items.append(item) } else { out.append((name, [item])) }
        }
        return out
    }

    /// An item with everything below it.
    struct Branch {
        var item: Item
        /// The positions beside the line below the item.
        var assistants: [Item]
        var children: [Branch]
        /// How many cards wide the branch is: the items at its ends, and at least two if an assistant stands beside its line.
        var leaves: Int { max(assistants.isEmpty ? 1 : 2, children.reduce(0) { $0 + $1.leaves }) }
        var depth: Int { 1 + (children.map(\.depth).max() ?? 0) }
    }
    var roots: [Branch] {
        func branches(below parent: String?) -> [Branch] {
            items.filter { $0.parent == parent && !$0.isAssistant }.map { item in
                Branch(item: item, assistants: items.filter { $0.isAssistant && $0.parent == item.id }, children: item.id.map { branches(below: $0) } ?? [])
            }
        }
        return branches(below: nil)
    }

    // MARK: Lowering

    /// One way to draw the graphic.
    struct Attempt: Equatable {
        var arrangement: Arrangement
        /// The text size in points.
        var size: Double
        /// The height that all cards or levels share; 0 where each is as high as its text.
        var height: Double = 0
        /// The name of the text size in the markup.
        var sizeName: String { ArgumentGraphic.sizeNames[ArgumentGraphic.fontSizes.firstIndex(of: size) ?? 2] }
    }

    /// The ways to draw the graphic, in the order of preference: higher cards before smaller text, and that before
    /// the next arrangement of the form.
    func attempts(width: Double) -> [Attempt] {
        let sizes = ArgumentGraphic.fontSizes.filter(fontSize.contains).reversed()
        let start = form.arrangements.firstIndex(of: arrangement) ?? 0
        return form.arrangements[start...].flatMap { arrangement in
            sizes.flatMap { size -> [Attempt] in
                guard let heights = heights(arrangement, size, width) else { return [] }
                return heights.map { Attempt(arrangement: arrangement, size: size, height: $0) }
            }
        }
    }

    /// Lowers the graphic to `width` points, or nil if the arrangement has no room there.
    func element(_ attempt: Attempt, width: Double, artwork: AssetBindings) -> Node? {
        guard let body = Drawing(graphic: self, attempt: attempt, width: width, artwork: artwork).body else { return nil }
        var parts: [Node] = []
        // The message is what the graphic says, so it is the heading, and the title stands above it.
        if let title, message != nil { parts.append(Node("Caption", ["value": .text(DataTable.literal(title))])) }
        if let heading = message ?? title { parts.append(Node("Title", ["value": .text(DataTable.literal(heading)), "size": "sm"])) }
        return parts.isEmpty ? body : Node("Col", ["gap": 4], [Node("Col", ["gap": 0.5], parts), body])
    }
}

extension ProfileTemplates {
    /// Lowers an outline to a widget tree as wide as the frame. The other ways to draw it are the result's
    /// ``Result/alternatives``. The height follows from the content.
    ///
    /// A person's picture needs its asset in `artwork`. Otherwise the initials stand in, noted as
    /// ``Limitation/assetPlaceholder``.
    public func lower(_ outline: OutlineGraphic, frame: CompositionFrame, artwork: AssetBindings = try! AssetBindings()) -> Result {
        let padding = frame.padding?.doubleValue ?? 0, width = frame.width.doubleValue ?? 480
        let missing = outline.items.compactMap(\.picture).filter { artwork.kind(for: $0) == nil }.map { (Limitation.assetPlaceholder, "asset \($0) has no picture; initials stand in") }
        let results = outline.attempts(width: width - 2 * padding).compactMap { attempt -> Result? in
            guard let body = outline.element(attempt, width: width - 2 * padding, artwork: artwork) else { return nil }
            let root = Node("Box", ["padding": .points(padding), "background": "surface"], [body])
            var notes = missing
            if attempt.arrangement != outline.arrangement {
                notes.append((.otherArrangement, "the arrangement \(attempt.arrangement.rawValue) is shown, because \(outline.arrangement.rawValue) has no room"))
            }
            return Result(element: root.element, markup: root.markup, width: width, notes: notes.map(\.1), limitations: notes.map(\.0), maximumHeight: .greatestFiniteMagnitude, fitCode: "outline.fit")
        }
        // Rows can be drawn at any width, so there is always a first.
        var first = results[0]
        first.alternatives = Array(results.dropFirst())
        return first
    }
}
