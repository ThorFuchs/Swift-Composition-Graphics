// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// A message with the diagrams that carry it, and beside them the numbers, points and quotes that explain them.
///
/// The diagrams can come from any renderer: the document names them, and the caller hands them over as assets, for
/// example with `LocalAssets.addDrawing(_:_:)`. ``diagramWidths(in:)`` says how wide each will be, so that
/// it can be drawn at that size and keeps the size of its text.
///
/// ```json
/// { "schemaVersion": 1,
///   "figure": {
///     "message": "Saturday carries the week",
///     "items": [
///       { "kind": "diagram", "asset": "loans", "alt": "Loans per day", "title": "Loans per day" },
///       { "kind": "number", "value": "731", "text": "loans on Saturday" },
///       { "kind": "point", "text": "Families come when both parents are free" } ],
///     "source": "Loan system, April" },
///   "frame": { "width": 680, "height": 360, "unit": "pt" } }
/// ```
///
/// The width of the frame is kept, and the height follows from the content. No text is cut.
public struct MessageFigure: Sendable, Equatable {
    /// One part of the figure.
    public enum Item: Sendable, Equatable {
        /// A drawing: its asset, what it shows for people who can't see it, and a title above it.
        case diagram(asset: String, alt: String, title: String?)
        /// A number as it should be written, and what it counts.
        case number(value: String, text: String)
        /// A remark.
        case point(title: String?, text: String)
        /// What somebody says, without quotation marks, and who.
        case quote(text: String, by: String?)

        var isDiagram: Bool { if case .diagram = self { true } else { false } }
    }

    /// Where the words stand.
    public enum Arrangement: String, Sendable, CaseIterable {
        /// To the right of the diagrams.
        case beside
        /// Below the diagrams, which stand side by side.
        case below
        /// Everything below each other.
        case rows
    }

    /// Which diagram is larger.
    public enum Emphasis: String, Sendable, CaseIterable {
        /// All are alike.
        case none
        /// The first is larger, and the others stand below each other at its side.
        case first
    }

    /// The title above the message.
    public var title: String?
    /// What the figure says, in a sentence.
    public let message: String
    /// The BCP 47 tag that selects the quotation marks and the word for the source: English, German or French.
    public var locale: String?
    /// The parts. The diagrams and the words each keep their order.
    public let items: [Item]
    /// Where the data comes from.
    public var source: String?
    /// The preferred arrangement: the one of the document, or `beside` for one diagram with words and `below` otherwise.
    public let arrangement: Arrangement
    /// Which diagram is larger. It counts only for `below`.
    public let emphasis: Emphasis
    /// The smallest and the preferred size of the words, in points.
    public let fontSize: ClosedRange<Double>

    /// The most diagrams, and the most numbers, points and quotes together.
    public static let maximumDiagrams = 4, maximumWords = 8

    // MARK: Decoding

