// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// Something the engine could not draw as written. Nothing is dropped silently: unknown tags,
/// unevaluated expressions, unknown icons and overflow are reported here.
public struct Diagnostic: Hashable, Sendable, CustomStringConvertible {
    public enum Severity: String, Hashable, Sendable { case info, warning }
    public enum Code: String, Hashable, Sendable {
        case unknownTag, notYetSupported, expressionNotEvaluated, unknownIcon, imageNotLoaded
        case overflow, truncated, archivedControl
    }

    public let severity: Severity
    public let code: Code
    public let message: String
    /// The widget's path in the tree, such as `box/row[1]/text[0]`.
    public let path: String

    public var description: String { "\(severity.rawValue) \(code.rawValue) at \(path): \(message)" }
}

/// A node of the normalized widget tree: one canonical kind, its attributes, inline text and children.
public struct Widget: Hashable, Sendable {
    public enum Axis: Hashable, Sendable { case vertical, horizontal }
    public enum TextRole: Hashable, Sendable { case text, title, caption, label, markdown, code }
    public enum Kind: Hashable, Sendable {
        case stack(Axis)
        case grid
        case text(TextRole)
        case badge
        case icon
        case divider
        case spacer
        case image
        case button
        case checkbox
        case field
        /// A tag that this wave does not draw yet: a labeled frame stands in.
        case placeholder
    }

    public var kind: Kind
    /// The canonical tag name, such as `row` or `table-row`.
    public var name: String
    public var attributes: [String: MarkupValue]
    public var runs: [InlineRun]
    public var children: [Widget]
    public var path: String
    /// The axis of the parent stack (dividers and spacers follow it).
    public var parentAxis: Axis

    public subscript(_ key: String) -> MarkupLiteral? { attributes[key]?.literal }
    public func string(_ key: String) -> String? { attributes[key]?.string }
    public func isTrue(_ key: String) -> Bool { attributes[key]?.isTrue ?? false }
}

/// Turns parsed markup into the normalized widget tree.
struct WidgetBuilder {
    var diagnostics: [Diagnostic] = []

    static let verticalContainers: Set<String> = [
        "box", "col", "card", "listview", "form", "pressable", "list-item", "grid-item", "transition",
        "thead", "tbody", "tfoot", "span", "p", "main", "article", "nav", "section", "div", "escape", "kbd", "math",
    ]
    static let fields: Set<String> = ["select", "input", "textarea", "date-picker"]
    static let deferred: Set<String> = ["table", "chart", "radio-group", "segmented-control", "svg", "entity"]

