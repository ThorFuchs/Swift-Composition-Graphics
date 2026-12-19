// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Why markup did not parse, and where.
public struct MarkupError: Error, Hashable, Sendable, CustomStringConvertible {
    /// Why parsing stopped.
    public enum Code: String, Hashable, Sendable {
        /// The source has no element.
        case empty
        /// The source exceeds ``MarkupLimits/maximumScalars``.
        case tooLarge
        /// Elements nest deeper than ``MarkupLimits/maximumDepth``.
        case tooDeep
        /// The source has more than ``MarkupLimits/maximumNodes`` nodes.
        case tooManyNodes
        /// Something other than `<` where an element must start.
        case expectedElement
        /// `<` without a tag name.
        case missingTagName
        /// A start tag without `>` or `/>`.
        case unterminatedStartTag
        /// An attribute name that cannot be read.
        case badAttribute
        /// An attribute value that is not quoted, braced or a plain token.
        case badAttributeValue
        /// The same attribute twice on one element.
        case duplicateAttribute
        /// A closing tag that does not match the open element.
        case closeMismatch
        /// The source ends inside an element.
        case unclosedElement
        /// Text outside the root element.
        case strayText
        /// More content after the root element.
        case trailingContent
    }

    /// Why parsing stopped.
    public let code: Code
    /// A sentence for people.
    public let message: String
    /// Where in the source.
    public let location: SourceLocation

    /// `line:column: message`.
    public var description: String { "\(location): \(message)" }
}

/// Limits that bound parsing work before anything is allocated for layout.
public struct MarkupLimits: Hashable, Sendable {
    /// The largest source, in Unicode scalars.
    public var maximumScalars: Int
    /// The deepest element nesting.
    public var maximumDepth: Int
    /// The most nodes in one tree.
    public var maximumNodes: Int

    /// Limits; the defaults are 1 Mi scalars, depth 64 and 50,000 nodes.
    public init(maximumScalars: Int = 1 << 20, maximumDepth: Int = 64, maximumNodes: Int = 50_000) {
        self.maximumScalars = maximumScalars
        self.maximumDepth = maximumDepth
        self.maximumNodes = maximumNodes
    }

    /// The default limits.
    public static let standard = MarkupLimits()
}

/// A piece of Markdown that may carry widgets.
public enum MarkupSegment: Hashable, Sendable {
    /// Markdown text between widgets, exactly as written.
    case markdown(String)
    /// A parsed widget with its exact source text.
    case widget(MarkupElement, source: String)
}

/// Parses widget markup: JSX-like tags in ChatKit's spelling (`<Box>`, `<Text value="…"/>`) or the
/// lowercase dialect of conversation exports (`<box>`, `<text>…</text>`).
///
/// ``parse(_:limits:)`` is strict: one root element that consumes the whole source, unique
/// attribute names, no stray text. ``split(_:limits:)`` is the tolerant reader for Markdown:
/// whatever does not parse stays Markdown, so no content is lost.
public enum MarkupParser {
    /// Parses one widget that is the entire source, apart from surrounding whitespace.
    public static func parse(_ source: String, limits: MarkupLimits = .standard) throws(MarkupError) -> MarkupElement {
        let chars = Array(source.unicodeScalars)
        var parser = Parser(chars: chars, strict: true, limits: limits)
        guard chars.count <= limits.maximumScalars else { throw parser.error(.tooLarge, "the source exceeds \(limits.maximumScalars) characters", at: 0) }
        parser.skipSpace()
        guard parser.position < chars.count else { throw parser.error(.empty, "the source is empty", at: 0) }
        guard chars[parser.position] == "<" else { throw parser.error(.expectedElement, "expected a tag", at: parser.position) }
        guard let root = parser.parseElement() else { throw parser.failure ?? parser.error(.expectedElement, "expected a tag", at: 0) }
        parser.skipSpace()
        guard parser.position == chars.count else { throw parser.error(.trailingContent, "content after the root element", at: parser.position) }
        return root
    }

