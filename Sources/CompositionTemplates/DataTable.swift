// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// A table of typed values, with nested headings for rows and columns.
///
/// Every column has a type, and every value is checked against it, so a table never shows a
/// number as text or a missing value as nothing. Leading columns with ``Column/isIndex`` name the
/// rows: equal neighbours merge into one cell on every level but the last. Columns with the same
/// ``Column/group`` headings stand under one shared heading.
///
/// ```json
/// { "schemaVersion": 1,
///   "table": {
///     "columns": [ { "key": "region", "label": "Region", "index": true },
///                  { "key": "sales", "label": "Sales", "type": "currency", "currency": "EUR" } ],
///     "rows": [ { "region": "North", "sales": 1280.5 }, { "region": "South", "sales": null } ] },
///   "frame": { "width": 480, "height": 200, "unit": "pt" } }
/// ```
public struct DataTable: Sendable, Equatable {
    /// What a column holds, and with that how its values are written.
    public enum ValueType: String, Sendable, CaseIterable {
        /// Text as supplied.
        case text
        /// A number, with ``Column/decimals`` or up to two fraction digits.
        case number
        /// A whole number.
        case integer
        /// A fraction, written times 100: `0.96` is `96%`.
        case percent
        /// An amount in ``Column/currency``.
        case currency
        /// A calendar date, `YYYY-MM-DD`. German and French tables write day, month and year.
        case date
        /// A time of day, `HH:mm`.
        case time
        /// Yes or no, in the language of the table.
        case boolean

        var alignsAtEnd: Bool { switch self { case .number, .integer, .percent, .currency, .time: true; default: false } }
        var isNumeric: Bool { switch self { case .number, .integer, .percent, .currency: true; default: false } }
    }

    /// How the values of a number column are drawn.
    public enum Display: String, Sendable, CaseIterable {
        /// As a number.
        case value
        /// As a circle that fills clockwise in equal steps, empty at zero and full at the maximum.
        case filledCircle
        /// As a filled circle with the number beside it.
        case filledCircleWithValue
    }

    /// A column and its headings.
    public struct Column: Sendable, Equatable {
        /// The name of the column's value in each row.
        public var key: String
        /// The heading.
        public var label: String
        /// The headings above the label, from the outside in.
        public var group: [String]
        /// The type of every value.
        public var type: ValueType
        /// Whether the column names the rows. Index columns come first.
        public var isIndex: Bool
        /// Fixed fraction digits of `number` and `percent`, 0 to 6, so that the digits line up.
        public var decimals: Int?
        /// The ISO 4217 code of a `currency` column.
        public var currency: String?
        /// The unit written after a `number` or `integer`.
        public var unit: String?
        /// How the values of `number`, `integer` and `percent` are drawn.
        public var display = Display.value
        /// The steps of a filled circle, 2 to 12. A `number` or `integer` counts the full ones, a `percent` is rounded to the nearest.
        public var maximum = 4

        /// Whether its cells hold a drawing alone, which stands in the middle.
        var isCentered: Bool { display == .filledCircle }

        /// A column of `type`.
        public init(key: String, label: String, group: [String] = [], type: ValueType = .text, isIndex: Bool = false,
                    decimals: Int? = nil, currency: String? = nil, unit: String? = nil) {
            self.key = key; self.label = label; self.group = group; self.type = type; self.isIndex = isIndex
            self.decimals = decimals; self.currency = currency; self.unit = unit
        }
    }

    /// The title above the table.
    public var title: String?
    /// The source or a remark below the table.
    public var note: String?
    /// The BCP 47 tag that selects how numbers, dates and yes or no are written; see ``NumberText``.
    public var locale: String?
    /// The columns, index columns first.
    public let columns: [Column]
    /// The written values, one row of cells for each row of the table. Nil is a missing value.
    public let cells: [[String?]]
    /// The full steps of each cell of a column with filled circles.
    let steps: [[Int?]]

    /// The most columns and rows a table admits.
    public static let maximumColumns = 24, maximumRows = 500

    // MARK: Decoding