    mutating func build(_ element: MarkupElement, path: String, parentAxis: Widget.Axis = .vertical) -> Widget {
        let name = element.canonicalName
        var attributes: [String: MarkupValue] = [:]
        for attribute in element.attributes { attributes[attribute.name] = attribute.value }
        for (key, value) in attributes {
            if case .expression(let source) = value, case .code = MarkupLiteral.parse(source) {
                note(.info, .expressionNotEvaluated, "\(key)={\(source.prefix(40))} is template code and keeps its default", path)
            }
        }
        var widget = Widget(kind: .stack(.vertical), name: name, attributes: attributes, runs: [], children: [], path: path, parentAxis: parentAxis)

        switch name {
        case "row":
            widget.kind = .stack(.horizontal)
        case "box":
            widget.kind = .stack(attributes["direction"]?.string == "row" ? .horizontal : .vertical)
        case "list":
            widget.kind = .stack(.vertical)
        case "grid":
            widget.kind = .grid
        case "text", "title", "caption", "label", "markdown", "link", "a", "codeblock", "b", "strong", "em", "i":
            let role: Widget.TextRole = switch name {
            case "title": .title
            case "caption": .caption
            case "label": .label
            case "markdown": .markdown
            case "codeblock": .code
            default: .text
            }
            widget.kind = .text(role)
            if element.children.contains(where: { if case .expression = $0 { true } else { false } }) {
                note(.info, .expressionNotEvaluated, "template code in the text is left out", path)
            }
            let source = attributes["value"]?.string ?? attributes["code"]?.string ?? Self.text(of: element.children)
            if role == .code {
                widget.runs = [InlineRun(source, code: true)]
            } else {
                widget.runs = InlineMarkdown.parse(Self.clean(MarkupEntities.decode(source)))
                if name == "link" || name == "a" { for i in widget.runs.indices { widget.runs[i].link = true } }
                if ["b", "strong"].contains(name) { for i in widget.runs.indices { widget.runs[i].bold = true } }
                if ["em", "i"].contains(name) { for i in widget.runs.indices { widget.runs[i].italic = true } }
            }
            return widget
        case "badge", "button", "checkbox":
            widget.kind = name == "badge" ? .badge : name == "button" ? .button : .checkbox
            let label = attributes["label"]?.string ?? Self.text(of: element.children)
            widget.runs = InlineMarkdown.parse(Self.clean(MarkupEntities.decode(label)))
            if name != "badge" { note(.info, .archivedControl, "<\(name)> is drawn in its saved state; actions never run", path) }
            return widget
        case "icon":
            widget.kind = .icon
            if let iconName = attributes["name"]?.string, !IconCatalog.icon(named: iconName).isKnown {
                note(.info, .unknownIcon, "icon \(iconName) is unknown; a neutral symbol stands in", path)
            }
            return widget
        case "divider", "hr":
            widget.kind = .divider
            return widget
        case "spacer":
            widget.kind = .spacer
            return widget
        case "br":
            widget.kind = .spacer
            widget.attributes["minSize"] = .number(4)
            return widget
        case "image":
            widget.kind = .image
            note(.info, .imageNotLoaded, "images are never fetched; a frame stands in", path)
            return widget
        case "cite", "filecite":
            widget.kind = .spacer
            widget.attributes["minSize"] = .number(0)
            return widget
        default:
            if Self.fields.contains(name) {
                widget.kind = .field
                note(.info, .archivedControl, "<\(name)> is drawn in its saved state", path)
                return widget
            }
            if Self.deferred.contains(name) {
                widget.kind = .placeholder
                note(.warning, .notYetSupported, "<\(element.name)> is drawn as a placeholder in this version", path)
                return widget
            }
            if !Self.verticalContainers.contains(name) {
                note(.warning, .unknownTag, "<\(element.name)> is unknown and drawn as a vertical box", path)
            }
            widget.kind = .stack(attributes["direction"]?.string == "row" ? .horizontal : .vertical)
        }

        let axis: Widget.Axis = if case .stack(let a) = widget.kind { a } else { .vertical }
        var counts: [String: Int] = [:]
        var children: [Widget] = []
        for child in element.children {
            switch child {
            case .element(let e):
                let childName = e.canonicalName
                let index = counts[childName, default: 0]
                counts[childName] = index + 1
                children.append(build(e, path: "\(path)/\(childName)[\(index)]", parentAxis: axis))
            case .text(let raw):
                let text = Self.clean(MarkupEntities.decode(raw))
                guard !text.isEmpty else { continue }
                let index = counts["#text", default: 0]
                counts["#text"] = index + 1
                children.append(Widget(kind: .text(.text), name: "#text", attributes: [:], runs: InlineMarkdown.parse(text),
                                       children: [], path: "\(path)/#text[\(index)]", parentAxis: axis))
            case .expression(let source):
                note(.info, .expressionNotEvaluated, "{\(source.prefix(40))} is template code and is left out", path)
            }
        }
        if name == "list" { children = children.map { listItem($0, element: element) } }
        widget.children = children
        return widget
    }

    /// A list item drawn as a row of its marker and its content.
    func listItem(_ item: Widget, element: MarkupElement) -> Widget {
        var marker = Widget(kind: .text(.text), name: "#marker", attributes: [:], runs: [InlineRun("\u{2022}")], children: [],
                            path: item.path + "/#marker", parentAxis: .horizontal)
        if case .markup(let nodes)? = element["marker"], let first = nodes.first?.element {
            var builder = WidgetBuilder()
            marker = builder.build(first, path: item.path + "/#marker", parentAxis: .horizontal)
        }
        var content = item
        content.parentAxis = .horizontal
        content.attributes["flex"] = .number(1)
        return Widget(kind: .stack(.horizontal), name: "#list-row", attributes: ["gap": .number(2), "align": .string("start")],
                      runs: [], children: [marker, content], path: item.path, parentAxis: .vertical)
    }

    mutating func note(_ severity: Diagnostic.Severity, _ code: Diagnostic.Code, _ message: String, _ path: String) {
        diagnostics.append(Diagnostic(severity: severity, code: code, message: message, path: path))
    }

    /// Text content of children, with nested elements contributing their text.
    static func text(of nodes: [MarkupNode]) -> String {
        nodes.map { node in
            switch node {
            case .text(let t): t
            case .expression: ""
            case .element(let e):
                switch e.canonicalName {
                case "br": "\n"
                case "b", "strong": "**" + text(of: e.children) + "**"
                case "em", "i": "*" + text(of: e.children) + "*"
                case "code": "`" + text(of: e.children) + "`"
                default: text(of: e.children)
                }
            }
        }.joined()
    }

    /// Keeps the line structure of text children but drops the markup's indentation.
    static func clean(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