    /// Reads the `figure` object of a document.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/figure"
        let o = try DataTable.object(wire, ["title", "message", "locale", "items", "source", "layout"], at)
        title = try DataTable.optionalText(o["title"], at + "/title")
        message = try DataTable.text(o["message"], at + "/message")
        locale = try DataTable.optionalText(o["locale"], at + "/locale")
        source = try DataTable.optionalText(o["source"], at + "/source")
        let items = try DataTable.array(o, "items", at).enumerated().map { try Self.item($1, at + "/items/\($0)") }
        let diagrams = items.count(where: \.isDiagram)
        guard (1...Self.maximumDiagrams).contains(diagrams), items.count - diagrams <= Self.maximumWords else {
            throw CompositionError(.schema, "figure.items.count", pointer: at + "/items")
        }
        self.items = items
        let layout = try o["layout"].map { try DataTable.object($0, ["prefer", "emphasis", "fontSize"], at + "/layout") } ?? [:]
        func choice<T: RawRepresentable<String>>(_ key: String) throws -> T? {
            guard let wire = layout[key] else { return nil }
            guard let value = wire.string.flatMap(T.init(rawValue:)) else { throw CompositionError(.schema, "figure.layout." + key, pointer: at + "/layout/" + key) }
            return value
        }
        arrangement = try choice("prefer") ?? (diagrams == 1 && items.count > 1 ? .beside : .below)
        emphasis = try choice("emphasis") ?? .none
        fontSize = try ArgumentGraphic.fontSize(layout["fontSize"], at + "/layout/fontSize")
    }

    private static func item(_ wire: JSONValue, _ at: String) throws -> Item {
        guard let kind = wire.object?["kind"] else { throw CompositionError(.schema, "required", pointer: at + "/kind") }
        func fields(_ keys: Set<String>) throws -> (String) throws -> String? {
            let o = try DataTable.object(wire, keys.union(["kind"]), at)
            return { try DataTable.optionalText(o[$0], at + "/" + $0) }
        }
        func required(_ key: String, _ field: (String) throws -> String?) throws -> String {
            guard let text = try field(key) else { throw CompositionError(.schema, "required", pointer: at + "/" + key) }
            return text
        }
        switch kind.string {
        case "diagram"?:
            let field = try fields(["asset", "alt", "title"])
            return .diagram(asset: try required("asset", field), alt: try required("alt", field), title: try field("title"))
        case "number"?:
            let field = try fields(["value", "text"])
            return .number(value: try required("value", field), text: try required("text", field))
        case "point"?:
            let field = try fields(["title", "text"])
            return .point(title: try field("title"), text: try required("text", field))
        case "quote"?:
            let field = try fields(["text", "by"])
            return .quote(text: try required("text", field), by: try field("by"))
        default: throw CompositionError(.schema, "figure.item.kind", pointer: at + "/kind")
        }
    }

    // MARK: Lowering

    static let gap = 20.0, inner = 12.0, leastWords = 150.0, leastDiagram = 220.0

    /// The widths at which the diagrams are shown in a frame, in their order and in points. A diagram drawn at its
    /// width is shown at its own size.
    public func diagramWidths(in frame: CompositionFrame) -> [Double] {
        let width = (frame.width.doubleValue ?? 480) - 2 * (frame.padding?.doubleValue ?? 0)
        return widths(arrangements(width).first ?? .rows, width)
    }

    private var diagrams: [Item] { items.filter(\.isDiagram) }
    private var words: [Item] { items.filter { !$0.isDiagram } }

    /// The arrangements that have room, the preferred one first.
    func arrangements(_ width: Double) -> [Arrangement] {
        let order: [Arrangement] = switch arrangement { case .beside: [.beside, .below, .rows]; case .below: [.below, .rows]; case .rows: [.rows] }
        return order.filter { arrangement in
            switch arrangement {
            case .beside: !words.isEmpty && side(width) >= Self.leastWords
            // One diagram has the whole width in rows as well, so only the words can lack room.
            case .below: (diagrams.count == 1 || widths(.below, width).allSatisfy { $0 >= Self.leastDiagram * 0.7 }) && (words.count < 2 || width >= 2 * Self.leastWords + Self.gap)
            case .rows: true
            }
        }
    }
    /// The width of the words beside the diagrams.
    private func side(_ width: Double) -> Double { min(280, ((width - Self.gap) * 0.34).rounded()) }

    func widths(_ arrangement: Arrangement, _ width: Double) -> [Double] {
        let count = diagrams.count
        switch arrangement {
        case .rows: return Array(repeating: width, count: count)
        case .beside: return Array(repeating: width - Self.gap - side(width), count: count)
        case .below where count == 1: return [width]
        case .below where emphasis == .first:
            let main = ((width - Self.gap) * 0.6).rounded()
            return [main] + Array(repeating: width - Self.gap - main, count: count - 1)
        case .below:
            let columns = Double(count == 4 ? 2 : count)
            return Array(repeating: (width - (columns - 1) * Self.gap) / columns, count: count)
        }
    }

    /// Lowers the figure to `width` points.
    func element(_ arrangement: Arrangement, size: String, width: Double) -> Node {
        let sizes = widths(arrangement, width)
        let drawings = zip(diagrams, sizes).map { item, wide -> Node in
            guard case .diagram(let asset, let alt, let title) = item else { return Node("Spacer") }
            let picture = Node("Image", ["src": .text("asset:" + asset), "alt": .text(DataTable.literal(alt)), "width": .points(wide)])
            return Node("Col", ["gap": .points(8), "width": .points(wide)], [title.map { text($0, size, bold: true) }, picture].compactMap { $0 })
        }
        func column(_ nodes: [Node], gap: Double) -> Node { Node("Col", ["gap": .points(gap)], nodes) }
        func row(_ nodes: [Node]) -> Node { Node("Row", ["gap": .points(Self.gap), "align": "start"], nodes) }
        let notes = words.map { word($0, size) }
        var parts: [Node]
        switch arrangement {
        case .rows: parts = drawings + (notes.isEmpty ? [] : [column(notes, gap: Self.inner)])
        case .beside: parts = [row([column(drawings, gap: Self.gap), Node("Box", ["flex": 1], [column(notes, gap: Self.inner)])])]
        case .below:
            if emphasis == .first, drawings.count > 1 {
                parts = [row([drawings[0], column(Array(drawings.dropFirst()), gap: Self.gap)])]
            } else {
                let columns = drawings.count == 4 ? 2 : drawings.count
                parts = stride(from: 0, to: drawings.count, by: columns).map { row(Array(drawings[$0..<min($0 + columns, drawings.count)])) }
            }
            // Four stand better as two and two than as three and one.
            let columns = notes.count == 4 || width < 3 * Self.leastWords + 2 * Self.gap ? min(2, notes.count) : min(3, notes.count)
            if columns > 0 { parts.append(Node("Grid", ["columns": .number(Double(columns)), "gap": .points(Self.inner)], notes)) }
        }
        var head = [Node("Title", ["value": .text(DataTable.literal(message)), "size": "sm"])]
        if let title { head.insert(Node("Caption", ["value": .text(DataTable.literal(title))]), at: 0) }
        parts.insert(Node("Col", ["gap": 0.5], head), at: 0)
        if let source {
            let word = DataTable.word(NumberText(locale: locale).language, "Source: ", de: "Quelle: ", fr: "Source : ")
            parts.append(Node("Caption", ["value": .text(DataTable.literal(word + source)), "size": "sm"]))
        }
        return column(parts, gap: 16)
    }

    private func text(_ value: String, _ size: String, bold: Bool = false, quiet: Bool = false) -> Node {
        var attributes: [String: Attr] = ["value": .text(DataTable.literal(value)), "size": .text(size), "weight": bold ? "semibold" : "regular"]
        if quiet { attributes["color"] = "secondary" }
        return Node("Text", attributes)
    }

    private func word(_ item: Item, _ size: String) -> Node {
        let content: [Node]
        switch item {
        case .diagram: content = []
        case .number(let value, let label): content = [Node("Title", ["value": .text(DataTable.literal(value)), "size": "lg"]), text(label, size)]
        case .point(let title, let words): content = [title.map { text($0, size, bold: true) }, text(words, size)].compactMap { $0 }
        case .quote(let words, let speaker):
            let marks = DataTable.quotationMarks(NumberText(locale: locale).language)
            content = [text(marks.0 + words + marks.1, size), speaker.map { text($0, size, quiet: true) }].compactMap { $0 }
        }
        return Node("Col", ["gap": 0.5, "padding": .points(Self.inner), "radius": "lg", "background": "surface-secondary"], content)
    }
}