    /// Reads the `table` object of a document.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/table", table = try Self.object(wire, ["title", "note", "locale", "columns", "rows"], at)
        title = try Self.optionalText(table["title"], at + "/title")
        note = try Self.optionalText(table["note"], at + "/note")
        locale = try Self.optionalText(table["locale"], at + "/locale")
        let columns = try Self.array(table, "columns", at).enumerated().map { try Self.column($1, at + "/columns/\($0)") }
        guard (1...Self.maximumColumns).contains(columns.count) else { throw CompositionError(.schema, "table.columns.count", pointer: at + "/columns") }
        var keys: Set<String> = []
        for (index, column) in columns.enumerated() {
            let pointer = at + "/columns/\(index)"
            guard keys.insert(column.key).inserted else { throw CompositionError(.semantic, "table.column.duplicate", pointer: pointer + "/key") }
            if column.isIndex {
                guard index == 0 || columns[index - 1].isIndex else { throw CompositionError(.semantic, "table.index.first", pointer: pointer + "/index") }
                guard column.group.isEmpty else { throw CompositionError(.semantic, "table.index.group", pointer: pointer + "/group") }
            }
        }
        let rows = try Self.array(table, "rows", at)
        guard (1...Self.maximumRows).contains(rows.count) else { throw CompositionError(.schema, "table.rows.count", pointer: at + "/rows") }
        let writer = ValueWriter(numbers: NumberText(locale: locale))
        let written: [[(text: String?, steps: Int?)]] = try rows.enumerated().map { index, row in
            let pointer = at + "/rows/\(index)", object = try Self.object(row, keys, pointer)
            return try columns.map { column in
                let place = pointer + "/" + Self.escape(column.key)
                // A missing value is written as null. A key left out is more likely a mistake.
                guard let value = object[column.key] else { throw CompositionError(.schema, "required", pointer: place) }
                if case .null = value {
                    guard !column.isIndex else { throw CompositionError(.semantic, "table.index.null", pointer: place) }
                    return (nil, nil)
                }
                return (try writer.text(value, column, place), try Self.steps(value, column, place))
            }
        }
        cells = written.map { $0.map(\.text) }
        steps = written.map { $0.map(\.steps) }
        self.columns = columns
    }

    /// The full steps of a filled circle. Only nothing is empty and only the whole is full, so 97% never looks finished.
    private static func steps(_ value: JSONValue, _ column: Column, _ at: String) throws -> Int? {
        guard column.display != .value, let number = value.number?.doubleValue else { return nil }
        let whole = column.type == .percent ? 1 : Double(column.maximum)
        guard (0...whole).contains(number) else { throw CompositionError(.semantic, "table.display.range", pointer: at) }
        if number == 0 { return 0 }
        if number == whole { return column.maximum }
        return min(max(Int((number / whole * Double(column.maximum)).rounded()), 1), column.maximum - 1)
    }

    private static func column(_ wire: JSONValue, _ at: String) throws -> Column {
        let o = try object(wire, ["key", "label", "group", "type", "index", "decimals", "currency", "unit", "display", "maximum"], at)
        var column = Column(key: try text(o["key"], at + "/key"), label: try text(o["label"], at + "/label"))
        if o["group"] != nil {
            let group = try array(o, "group", at)
            guard (1...4).contains(group.count) else { throw CompositionError(.schema, "table.group.count", pointer: at + "/group") }
            column.group = try group.enumerated().map { try text($1, at + "/group/\($0)") }
        }
        if let value = o["type"] {
            guard let type = value.string.flatMap(ValueType.init(rawValue:)) else { throw CompositionError(.schema, "table.type", pointer: at + "/type") }
            column.type = type
        }
        if let value = o["index"] {
            guard let isIndex = value.bool else { throw CompositionError(.schema, "type.boolean", pointer: at + "/index") }
            column.isIndex = isIndex
        }
        if let value = o["decimals"] {
            guard let decimals = value.number?.intValue, (0...6).contains(decimals), [.number, .percent].contains(column.type) else {
                throw CompositionError(.schema, "table.decimals", pointer: at + "/decimals")
            }
            column.decimals = decimals
        }
        if let value = o["unit"] {
            guard [.number, .integer].contains(column.type) else { throw CompositionError(.semantic, "table.unit", pointer: at + "/unit") }
            column.unit = try text(value, at + "/unit")
        }
        if let value = o["display"] {
            guard let display = value.string.flatMap(Display.init(rawValue:)) else { throw CompositionError(.schema, "table.display", pointer: at + "/display") }
            guard display == .value || ([.number, .integer, .percent].contains(column.type) && !column.isIndex) else {
                throw CompositionError(.semantic, "table.display.type", pointer: at + "/display")
            }
            column.display = display
        }
        if let value = o["maximum"] {
            guard column.display != .value else { throw CompositionError(.semantic, "table.maximum", pointer: at + "/maximum") }
            guard let number = value.number, number.isInteger, let maximum = number.intValue, (2...12).contains(maximum) else {
                throw CompositionError(.schema, "table.maximum", pointer: at + "/maximum")
            }
            column.maximum = maximum
        }
        if column.type == .currency || o["currency"] != nil {
            let code = try text(o["currency"], at + "/currency")
            guard column.type == .currency, code.utf8.count == 3, code.utf8.allSatisfy({ (65...90).contains($0) }) else {
                throw CompositionError(.semantic, "table.currency", pointer: at + "/currency")
            }
            column.currency = code
        }
        return column
    }

    private static func escape(_ key: String) -> String {
        key.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
    }
    static func object(_ wire: JSONValue, _ keys: Set<String>, _ at: String) throws -> [String: JSONValue] {
        guard let object = wire.object else { throw CompositionError(.schema, "type.object", pointer: at) }
        if let key = object.keys.sorted().first(where: { !keys.contains($0) }) { throw CompositionError(.schema, "unknownField", pointer: at + "/" + escape(key)) }
        return object
    }
    static func array(_ object: [String: JSONValue], _ key: String, _ at: String) throws -> [JSONValue] {
        guard let value = object[key] else { throw CompositionError(.schema, "required", pointer: at + "/" + key) }
        guard let array = value.array else { throw CompositionError(.schema, "type.array", pointer: at + "/" + key) }
        return array
    }
    static func text(_ value: JSONValue?, _ at: String) throws -> String {
        guard let value else { throw CompositionError(.schema, "required", pointer: at) }
        guard let text = value.string else { throw CompositionError(.schema, "type.string", pointer: at) }
        guard text.contains(where: { !$0.isWhitespace }) else { throw CompositionError(.schema, "string.empty", pointer: at) }
        return text
    }
    static func optionalText(_ value: JSONValue?, _ at: String) throws -> String? {
        if let value { try text(value, at) } else { nil }
    }

    /// A word of the template in the language of the document: English unless it is German or French.
    static func word(_ language: String, _ english: String, de: String, fr: String) -> String {
        switch language { case "de": de; case "fr": fr; default: english }
    }

    // MARK: Lowering

    var element: Node {
        let indices = columns.prefix(while: \.isIndex).count
        var children: [Node] = []
        if let title { children.append(Node("Title", ["value": .text(Self.literal(title)), "size": "sm"])) }
        children.append(Node("Table", [:], headings + body(indices)))
        if let note { children.append(Node("Caption", ["value": .text(Self.literal(note))])) }
        return Node("Col", ["gap": 3, "width": "100%"], children)
    }

    /// Widget text reads inline Markdown and entities. A table shows its values as supplied.
    static func literal(_ text: String) -> String {
        var out = ""
        for character in text {
            if "*_`~[]()#\\".contains(character) { out.append("\\") }
            out += character == "&" ? "&amp;" : String(character)
        }
        // `- ` and `+ ` would begin a list.
        if out.hasPrefix("- ") || out.hasPrefix("+ ") { out = out.prefix(1) + "\u{00A0}" + out.dropFirst(2) }
        return out
    }

    func cell(_ text: String?, type: ValueType, columns: Int = 1, rows: Int = 1, weight: Attr? = nil, center: Bool = false, bottom: Bool = false) -> Node {
        var attributes: [String: Attr] = [:]
        if center { attributes["align"] = "center" } else if type.alignsAtEnd { attributes["align"] = "end" }
        if columns > 1 { attributes["colSpan"] = .number(Double(columns)) }
        if rows > 1 { attributes["rowSpan"] = .number(Double(rows)) }
        if bottom { attributes["vAlign"] = "bottom" }
        var words: [String: Attr] = ["value": .text(text.map(Self.literal) ?? "\u{2013}"), "size": "sm"]
        if text == nil { words["color"] = "tertiary" }
        if let weight { words["weight"] = weight }
        if center { words["textAlign"] = "center" } else if type.alignsAtEnd { words["textAlign"] = "end" }
        return Node("Table.Cell", attributes, [Node("Text", words)])
    }

    /// A cell with a filled circle, and the number beside it when the column asks for it.
    private func circle(_ text: String, steps: Int, column: Column) -> Node {
        let radius = 8.0, line = 1.5, height = 20.0
        func point(_ share: Double, _ r: Double) -> String {
            let angle = share * 2 * Double.pi
            func short(_ v: Double) -> Double { (v * 1000).rounded() / 1000 + 0 }
            return "\(short(r * sin(angle))) \(short(-r * cos(angle)))"
        }
        func round(_ r: Double) -> String { "M\(-r) 0A\(r) \(r) 0 1 1 \(r) 0A\(r) \(r) 0 1 1 \(-r) 0Z" }
        let share = Double(steps) / Double(column.maximum), outer = radius - line / 2
        let alt = column.type == .percent ? text : {
            let language = NumberText(locale: locale).language
            return "\(text) " + Self.word(language, "of \(column.maximum)", de: "von \(column.maximum)", fr: "sur \(column.maximum)")
        }()
        // As high as a line of text, so it stands on the middle of its row. The ring lies in front and covers the edge of the filled part.
        var parts = [Node("Shape", ["kind": "path", "d": .text(round(outer)), "color": "blue", "strokeWidth": .number(line), "alt": .text(alt)])]
        if steps == column.maximum {
            parts.insert(Node("Shape", ["kind": "path", "d": .text(round(outer)), "fill": "blue", "strokeWidth": 0]), at: 0)
        } else if steps > 0 {
            let path = "M0 0L\(point(0, outer))A\(outer) \(outer) 0 \(share > 0.5 ? 1 : 0) 1 \(point(share, outer))Z"
            parts.insert(Node("Shape", ["kind": "path", "d": .text(path), "fill": "blue", "strokeWidth": 0]), at: 0)
        }
        let drawing = Node("Overlay", ["width": .points(2 * radius), "height": .points(height)], parts.map {
            Node("OverlayItem", ["x": .number(radius), "y": .number(height / 2)], [$0])
        })
        // Behind the number, so the circles of a column stand below each other.
        guard column.display == .filledCircleWithValue else { return Node("Table.Cell", ["align": "center"], [drawing]) }
        let words = Node("Text", ["value": .text(Self.literal(text)), "size": "sm", "textAlign": "end"])
        return Node("Table.Cell", ["align": "end"], [Node("Row", ["gap": 2, "align": "center", "justify": "end"], [words, drawing])])
    }

    /// One row for each level of headings. A label takes all rows below its last group.
    var headings: [Node] {
        let depth = (columns.map(\.group.count).max() ?? 0) + 1
        return (0..<depth).map { level in
            var cells: [Node] = [], index = 0
            while index < columns.count {
                let column = columns[index]
                if level < column.group.count {
                    let path = column.group.prefix(level + 1)
                    let first = index
                    while index < columns.count, columns[index].group.count > level, columns[index].group.prefix(level + 1) == path { index += 1 }
                    cells.append(cell(column.group[level], type: index - first > 1 ? .text : column.type, columns: index - first, center: index - first > 1))
                } else {
                    if level == column.group.count { cells.append(cell(column.label, type: column.type, rows: depth - level, center: column.isCentered, bottom: true)) }
                    index += 1
                }
            }
            return Node("Table.Row", ["header": true], cells)
        }
    }

    func body(_ indices: Int) -> [Node] {
        /// Whether a merged index cell of `level` begins in `row`.
        func begins(_ level: Int, _ row: Int) -> Bool { row == 0 || cells[row].prefix(level + 1) != cells[row - 1].prefix(level + 1) }
        return cells.indices.map { row in
            Node("Table.Row", [:], columns.indices.compactMap { index in
                let text = cells[row][index], type = columns[index].type
                guard index < indices else {
                    if let text, let full = steps[row][index] { return circle(text, steps: full, column: columns[index]) }
                    return cell(text, type: type, center: columns[index].isCentered)
                }
                guard index < indices - 1 else { return cell(text, type: type, weight: indices == 1 ? "medium" : nil) }
                guard begins(index, row) else { return nil }
                var end = row + 1
                while end < cells.count, !begins(index, end) { end += 1 }
                return cell(text, type: type, rows: end - row, weight: "medium")
            })
        }
    }
}