    /// Splits Markdown into Markdown and widgets. A widget starts where a known root tag opens a
    /// line outside a code fence; a candidate that does not parse stays Markdown.
    public static func split(_ text: String, limits: MarkupLimits = .standard) -> [MarkupSegment] {
        guard text.contains("<") else { return [.markdown(text)] }
        let chars = Array(text.unicodeScalars)
        guard chars.count <= limits.maximumScalars else { return [.markdown(text)] }
        var segments: [MarkupSegment] = []
        var markdownStart = 0
        var i = 0
        var inFence = false
        var lineStart = true
        func flush(_ end: Int) {
            guard end > markdownStart else { return }
            let piece = String(String.UnicodeScalarView(chars[markdownStart..<end]))
            if !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { segments.append(.markdown(piece)) }
        }
        while i < chars.count {
            if lineStart {
                var j = i
                while j < chars.count, chars[j] == " " || chars[j] == "\t" { j += 1 }
                if j + 2 < chars.count, chars[j] == "`", chars[j + 1] == "`", chars[j + 2] == "`" {
                    inFence.toggle()
                } else if !inFence, j + 1 < chars.count, chars[j] == "<", chars[j + 1] == "/",
                          let name = tagName(chars, at: j + 1).map(WidgetVocabulary.canonical),
                          WidgetVocabulary.strayClosers.contains(name),
                          let close = chars[j...].firstIndex(of: ">") {
                    // A stray closing tag (the model closed more than it opened) carries no content.
                    flush(i)
                    i = close + 1
                    markdownStart = i
                    lineStart = false
                    continue
                } else if !inFence, j < chars.count, chars[j] == "<",
                          let name = tagName(chars, at: j).map(WidgetVocabulary.canonical),
                          WidgetVocabulary.rootTags.contains(name) {
                    var parser = Parser(chars: chars, strict: false, limits: limits)
                    parser.position = j
                    if let element = parser.parseElement() {
                        flush(i)
                        segments.append(.widget(element, source: String(String.UnicodeScalarView(chars[j..<parser.position]))))
                        i = parser.position
                        markdownStart = i
                        lineStart = false
                        continue
                    }
                }
            }
            lineStart = chars[i] == "\n"
            i += 1
        }
        flush(chars.count)
        return segments.isEmpty ? [.markdown(text)] : segments
    }

    static func tagName(_ chars: [Unicode.Scalar], at index: Int) -> String? {
        var j = index + 1
        var name = String.UnicodeScalarView()
        while j < chars.count, isNameChar(chars[j]) { name.append(chars[j]); j += 1 }
        return name.isEmpty ? nil : String(name)
    }

