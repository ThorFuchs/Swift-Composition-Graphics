// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// Something the engine could not draw as written. Nothing is dropped silently: unknown tags,
/// unevaluated expressions, unknown icons and overflow are reported here.
public struct Diagnostic: Hashable, Sendable, CustomStringConvertible {
    /// How much a diagnostic matters for the drawing.
    public enum Severity: String, Hashable, Sendable {
        /// The drawing is as intended; something was simplified or left out by design.
        case info
        /// The drawing differs from what the markup asks for.
        case warning
    }
    /// What kind of thing the engine could not draw as written.
    public enum Code: String, Hashable, Sendable {
        /// A tag outside the vocabulary; it is drawn as a vertical box of its children.
        case unknownTag
        /// A known tag or prop that this version does not draw; a placeholder stands in.
        case notYetSupported
        /// Template code (`{count}`, `{#if}`, `x ? a : b`) was kept as source and not run.
        case expressionNotEvaluated
        /// An icon name outside the catalogue; a neutral symbol stands in.
        case unknownIcon
        /// An image or favicon; images are never fetched, a frame stands in.
        case imageNotLoaded
        /// Content needs more room than it has.
        case overflow
        /// Text or labels were cut or thinned to fit.
        case truncated
        /// A drawing of another renderer is shown smaller than it was made, and its text with it.
        case reduced
        /// An interactive control drawn in its saved state; actions never run.
        case archivedControl
    }

    /// Whether the drawing differs from the markup.
    public let severity: Severity
    /// The kind of problem.
    public let code: Code
    /// A sentence for people.
    public let message: String
    /// The widget's path in the tree, such as `box/row[1]/text[0]`.
    public let path: String

    /// `severity code at path: message`.
    public var description: String { "\(severity.rawValue) \(code.rawValue) at \(path): \(message)" }
}

/// A node of the normalized widget tree: one canonical kind, its attributes, inline text and children.
public struct Widget: Hashable, Sendable {
    /// The main axis of a stack.
    public enum Axis: Hashable, Sendable {
        /// Children top to bottom (`Col`, `Box`, `Card`).
        case vertical
        /// Children left to right (`Row`).
        case horizontal
    }
    /// The type scale a text widget uses.
    public enum TextRole: Hashable, Sendable {
        /// Body text (`Text`, plain text children, links).
        case text
        /// A heading (`Title`).
        case title
        /// Small secondary text (`Caption`).
        case caption
        /// A form or field label (`Label`).
        case label
        /// Text read as inline Markdown (`Markdown`).
        case markdown
        /// Monospaced code (`codeblock`).
        case code
    }
    /// What a widget draws.
    public enum Kind: Hashable, Sendable {
        /// A flex container along an axis.
        case stack(Axis)
        /// Equal columns, filled row by row.
        case grid
        /// Text in a role.
        case text(TextRole)
        /// A pill or tag with a label.
        case badge
        /// A Lucide icon.
        case icon
        /// A rule across the parent's cross axis.
        case divider
        /// Flexible or fixed empty space.
        case spacer
        /// A picture of the renderer's ``LocalAssets``, or a placeholder frame.
        case image
        /// Children at fixed positions, later ones on top.
        case overlay
        /// A line, polygon, ellipse, rectangle or path.
        case shape
        /// A button in its saved state.
        case button
        /// A checkbox with its label.
        case checkbox
        /// An input, textarea, select or date picker in its saved state.
        case field
        /// Rows of cells whose columns line up; children are `table-row` stacks of cells.
        case table
        /// A bar, line or area chart read from `content={{…}}` or ChatKit's props.
        case chart
        /// The circle of one radio option, selected or not.
        case radio(selected: Bool)
        /// A row of options with one selected.
        case segmented
        /// A tag that this wave does not draw yet: a labeled frame stands in.
        case placeholder
    }

