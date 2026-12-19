// SPDX-License-Identifier: Apache-2.0

/// A position in markup source: zero-based offset in Unicode scalars, one-based line and column.
public struct SourceLocation: Hashable, Sendable, CustomStringConvertible {
    /// The offset in Unicode scalars from the start of the source.
    public let offset: Int
    /// The line, from 1.
    public let line: Int
    /// The column in Unicode scalars, from 1.
    public let column: Int

    /// A location.
    public init(offset: Int, line: Int, column: Int) {
        self.offset = offset
        self.line = line
        self.column = column
    }

    /// `line:column`.
    public var description: String { "\(line):\(column)" }
}

/// One node of widget markup as written: an element, text between tags, or a braced
/// expression child such as `{" "}`. Names keep their source spelling; ``MarkupElement/canonicalName``
/// maps both spellings (`Table.Row`, `table-row`) to one name.
public indirect enum MarkupNode: Hashable, Sendable {
    /// A child element.
    case element(MarkupElement)
    /// Text between tags, with its spacing; character references are not yet decoded.
    case text(String)
    /// A braced child (`{count}`, `{"a"}`): kept as source, never evaluated.
    case expression(String)

    /// The element, when the node is one.
    public var element: MarkupElement? {
        if case .element(let element) = self { return element }
        return nil
    }
}

/// An element: its tag name as written, attributes in source order, children and location.
public struct MarkupElement: Hashable, Sendable {
    /// The tag name as written, such as `Box`, `box` or `Table.Row`.
    public let name: String
    /// Attributes in source order. Names are unique within an element.
    public let attributes: [MarkupAttribute]
    /// The children: elements, text and braced expressions, in source order.
    public let children: [MarkupNode]
    /// Where the start tag begins.
    public let location: SourceLocation

    /// An element, such as one a template builds.
    public init(name: String, attributes: [MarkupAttribute] = [], children: [MarkupNode] = [],
                location: SourceLocation = SourceLocation(offset: 0, line: 1, column: 1)) {
        self.name = name
        self.attributes = attributes
        self.children = children
        self.location = location
    }

    /// The lowercase name shared by ChatKit's spelling and the export dialect.
    public var canonicalName: String { WidgetVocabulary.canonical(name) }

    /// The value of the attribute `name`, matched exactly.
    public subscript(_ name: String) -> MarkupValue? {
        attributes.first { $0.name == name }?.value
    }
}

/// One attribute: `name="text"`, `name={…}`, `name=token` or a bare `name`.
public struct MarkupAttribute: Hashable, Sendable {
    /// The attribute name as written.
    public let name: String
    /// The value.
    public let value: MarkupValue

    /// An attribute `name` with `value`.
    public init(name: String, value: MarkupValue) {
        self.name = name
        self.value = value
    }
}

/// An attribute value as written.
public indirect enum MarkupValue: Hashable, Sendable {
    /// A quoted string (`size="sm"`) or an unquoted token (`align=center`).
    case string(String)
    /// A number in braces (`gap={3}`) or a bare numeric token (`gap=3`).
    case number(Double)
    /// `true`, `false`, or an attribute without a value (`<Badge pill>`).
    case bool(Bool)
    /// Markup inside braces, such as `marker={<icon name="eye"/>}`.
    case markup([MarkupNode])
    /// Any other braced value, as source: `{{ x: 4 }}` is `{ x: 4 }`. Read it with
    /// ``MarkupValue/literal``; nothing is ever evaluated.
    case expression(String)

    /// The value as a data literal. Expressions that are not plain literals become
    /// ``MarkupLiteral/code(_:)``; markup has no literal.
    public var literal: MarkupLiteral? {
        switch self {
        case .string(let s): .string(s)
        case .number(let n): .number(n)
        case .bool(let b): .bool(b)
        case .expression(let e): MarkupLiteral.parse(e)
        case .markup: nil
        }
    }

    /// The text of a string, token or braced string literal.
    public var string: String? {
        switch self {
        case .string(let s): s
        case .expression: literal?.string
        default: nil
        }
    }

    /// The number of a number or braced numeric literal.
    public var number: Double? { literal?.number }

    /// True for `true`, a bare attribute, `"true"` and `{true}`.
    public var isTrue: Bool { literal?.bool == true || string == "true" }
}
