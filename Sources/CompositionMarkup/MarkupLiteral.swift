// SPDX-License-Identifier: Apache-2.0

import Foundation

/// A JavaScript object or array literal from a widget attribute: `padding={{ x: 4 }}`,
/// `options={[{ label: "A", value: "a" }]}`, `content={{ chartType: "bar", data: [...] }}`.
///
/// Data only. The reader accepts JSON plus unquoted keys, single quotes, plain template strings,
/// trailing commas and comments, and never evaluates code. Anything else, such as
/// `i === 3 ? "a" : "b"` or `${…}`, stays ``code(_:)`` so the caller can fall back to a default.
public indirect enum MarkupLiteral: Hashable, Sendable {
    /// One member of an object literal, in source order.
    public struct Member: Hashable, Sendable {
        /// The key, unquoted.
        public let key: String
        /// The value.
        public let value: MarkupLiteral
        /// A member `key: value`.
        public init(key: String, value: MarkupLiteral) {
            self.key = key
            self.value = value
        }
    }

    /// Members in source order.
    case object([Member])
    /// Items in source order.
    case array([MarkupLiteral])
    /// A string in any of the three quote styles, with escapes resolved.
    case string(String)
    /// A finite number.
    case number(Double)
    /// `true` or `false`.
    case bool(Bool)
    /// `null` or `undefined`.
    case null
    /// Source that is not a plain literal: an expression, an identifier or markup.
    case code(String)

    /// The last member named `key`, when the literal is an object.
    public subscript(key: String) -> MarkupLiteral? {
        if case .object(let members) = self { return members.last { $0.key == key }?.value }
        return nil
    }

    /// The text of a string, or a number or Boolean written as text.
    public var string: String? {
        switch self {
        case .string(let s): s
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
        default: nil
        }
    }

    /// The number, or a string that reads as one.
    public var number: Double? {
        switch self {
        case .number(let n): n
        case .string(let s): Double(s.hasSuffix("px") ? String(s.dropLast(2)) : s)
        default: nil
        }
    }

    /// The Boolean, when the literal is `true` or `false`.
    public var bool: Bool? { if case .bool(let b) = self { return b }; return nil }
    /// The items, when the literal is an array.
    public var array: [MarkupLiteral]? { if case .array(let a) = self { return a }; return nil }
    /// The members, when the literal is an object.
    public var members: [Member]? { if case .object(let m) = self { return m }; return nil }
    /// Whether the literal is an object.
    public var isObject: Bool { members != nil }

    /// Parses a whole literal. Input that is not a complete literal becomes ``code(_:)``.
    public static func parse(_ source: String) -> MarkupLiteral {
        var reader = Reader(chars: Array(source.unicodeScalars))
        reader.skip()
        guard let value = reader.value(), reader.skipAndAtEnd() else {
            return .code(source.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return value
    }

    struct Reader {
        let chars: [Unicode.Scalar]
        var i = 0
        var depth = 0

        var atEnd: Bool { i >= chars.count }
        var current: Unicode.Scalar? { i < chars.count ? chars[i] : nil }

        mutating func skip() {
            while i < chars.count {
                if chars[i].properties.isWhitespace { i += 1; continue }
                if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                    while i < chars.count, chars[i] != "\n" { i += 1 }
                    continue
                }
                if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                    i += 2
                    while i + 1 < chars.count, !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                    i = min(chars.count, i + 2)
                    continue
                }
                break
            }
        }

        mutating func skipAndAtEnd() -> Bool {
            skip()
            return atEnd
        }

        mutating func value() -> MarkupLiteral? {
            guard depth < 64, let c = current else { return nil }
            depth += 1
            defer { depth -= 1 }
            switch c {
            case "{": return object()
            case "[": return array()
            case "\"", "'", "`": return quoted().map(MarkupLiteral.string)
            default:
                if c == "-" || c == "+" || c == "." || ("0"..."9").contains(c) { return number() }
                guard let word = identifier() else { return nil }
                switch word {
                case "true": return .bool(true)
                case "false": return .bool(false)
                case "null", "undefined": return .null
                default: return nil
                }
            }
        }

        mutating func object() -> MarkupLiteral? {
            i += 1
            var members: [Member] = []
            while true {
                skip()
                guard let c = current else { return nil }
                if c == "}" { i += 1; return .object(members) }
                let key: String
                if c == "\"" || c == "'" {
                    guard let k = quoted() else { return nil }
                    key = k
                } else if let k = identifier() ?? numberToken() {
                    key = k
                } else {
                    return nil
                }
                skip()
                if current == "," || current == "}" {
                    // Shorthand `{ label }` names a variable, not data.
                    members.append(Member(key: key, value: .code(key)))
                } else {
                    guard current == ":" else { return nil }
                    i += 1
                    skip()
                    guard let v = value() else { return nil }
                    members.append(Member(key: key, value: v))
                }
                skip()
                if current == "," { i += 1; continue }
                if current == "}" { i += 1; return .object(members) }
                return nil
            }
        }

        mutating func array() -> MarkupLiteral? {
            i += 1
            var items: [MarkupLiteral] = []
            while true {
                skip()
                guard let c = current else { return nil }
                if c == "]" { i += 1; return .array(items) }
                guard let v = value() else { return nil }
                items.append(v)
                skip()
                if current == "," { i += 1; continue }
                if current == "]" { i += 1; return .array(items) }
                return nil
            }
        }

        mutating func quoted() -> String? {
            guard let quote = current else { return nil }
            i += 1
            var out = String.UnicodeScalarView()
            while let c = current {
                if c == quote { i += 1; return String(out) }
                if quote == "`", c == "$", i + 1 < chars.count, chars[i + 1] == "{" { return nil }
                if c == "\\", i + 1 < chars.count {
                    let n = chars[i + 1]
                    i += 2
                    switch n {
                    case "n": out.append("\n")
                    case "t": out.append("\t")
                    case "r": out.append("\r")
                    case "u":
                        let hex = String(String.UnicodeScalarView(chars[i..<min(chars.count, i + 4)]))
                        if hex.count == 4, let v = UInt32(hex, radix: 16), let s = Unicode.Scalar(v) {
                            out.append(s)
                            i += 4
                        } else {
                            out.append("u")
                        }
                    default: out.append(n)
                    }
                    continue
                }
                out.append(c)
                i += 1
            }
            return nil
        }

        mutating func numberToken() -> String? {
            let start = i
            while let c = current, ("0"..."9").contains(c) || c == "." || c == "-" || c == "+" || c == "e" || c == "E" { i += 1 }
            return i > start ? String(String.UnicodeScalarView(chars[start..<i])) : nil
        }

        mutating func number() -> MarkupLiteral? {
            let start = i
            guard let token = numberToken(), let n = Double(token), n.isFinite else { i = start; return nil }
            return .number(n)
        }

        mutating func identifier() -> String? {
            let start = i
            while let c = current, c.properties.isAlphabetic || ("0"..."9").contains(c) || c == "_" || c == "$" || c == "-" { i += 1 }
            return i > start ? String(String.UnicodeScalarView(chars[start..<i])) : nil
        }
    }
}