    /// What the widget draws.
    public var kind: Kind
    /// The canonical tag name, such as `row` or `table-row`.
    public var name: String
    /// The attributes as written; templates and container props may add some.
    public var attributes: [String: MarkupValue]
    /// The inline text of text, badge, button and checkbox widgets.
    public var runs: [InlineRun]
    /// Child widgets, in order.
    public var children: [Widget]
    /// The widget's path in the tree, such as `card/row[0]/text[1]`; diagnostics name it.
    public var path: String
    /// The axis of the parent stack (dividers and spacers follow it).
    public var parentAxis: Axis

    /// The attribute `key` as a data literal.
    public subscript(_ key: String) -> MarkupLiteral? { attributes[key]?.literal }
    /// The attribute `key` as text.
    public func string(_ key: String) -> String? { attributes[key]?.string }
    /// Whether the attribute `key` is `true` (or present without a value).
    public func isTrue(_ key: String) -> Bool { attributes[key]?.isTrue ?? false }
}

/// Turns parsed markup into the normalized widget tree.
struct WidgetBuilder {
    var assets = LocalAssets()
    var diagnostics: [Diagnostic] = []

    static let verticalContainers: Set<String> = [
        "basic", "box", "col", "card", "listview", "form", "pressable", "list-item", "grid-item", "transition",
        "thead", "tbody", "tfoot", "table-cell", "td", "th", "span", "p", "main", "article", "nav", "section", "div", "escape", "kbd", "math", "overlay-item",
    ]
    static let fields: Set<String> = ["select", "input", "textarea", "date-picker"]
    static let deferred: Set<String> = ["svg", "entity"]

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
        case "list-item" where element.name.lowercased() == "listviewitem":
            // ChatKit's ListViewItem lays its children out in a row, centered.
            widget.kind = .stack(.horizontal)
            if widget.attributes["align"] == nil { widget.attributes["align"] = .string("center") }
        case "list":
            widget.kind = .stack(.vertical)
        case "grid":
            widget.kind = .grid
        case "table":
            widget.kind = .table
            widget.children = tableRows(element.children, path: path)
            return widget
        case "chart":
            if ChartSpec(widget) == nil {
                widget.kind = .placeholder
                note(.warning, .notYetSupported, "the chart has no data, series or x key that can be read", path)
            } else {
                widget.kind = .chart
            }
            return widget
        case "radio-group":
            return radioGroup(element, widget: widget, path: path)
        case "segmented-control":
            note(.info, .archivedControl, "<\(element.name)> is drawn in its saved state", path)
            if widget["options"]?.array?.isEmpty ?? true {
                widget.kind = .placeholder
                note(.warning, .notYetSupported, "the segmented control has no options", path)
            } else {
                widget.kind = .segmented
            }
            return widget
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
            if let problem = assets.problem(widget) { note(.info, .imageNotLoaded, problem, path) }
            if widget.isTrue("flush") { note(.info, .notYetSupported, "a flush image is drawn inside the padding", path) }
            return widget
        case "overlay":
            widget.kind = .overlay
            if Dimension(widget["width"]) == nil || Dimension(widget["height"]) == nil {
                note(.warning, .notYetSupported, "an overlay needs a width and a height; it is drawn without its missing extent", path)
            }
        case "shape":
            widget.kind = .shape
            if ShapeSpec(widget) == nil {
                widget.kind = .placeholder
                note(.warning, .notYetSupported, "the shape has no geometry that can be read", path)
            }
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
        var children = buildChildren(element.children, path: path, axis: axis)
        if name == "list" { children = children.map { listItem($0, element: element) } }
        widget.children = children
        if name == "card" || name == "listview" { return containerChrome(widget) }
        return widget
    }

    // MARK: Cards and list views

    /// ChatKit's container props drawn as widgets: `status` as a header above the container,
    /// `confirm` and `cancel` as a footer row of buttons, `collapsed` without its body, a list
    /// view's `limit` as the first items and a "Show more" line, and `flush` dividers.
    mutating func containerChrome(_ container: Widget) -> Widget {
        var body = container
        let path = container.path
        if container.name == "listview", let limit = container["limit"]?.number, limit >= 1, container.children.count > Int(limit) {
            let shown = Int(limit), hidden = container.children.count - shown
            body.children = Array(container.children.prefix(shown))
            body.children.append(Widget(kind: .text(.caption), name: "#show-more", attributes: ["color": .string("secondary"), "weight": .string("medium")],
                                        runs: [InlineRun("Show more (\(hidden))")], children: [], path: path + "/#show-more", parentAxis: .vertical))
            note(.info, .archivedControl, "the list shows \(shown) of \(container.children.count) items, as before \"Show more\" is pressed", path)
        }
        if container.name == "card" {
            if let padding = container.attributes["padding"]?.literal {
                let insets = BoxStyle.insets(padding)
                body.children = body.children.map { Self.flush($0, leading: insets.leading, trailing: insets.trailing) }
            } else {
                body.children = body.children.map { Self.flush($0, leading: 16, trailing: 16) }
            }
            var actions: [Widget] = []
            for (key, style) in [("cancel", "secondary"), ("confirm", "primary")] {
                guard let action = container[key], let label = action["label"]?.string ?? action.string else { continue }
                actions.append(Widget(kind: .button, name: "button", attributes: ["style": .string(style)], runs: InlineMarkdown.parse(label),
                                      children: [], path: path + "/#\(key)", parentAxis: .horizontal))
            }
            if !actions.isEmpty {
                note(.info, .archivedControl, "the card's confirm and cancel buttons are drawn in their saved state; actions never run", path)
                body.children.append(Widget(kind: .stack(.horizontal), name: "#card-actions", attributes: ["gap": .number(2), "justify": .string("end")],
                                            runs: [], children: actions, path: path + "/#actions", parentAxis: .vertical))
            }
            if container.isTrue("collapsed") {
                body.children = []
                note(.info, .archivedControl, "the card is collapsed: its body is not drawn", path)
            }
        }
        guard let status = container["status"], let text = status["text"]?.string ?? status.string else {
            return body
        }
        var header: [Widget] = []
        if let icon = status["icon"]?.string {
            header.append(Widget(kind: .icon, name: "icon", attributes: ["name": .string(icon), "size": .string("sm"), "color": .string("secondary")],
                                 runs: [], children: [], path: path + "/#status/icon", parentAxis: .horizontal))
        } else if status["favicon"]?.string != nil {
            header.append(Widget(kind: .image, name: "image", attributes: ["size": .number(16), "radius": .string(status["frame"]?.bool == true ? "sm" : "none")],
                                 runs: [], children: [], path: path + "/#status/favicon", parentAxis: .horizontal))
            note(.info, .imageNotLoaded, "the status favicon is never fetched; a frame stands in", path)
        }
        header.append(Widget(kind: .text(.text), name: "text", attributes: ["size": .string("sm"), "color": .string("secondary"), "weight": .string("medium")],
                             runs: InlineMarkdown.parse(text), children: [], path: path + "/#status/text", parentAxis: .horizontal))
        let row = Widget(kind: .stack(.horizontal), name: "#status", attributes: ["gap": .number(1.5)], runs: [], children: header,
                         path: path + "/#status", parentAxis: .vertical)
        if container.name == "card", container.isTrue("collapsed") {
            var collapsed = row
            collapsed.parentAxis = container.parentAxis
            return collapsed
        }
        body.parentAxis = .vertical
        var frameAttributes: [String: MarkupValue] = ["gap": .number(2)]
        for key in ["margin", "flex"] {
            if let v = container.attributes[key] { frameAttributes[key] = v; body.attributes[key] = nil }
        }
        return Widget(kind: .stack(.vertical), name: "#status-frame", attributes: frameAttributes, runs: [], children: [row, body],
                      path: path + "/#frame", parentAxis: container.parentAxis)
    }

    /// A `flush` divider reaches the card's edges through the card's padding.
    static func flush(_ w: Widget, leading: Double, trailing: Double) -> Widget {
        guard w.kind == .divider, w.isTrue("flush"), w.parentAxis == .vertical else { return w }
        var w = w
        w.attributes["margin"] = .expression("{ left: \"-\(leading)px\", right: \"-\(trailing)px\" }")
        return w
    }

    /// Widgets for child nodes: elements, and text as inline text widgets.
    mutating func buildChildren(_ nodes: [MarkupNode], path: String, axis: Widget.Axis) -> [Widget] {
        var counts: [String: Int] = [:]
        var children: [Widget] = []
        for child in nodes {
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
        return children
    }

    // MARK: Tables

    /// Rows directly under the table or inside `thead`, `tbody` and `tfoot`. A row is a horizontal
    /// stack named `table-row` whose children are its cells; anything else becomes a one-cell row.
    mutating func tableRows(_ nodes: [MarkupNode], path: String) -> [Widget] {
        var rows: [Widget] = []
        func collect(_ nodes: [MarkupNode], header: Bool, into rows: inout [Widget], builder: inout WidgetBuilder) {
            for node in nodes {
                guard case .element(let e) = node else {
                    if case .expression(let source) = node {
                        builder.note(.info, .expressionNotEvaluated, "{\(source.prefix(40))} is template code and is left out", path)
                    }
                    continue
                }
                switch e.canonicalName {
                case "thead": collect(e.children, header: true, into: &rows, builder: &builder)
                case "tbody", "tfoot": collect(e.children, header: false, into: &rows, builder: &builder)
                case "table-row", "tr":
                    let rowPath = "\(path)/table-row[\(rows.count)]"
                    var attributes: [String: MarkupValue] = [:]
                    for attribute in e.attributes { attributes[attribute.name] = attribute.value }
                    let isHeader = header || attributes["header"]?.isTrue == true
                    var cells: [Widget] = []
                    for child in e.children {
                        switch child {
                        case .element(let c):
                            var cell = builder.build(c, path: "\(rowPath)/table-cell[\(cells.count)]", parentAxis: .horizontal)
                            if isHeader || c.canonicalName == "th" { cell = Self.header(cell) }
                            cells.append(cell)
                        case .text(let raw):
                            let text = Self.clean(MarkupEntities.decode(raw))
                            guard !text.isEmpty else { continue }
                            var cell = Widget(kind: .text(.text), name: "#text", attributes: [:], runs: InlineMarkdown.parse(text), children: [],
                                              path: "\(rowPath)/table-cell[\(cells.count)]", parentAxis: .horizontal)
                            if isHeader { cell = Self.header(cell) }
                            cells.append(cell)
                        case .expression(let source):
                            builder.note(.info, .expressionNotEvaluated, "{\(source.prefix(40))} is template code and is left out", rowPath)
                        }
                    }
                    attributes["header"] = .bool(isHeader)
                    rows.append(Widget(kind: .stack(.horizontal), name: "table-row", attributes: attributes, runs: [], children: cells,
                                       path: rowPath, parentAxis: .vertical))
                default:
                    let rowPath = "\(path)/table-row[\(rows.count)]"
                    let cell = builder.build(e, path: "\(rowPath)/table-cell[0]", parentAxis: .horizontal)
                    rows.append(Widget(kind: .stack(.horizontal), name: "table-row", attributes: ["header": .bool(header)], runs: [],
                                       children: [header ? Self.header(cell) : cell], path: rowPath, parentAxis: .vertical))
                }
            }
        }
        collect(nodes, header: false, into: &rows, builder: &self)
        return rows
    }

    /// Header cells: text is semibold and secondary unless the markup says otherwise.
    static func header(_ w: Widget) -> Widget {
        var w = w
        if case .text = w.kind {
            if w.attributes["weight"] == nil { w.attributes["weight"] = .string("semibold") }
            if w.attributes["color"] == nil { w.attributes["color"] = .string("secondary") }
        }
        w.children = w.children.map(header)
        return w
    }

    // MARK: Radio groups

    /// Options from `options` (ChatKit) or `<radio>` children (exports), each a row of its circle and label.
    mutating func radioGroup(_ element: MarkupElement, widget: Widget, path: String) -> Widget {
        var group = widget
        note(.info, .archivedControl, "<\(element.name)> is drawn in its saved state", path)
        let selected = widget.string("defaultValue") ?? widget.string("value")
        let options = widget["options"]?.array
        let horizontal = options != nil && widget.string("direction") == "row"
        group.kind = .stack(horizontal ? .horizontal : .vertical)
        if group.attributes["gap"] == nil { group.attributes["gap"] = .number(horizontal ? 4 : 2) }
        if horizontal, group.attributes["wrap"] == nil { group.attributes["wrap"] = .string("wrap") }
        var items: [(label: [Widget], isOn: Bool, path: String)] = []
        func text(_ text: String, _ itemPath: String) -> Widget {
            Widget(kind: .text(.text), name: "#text", attributes: [:], runs: InlineMarkdown.parse(text), children: [],
                   path: itemPath + "/#text[0]", parentAxis: .horizontal)
        }
        if let options {
            for (index, option) in options.enumerated() {
                let itemPath = "\(path)/radio[\(index)]"
                let value = option["value"]?.string
                var label = text(option["label"]?.string ?? value ?? "", itemPath)
                if option["disabled"]?.bool == true || widget.isTrue("disabled") { label.attributes["color"] = .string("tertiary") }
                items.append(([label], value != nil && value == selected, itemPath))
            }
        } else {
            var index = 0
            for child in element.children {
                guard case .element(let e) = child else { continue }
                let itemPath = "\(path)/radio[\(index)]"
                index += 1
                if e.canonicalName == "radio" {
                    var content = buildChildren(e.children, path: itemPath, axis: .horizontal)
                    if content.isEmpty, let label = e["label"]?.string { content = [text(label, itemPath)] }
                    let value = e["value"]?.string
                    let isOn = selected.map { value == $0 } ?? (e["checked"]?.isTrue == true || e["defaultChecked"]?.isTrue == true)
                    items.append((content, isOn, itemPath))
                } else {
                    items.append(([build(e, path: itemPath + "/" + e.canonicalName + "[0]", parentAxis: .horizontal)], false, itemPath))
                }
            }
        }
        group.children = items.map { item in
            let dot = Widget(kind: .radio(selected: item.isOn), name: "#radio", attributes: [:], runs: [], children: [],
                             path: item.path + "/#radio", parentAxis: .horizontal)
            var label = item.label
            for i in label.indices { label[i].parentAxis = .horizontal }
            let content: [Widget] = label.count == 1 ? label
                : [Widget(kind: .stack(.horizontal), name: "#radio-label", attributes: ["gap": .number(1)], runs: [], children: label,
                          path: item.path + "/#label", parentAxis: .horizontal)]
            return Widget(kind: .stack(.horizontal), name: "#radio-item", attributes: ["gap": .number(2)], runs: [],
                          children: [dot] + content, path: item.path, parentAxis: horizontal ? .horizontal : .vertical)
        }
        return group
    }

    /// A list item drawn as a row of its marker and its content.
    func listItem(_ item: Widget, element: MarkupElement) -> Widget {
        var marker = Widget(kind: .text(.text), name: "#marker", attributes: [:], runs: [InlineRun("\u{2022}")], children: [],
                            path: item.path + "/#marker", parentAxis: .horizontal)
        if case .markup(let nodes)? = element["marker"], let first = nodes.first?.element {
            var builder = WidgetBuilder(assets: assets)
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
