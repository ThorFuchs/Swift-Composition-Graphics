// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionMarkup

/// A small builder for widget markup trees. Templates write ChatKit's spelling, so the tree a
/// profile produces is the same tree a model could have written as markup.
struct Node {
    var name: String
    var attributes: [String: MarkupValue] = [:]
    var children: [Node] = []

    init(_ name: String, _ attributes: [String: Attr] = [:], _ children: [Node] = []) {
        self.name = name
        self.attributes = attributes.mapValues(\.value)
        self.children = children
    }

    var element: MarkupElement {
        let location = SourceLocation(offset: 0, line: 1, column: 1)
        return MarkupElement(name: name,
                             attributes: attributes.keys.sorted().map { MarkupAttribute(name: $0, value: attributes[$0]!) },
                             children: children.map { .element($0.element) }, location: location)
    }

    /// The tree written as markup, for inspection and tests.
    var markup: String { Self.write(self, indent: "") }

    static func write(_ node: Node, indent: String) -> String {
        var head = indent + "<" + node.name
        for key in node.attributes.keys.sorted() {
            head += " " + key + "=" + Attr.source(node.attributes[key]!)
        }
        guard !node.children.isEmpty else { return head + " />" }
        return head + ">\n" + node.children.map { write($0, indent: indent + "  ") }.joined(separator: "\n") + "\n" + indent + "</" + node.name + ">"
    }
}

/// An attribute value as a template writes it.
enum Attr: ExpressibleByStringLiteral, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral {
    case value(MarkupValue)

    init(stringLiteral value: String) { self = .value(.string(value)) }
    init(floatLiteral value: Double) { self = .value(.number(value)) }
    init(integerLiteral value: Int) { self = .value(.number(Double(value))) }
    init(booleanLiteral value: Bool) { self = .value(.bool(value)) }

    static func text(_ s: String) -> Attr { .value(.string(s)) }
    static func number(_ n: Double) -> Attr { .value(.number(n)) }
    /// Points, written as `"Npx"` so that they are not read as 4-point units.
    static func points(_ n: Double) -> Attr { .value(.string(Self.number(n) + "px")) }
    /// A data literal (arrays and objects), written as JSON in braces.
    static func literal(_ v: JSONLiteral) -> Attr { .value(.expression(v.source)) }

    var value: MarkupValue { if case .value(let v) = self { v } else { .bool(false) } }

    static func number(_ n: Double) -> String {
        if n == n.rounded(), abs(n) < 1e15 { return String(Int(n)) }
        return String(n)
    }

    static func source(_ value: MarkupValue) -> String {
        switch value {
        case .string(let s): JSONLiteral.string(s).source
        case .number(let n): "{" + number(n) + "}"
        case .bool(let b): "{" + (b ? "true" : "false") + "}"
        case .expression(let e): "{" + e + "}"
        case .markup: "{}"
        }
    }
}

/// JSON written for the markup literal reader.
indirect enum JSONLiteral {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONLiteral])
    case object([(String, JSONLiteral)])

    var source: String {
        switch self {
        case .string(let s):
            var out = "\""
            for scalar in s.unicodeScalars {
                switch scalar {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "\t": out += "\\t"
                case "\r": out += "\\r"
                default:
                    if scalar.value < 0x20 || scalar == "{" || scalar == "}" || scalar == "<" || scalar == ">" {
                        let hex = String(scalar.value, radix: 16)
                        out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                    } else {
                        out.unicodeScalars.append(scalar)
                    }
                }
            }
            return out + "\""
        case .number(let n): return Attr.number(n)
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        case .array(let items): return "[" + items.map(\.source).joined(separator: ", ") + "]"
        case .object(let members): return "{ " + members.map { JSONLiteral.string($0.0).source + ": " + $0.1.source }.joined(separator: ", ") + " }"
        }
    }
}

extension JSONValue {
    var double: Double? { number?.doubleValue }
    var int: Int? { number?.intValue }
    func string(_ key: String) -> String? { self[key]?.string }
    func double(_ key: String) -> Double? { self[key]?.double }
    func integer(_ key: String) -> Int? { self[key]?.int }
    func bool(_ key: String) -> Bool? { self[key]?.bool }
    func items(_ key: String) -> [JSONValue] { self[key]?.array ?? [] }
}