extension DataTable {
    /// The quotation marks of a language.
    static func quotationMarks(_ language: String) -> (String, String) {
        switch language { case "de": ("„", "“"); case "fr": ("«\u{A0}", "\u{A0}»"); default: ("“", "”") }
    }
}

extension ProfileTemplates {
    /// Lowers a figure to a widget tree as wide as the frame. The other ways to draw it are the result's
    /// ``Result/alternatives``. The height follows from the content.
    ///
    /// A diagram needs its asset in `artwork`. Otherwise a frame stands in, noted as ``Limitation/assetPlaceholder``.
    public func lower(_ figure: MessageFigure, frame: CompositionFrame, artwork: AssetBindings = try! AssetBindings()) -> Result {
        let padding = frame.padding?.doubleValue ?? 0, width = frame.width.doubleValue ?? 480
        let missing = figure.items.compactMap { item -> (Limitation, String)? in
            guard case .diagram(let id, _, _) = item, artwork.kind(for: id) == nil else { return nil }
            return (.assetPlaceholder, "asset \(id) has no drawing; a frame stands in")
        }
        let sizes = zip(ArgumentGraphic.fontSizes, ArgumentGraphic.sizeNames).filter { figure.fontSize.contains($0.0) }.map(\.1).reversed()
        let results = figure.arrangements(width - 2 * padding).flatMap { arrangement in
            sizes.map { size -> Result in
                let root = Node("Box", ["padding": .points(padding), "background": "surface"], [figure.element(arrangement, size: size, width: width - 2 * padding)])
                var notes = missing
                if arrangement != figure.arrangement {
                    notes.append((.otherArrangement, "the arrangement \(arrangement.rawValue) is shown, because \(figure.arrangement.rawValue) has no room"))
                }
                return Result(element: root.element, markup: root.markup, width: width, notes: notes.map(\.1), limitations: notes.map(\.0), maximumHeight: .greatestFiniteMagnitude, fitCode: "figure.fit")
            }
        }
        var first = results[0]
        first.alternatives = Array(results.dropFirst())
        return first
    }
}
