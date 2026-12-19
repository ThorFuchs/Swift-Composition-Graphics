// SPDX-License-Identifier: Apache-2.0

/// A position in markup source: zero-based offset in Unicode scalars, one-based line and column.
public struct SourceLocation: Hashable, Sendable, CustomStringConvertible {
    public let offset: Int
    public let line: Int
    public let column: Int

    public init(offset: Int, line: Int, column: Int) {
        self.offset = offset
        self.line = line
        self.column = column
    }

    public var description: String { "\(line):\(column)" }
}

/// One node of widget markup as written: an element, text between tags, or a braced
/// expression child such as `{" "}`. Names keep their source spelling; ``MarkupNode/canonicalName``
/// maps both spellings (`Table.Row`, `table-row`) to one name.
public indirect enum MarkupNode: Hashable, Sendable {
    case element(MarkupElement)
    case text(String)
    /// A braced child (`{count}`, `{"a"}`): kept as source, never evaluated.
    case expression(String)

    public var element: MarkupElement? {
        if case .element(let element) = self { return element }
        return nil
    }
}

public struct MarkupElement: Hashable, Sendable {
    /// The tag name as written, such as `Box`, `box` or `Table.Row`.
    public let name: String
    /// Attributes in source order. Names are unique within an element.
    public let attributes: [MarkupAttribute]
    public let children: [MarkupNode]
    /// Where the start tag begins.
    public let location: SourceLocation

    public init(name: String, attributes: [MarkupAttribute] = [], children: [MarkupNode] = [],
                location: SourceLocation = SourceLocation(offset: 0, line: 1, column: 1)) {
        self.name = name
        self.attributes = attributes
        self.children = children
        self.location = location
    }

    /// The lowercase name shared by ChatKit's spelling and the export dialect.
    public var canonicalName: String { WidgetVocabulary.canonical(name) }

    public subscript(_ name: String) -> MarkupValue? {
        attributes.first { $0.name == name }?.value
    }
}

public struct MarkupAttribute: Hashable, Sendable {
    public let name: String
    public let value: MarkupValue

    public init(name: String, value: MarkupValue) {
        self.name = name
        self.value = value
    }
}

/// An attribute value as written.
public indirect enum MarkupValue: Hashable, Sendable {
    /// A quoted string (`size="sm"`) or an unquoted token (`align=center`).
    case string(String)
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

    public var string: String? {
        switch self {
        case .string(let s): s
        case .expression: literal?.string
        default: nil
        }
    }

    public var number: Double? { literal?.number }

    /// True for `true`, a bare attribute, `"true"` and `{true}`.
    public var isTrue: Bool { literal?.bool == true || string == "true" }
}