/// Writes one value of a column, or says why it is not of the column's type.
private struct ValueWriter {
    let numbers: NumberText

    func text(_ value: JSONValue, _ column: DataTable.Column, _ at: String) throws -> String {
        if column.type.isNumeric {
            guard let number = value.number, let double = number.doubleValue, double.isFinite else { throw CompositionError(.schema, "type.number", pointer: at) }
            switch column.type {
            case .integer:
                guard number.isInteger else { throw CompositionError(.schema, "type.integer", pointer: at) }
                return numbers.format(double, .integer, unit: column.unit)
            case .percent:
                guard let decimals = column.decimals else { return numbers.format(double, .percent) }
                return numbers.fixed(double * 100, decimals: decimals) + (numbers.language == "en" ? "%" : "\u{00A0}%")
            case .currency: return numbers.format(double, .currency, currency: column.currency)
            default:
                guard let decimals = column.decimals else { return numbers.format(double, .decimal, unit: column.unit) }
                return numbers.fixed(double, decimals: decimals) + (column.unit.map { $0 == "%" ? $0 : "\u{00A0}" + $0 } ?? "")
            }
        }
        if column.type == .boolean {
            guard let bool = value.bool else { throw CompositionError(.schema, "type.boolean", pointer: at) }
            return switch numbers.language { case "de": bool ? "Ja" : "Nein"; case "fr": bool ? "Oui" : "Non"; default: bool ? "Yes" : "No" }
        }
        let text = try DataTable.text(value, at)
        switch column.type {
        case .date:
            guard let (year, month, day) = Self.date(text) else { throw CompositionError(.schema, "table.date", pointer: at) }
            return switch numbers.language { case "de": "\(day).\(month).\(year)"; case "fr": "\(day)/\(month)/\(year)"; default: text }
        case .time:
            let parts = text.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let hour = Self.digits(parts[0], 2), let minute = Self.digits(parts[1], 2), hour < 24, minute < 60 else {
                throw CompositionError(.schema, "table.time", pointer: at)
            }
            return text
        default: return text
        }
    }