    static func isNameChar(_ c: Unicode.Scalar) -> Bool {
        (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c == "-" || c == "_" || c == "." || c == ":"
    }

    /// Recursive descent over Unicode scalars with bounded depth and node count.
    struct Parser {
        let chars: [Unicode.Scalar]
        let strict: Bool
        let limits: MarkupLimits
        var position = 0
        var depth = 0
        var nodes = 0
        /// The first error of the last failed parse.
        var failure: MarkupError?
        private var lineStarts: [Int] = []

        init(chars: [Unicode.Scalar], strict: Bool, limits: MarkupLimits) {
            self.chars = chars
            self.strict = strict
            self.limits = limits
        }

        mutating func location(_ offset: Int) -> SourceLocation {
            if lineStarts.isEmpty {
                lineStarts = [0]
                for (i, c) in chars.enumerated() where c == "\n" { lineStarts.append(i + 1) }
            }
            var low = 0, high = lineStarts.count - 1
            while low < high {
                let mid = (low + high + 1) / 2
                if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
            }
            return SourceLocation(offset: offset, line: low + 1, column: offset - lineStarts[low] + 1)
        }

        mutating func error(_ code: MarkupError.Code, _ message: String, at offset: Int) -> MarkupError {
            MarkupError(code: code, message: message, location: location(offset))
        }

        mutating func fail(_ code: MarkupError.Code, _ message: String, at offset: Int) -> MarkupElement? {
            if failure == nil { failure = error(code, message, at: offset) }
            return nil
        }

        mutating func skipSpace() { while position < chars.count, chars[position].properties.isWhitespace { position += 1 } }

        mutating func name() -> String? {
            let start = position
            while position < chars.count, MarkupParser.isNameChar(chars[position]) { position += 1 }
            return position > start ? String(String.UnicodeScalarView(chars[start..<position])) : nil
        }

        mutating func parseElement() -> MarkupElement? {
            let start = position
            guard depth < limits.maximumDepth else { return fail(.tooDeep, "nesting exceeds \(limits.maximumDepth) levels", at: start) }
            nodes += 1
            guard nodes <= limits.maximumNodes else { return fail(.tooManyNodes, "more than \(limits.maximumNodes) nodes", at: start) }
            guard position < chars.count, chars[position] == "<" else { return fail(.expectedElement, "expected a tag", at: start) }
            depth += 1
            defer { depth -= 1 }
            position += 1
            guard let tag = name() else { return fail(.missingTagName, "a tag without a name", at: start) }
            var attributes: [MarkupAttribute] = []
            while true {
                skipSpace()
                guard position < chars.count else { return fail(.unterminatedStartTag, "unterminated start tag <\(tag)>", at: start) }
                if chars[position] == "/" {
                    guard position + 1 < chars.count, chars[position + 1] == ">" else {
                        return fail(.unterminatedStartTag, "expected /> in <\(tag)>", at: position)
                    }
                    position += 2
                    return MarkupElement(name: tag, attributes: attributes, children: [], location: location(start))
                }
                if chars[position] == ">" { position += 1; break }
                if chars[position] == "{" {
                    // A spread such as {...props}: template code. Skip it.
                    let at = position
                    guard braced() != nil else { return fail(.badAttributeValue, "unbalanced braces in <\(tag)>", at: at) }
                    continue
                }
                let keyStart = position
                guard let key = name() else { return fail(.badAttribute, "bad attribute in <\(tag)>", at: keyStart) }
                skipSpace()
                var value = MarkupValue.bool(true)
                if position < chars.count, chars[position] == "=" {
                    position += 1
                    skipSpace()
                    let valueStart = position
                    guard let v = attributeValue() else { return fail(.badAttributeValue, "bad value for \(key) in <\(tag)>", at: valueStart) }
                    value = v
                }
                if let existing = attributes.firstIndex(where: { $0.name == key }) {
                    if strict { return fail(.duplicateAttribute, "duplicate attribute \(key) in <\(tag)>", at: keyStart) }
                    attributes.remove(at: existing)
                }
                attributes.append(MarkupAttribute(name: key, value: value))
            }
            let lower = tag.lowercased()
            if lower == "br" || lower == "hr" || lower == "img" {
                return MarkupElement(name: tag, attributes: attributes, children: [], location: location(start))
            }
            var children: [MarkupNode] = []
            var textStart = position
            func flushText(_ end: Int) {
                guard end > textStart else { return }
                let text = String(String.UnicodeScalarView(chars[textStart..<end]))
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { children.append(.text(text)) }
            }
            while position < chars.count {
                let c = chars[position]
                if c == "<", position + 1 < chars.count {
                    if chars[position + 1] == "/" {
                        flushText(position)
                        let closeStart = position
                        position += 2
                        guard let closing = name(), closing == tag else {
                            return fail(.closeMismatch, "expected </\(tag)>", at: closeStart)
                        }
                        skipSpace()
                        guard position < chars.count, chars[position] == ">" else {
                            return fail(.closeMismatch, "expected > after </\(tag)", at: position)
                        }
                        position += 1
                        return MarkupElement(name: tag, attributes: attributes, children: children, location: location(start))
                    }
                    if chars[position + 1].properties.isAlphabetic {
                        flushText(position)
                        let save = position
                        if let child = parseElement() {
                            children.append(.element(child))
                            textStart = position
                            continue
                        }
                        if strict { return nil }
                        // A literal "<" in text, such as "a < b".
                        failure = nil
                        position = save + 1
                        textStart = save
                        continue
                    }
                }
                if c == "{" {
                    flushText(position)
                    let at = position
                    guard let inner = braced() else {
                        if strict { return fail(.badAttributeValue, "unbalanced braces", at: at) }
                        position = at + 1
                        textStart = at
                        continue
                    }
                    let trimmed = inner.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.hasPrefix("/*") && trimmed.hasSuffix("*/") {
                        // A JSX comment.
                    } else if case .string(let s) = MarkupLiteral.parse(trimmed) {
                        children.append(.text(s))
                    } else if !trimmed.isEmpty {
                        children.append(.expression(trimmed))
                    }
                    textStart = position
                    continue
                }
                position += 1
            }
            return fail(.unclosedElement, "<\(tag)> is not closed", at: start)
        }

        /// Reads `{…}` with balanced braces and quotes; returns the inner source.
        mutating func braced() -> String? {
            guard position < chars.count, chars[position] == "{" else { return nil }
            let start = position + 1
            var level = 0
            var quote: Unicode.Scalar?
            while position < chars.count {
                let c = chars[position]
                if let q = quote {
                    if c == "\\" { position += 2; continue }
                    if c == q { quote = nil }
                } else if c == "\"" || c == "'" || c == "`" {
                    quote = c
                } else if c == "{" {
                    level += 1
                } else if c == "}" {
                    level -= 1
                    if level == 0 { break }
                }
                position += 1
            }
            guard position < chars.count else { return nil }
            let inner = String(String.UnicodeScalarView(chars[start..<position]))
            position += 1
            return inner
        }

        mutating func attributeValue() -> MarkupValue? {
            guard position < chars.count else { return nil }
            let c = chars[position]
            if c == "\"" || c == "'" {
                position += 1
                let start = position
                while position < chars.count, chars[position] != c { position += 1 }
                guard position < chars.count else { return nil }
                let s = String(String.UnicodeScalarView(chars[start..<position]))
                position += 1
                return .string(MarkupEntities.decode(s))
            }
            if c != "{" {
                // An unquoted value (`align=center`, `gap=2`): not JSX, but models write it.
                let start = position
                while position < chars.count, !chars[position].properties.isWhitespace, chars[position] != ">",
                      !(chars[position] == "/" && position + 1 < chars.count && chars[position + 1] == ">") { position += 1 }
                guard position > start else { return nil }
                let token = String(String.UnicodeScalarView(chars[start..<position]))
                if token == "true" { return .bool(true) }
                if token == "false" { return .bool(false) }
                if let n = Double(token), n.isFinite { return .number(n) }
                return .string(token)
            }
            guard let raw = braced() else { return nil }
            let inner = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if inner == "true" { return .bool(true) }
            if inner == "false" { return .bool(false) }
            if let n = Double(inner), n.isFinite { return .number(n) }
            if inner.hasPrefix("<") {
                var nested = Parser(chars: Array(inner.unicodeScalars), strict: false, limits: limits)
                nested.depth = depth
                if let element = nested.parseElement() { return .markup([.element(element)]) }
            }
            if case .string(let s) = MarkupLiteral.parse(inner) { return .string(s) }
            return .expression(inner)
        }
    }
}

/// The HTML character references that JSX accepts in text.
public enum MarkupEntities {
    static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "mdash": "\u{2014}", "ndash": "\u{2013}", "hellip": "\u{2026}", "middot": "\u{00B7}", "times": "\u{00D7}",
        "rarr": "\u{2192}", "larr": "\u{2190}", "bull": "\u{2022}", "copy": "\u{00A9}", "deg": "\u{00B0}",
    ]

    /// Decodes `&amp;`, `&#39;`, `&#x2014;` and the named references above; anything else stays.
    public static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(12).firstIndex(of: ";") {
                let name = after[..<semi]
                var replacement: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    replacement = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) }
                } else if name.hasPrefix("#") {
                    replacement = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) }
                } else {
                    replacement = named[String(name)]
                }
                if let replacement {
                    out += replacement
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            out += "&"
            rest = after
        }
        return out + rest
    }
}