    private static func digits(_ text: Substring, _ count: Int) -> Int? {
        text.utf8.count == count && text.utf8.allSatisfy { (48...57).contains($0) } ? Int(text) : nil
    }
    private static func date(_ text: String) -> (Substring, Substring, Substring)? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = digits(parts[0], 4), let month = digits(parts[1], 2), let day = digits(parts[2], 2), (1...12).contains(month) else { return nil }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
        return (1...days).contains(day) ? (parts[0], parts[1], parts[2]) : nil
    }
}

extension ProfileTemplates {
    /// Lowers a table to a widget tree of the frame's width.
    public func lower(_ table: DataTable, frame: CompositionFrame) -> Result {
        let root = Node("Box", ["padding": .points(frame.padding?.doubleValue ?? 0), "background": "surface"], [finish == .refined ? table.refined : table.element])
        return Result(element: root.element, markup: root.markup, width: frame.width.doubleValue ?? 480, notes: [], limitations: [], fitCode: "table.fit", widens: true)
    }

    /// The object `key` of a document that has it in place of a `profile`, and the frame; nil for any other document.
    static func block(_ key: String, of document: JSONValue) throws -> (block: JSONValue, frame: CompositionFrame)? {
        guard let object = document.object, object[key] != nil, object["profile"] == nil else { return nil }
        let document = try DataTable.object(document, ["schemaVersion", key, "frame"], "")
        guard document["schemaVersion"]?.number?.intValue == 1 else { throw CompositionError(.schema, "schemaVersion", pointer: "/schemaVersion") }
        guard let frame = document["frame"], let block = document[key] else { throw CompositionError(.schema, "required", pointer: "/frame") }
        let surface: CompositionFrame
        do { surface = try CompositionFrame(wire: frame) } catch let error as CompositionError {
            throw CompositionError(error.stage, error.code, pointer: "/frame" + error.pointer)
        }
        for (name, value) in [("width", surface.width), ("height", surface.height)] {
            guard let number = value.doubleValue, number > 0, number <= 16_384 else { throw CompositionError(.schema, "number.range", pointer: "/frame/" + name) }
        }
        if let padding = surface.padding?.doubleValue, let width = surface.width.doubleValue {
            guard padding >= 0, 2 * padding < width else { throw CompositionError(.schema, "number.range", pointer: "/frame/padding") }
        }
        return (block, surface)
    }
}
