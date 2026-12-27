// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionMarkup
import Foundation

/// The 29 R0 profiles as templates: each lowers an admitted request to a widget tree in ChatKit's
/// spelling, which the widget engine then lays out like any other markup.
///
/// Templates only arrange what the request states. They compute nothing the profile does not
/// name (a delta, a difference, a fraction, a summary count), never infer a scale across panels,
/// and name assets by ID. An asset without artwork stays a placeholder frame, since images are
/// never fetched.
public struct ProfileTemplates: Sendable {
    /// The registry whose schema defaults fill omitted parameters.
    public let registry: ProfileRegistry

    /// How far a card goes beyond the plain arrangement.
    public enum Finish: String, Sendable, CaseIterable {
        /// Number and unit in one line and one size.
        case plain
        /// Numbers as large as their card allows with a quiet unit, soft areas without borders around the parts of a
        /// composite, hairlines between rows, sparklines without a grid, and pictures in their own proportions. The default.
        case refined
    }
    /// The look of the profiles made by this registry.
    public var finish: Finish

    /// Templates over `registry`.
    public init(registry: ProfileRegistry, finish: Finish = .refined) { (self.registry, self.finish) = (registry, finish) }

    /// Templates over the bundled R0 registry.
    public static func bundled(finish: Finish = .refined) throws -> Self { Self(registry: try ProfileRegistry.bundled(), finish: finish) }

    /// A lowered request: the widget tree and what the template could not show as asked.
    public struct Result: Sendable {
        /// The widget tree, ready for CompositionLayout's `CompositionRenderer`.
        public let element: MarkupElement
        /// The tree written as widget markup.
        public let markup: String
        /// The frame's width in points (pixels count as points).
        public let width: Double
        /// Sentences about what could not be shown as asked.
        public let notes: [String]
        /// The kind of each note, in the same order.
        public let limitations: [Limitation]
        /// The height that the drawing must not exceed, in points; nil where it follows from the content.
        /// An ``ArgumentGraphic`` has the height of its frame, an ``OutlineGraphic`` one that is never reached.
        public var maximumHeight: Double? = nil
        /// The code of the error if neither this nor an alternative has room.
        package var fitCode = "argument.fit"
        /// Whether the drawing becomes wider than ``width`` where its content has no room, as a table does. Its element is
        /// the same at every width.
        package var widens = false
        /// What to draw where this has no room, in the order of preference: smaller text, the author's short
        /// wording, and rows in place of the arrangement. Templates cannot measure text, so whoever lays out the
        /// element takes the first that fits. `CompositionRenderer.layout(_:)` of CompositionDiagrams does.
        public internal(set) var alternatives: [Result] = []
    }

    /// Something a template could not show as the request asks.
    public enum Limitation: String, Sendable, CaseIterable {
        /// An asset is drawn as a placeholder frame.
        case assetPlaceholder
        /// Slots nest deeper than the template draws; the rest is left out.
        case nestingLimit
        /// An ``ArgumentGraphic`` shows the author's short wording.
        case shortWording
        /// An ``ArgumentGraphic`` or an ``OutlineGraphic`` shows another arrangement than the preferred one.
        case otherArrangement
    }

    /// Lowers a whole request, with its frame and style, to one widget tree.
    public func lower(_ request: CompositionRequest) throws -> Result {
        try lower(request, artwork: AssetBindings())
    }

    /// Lowers a request when the renderer has artwork for the assets in `artwork`; any other asset
    /// is a placeholder frame and noted as ``Limitation/assetPlaceholder``.
    public func lower(_ request: CompositionRequest, artwork: AssetBindings) throws -> Result {
        let padding = request.frame.padding?.doubleValue ?? 0
        var context = Context(templates: self, frame: request.frame, artwork: artwork, room: (request.frame.width.doubleValue ?? 480) - 2 * padding,
                              onFill: request.instance.style?.variant?.rawValue == "filled")
        let body = try context.instance(request.instance, nested: false)
        var attributes: [String: Attr] = ["padding": .points(padding), "gap": .points(12)]
        switch request.instance.style?.variant?.rawValue {
        case "outlined"?:
            attributes["border"] = .literal(.object([("size", .number(1)), ("color", .string("default"))]))
            attributes["radius"] = "xl"
            attributes["background"] = "surface"
        case "filled"?:
            attributes["background"] = "surface-secondary"
            attributes["radius"] = "xl"
        default:
            attributes["background"] = "surface"
        }
        let root = Node("Box", attributes, [body])
        return Result(element: root.element, markup: root.markup, width: request.frame.width.doubleValue ?? 480, notes: context.notes.map(\.text), limitations: context.notes.map(\.kind))
    }

    /// Decodes request JSON with the strict codec of `CompositionCore` and lowers it. A document with a
    /// `table` in place of a `profile` is a ``DataTable``, one with a `kanban` is a ``KanbanBoard``,
    /// one with a `gantt` a ``GanttChart``, one with a `journey` a ``UserJourney``, one with an `argument`
    /// an ``ArgumentGraphic``, one with an `outline` an ``OutlineGraphic`` and one with a `figure` a ``MessageFigure``.
    public func lower(json data: Data, bindings: AssetBindings) throws -> Result {
        try lower(json: data, bindings: bindings, artwork: AssetBindings())
    }

    /// Decodes request JSON and lowers it with artwork for the assets in `artwork`.
    public func lower(json data: Data, bindings: AssetBindings, artwork: AssetBindings) throws -> Result {
        let document = try CompositionJSON.decode(data)
        if let (table, frame) = try Self.block("table", of: document) { return lower(try DataTable(wire: table), frame: frame) }
        if let (board, frame) = try Self.block("kanban", of: document) { return lower(try KanbanBoard(wire: board), frame: frame) }
        if let (chart, frame) = try Self.block("gantt", of: document) { return lower(try GanttChart(wire: chart), frame: frame) }
        if let (journey, frame) = try Self.block("journey", of: document) { return lower(try UserJourney(wire: journey), frame: frame) }
        if let (argument, frame) = try Self.block("argument", of: document) { return lower(try ArgumentGraphic(wire: argument), frame: frame) }
        if let (outline, frame) = try Self.block("outline", of: document) { return lower(try OutlineGraphic(wire: outline), frame: frame, artwork: artwork) }
        if let (figure, frame) = try Self.block("figure", of: document) { return lower(try MessageFigure(wire: figure), frame: frame, artwork: artwork) }
        let validated = try CompositionCodec(registry: registry, bindings: bindings).decode(data)
        return try lower(validated.request, artwork: artwork)
    }
}

/// State while lowering one request: effective parameters come from the registry's defaults.
struct Context {
    let templates: ProfileTemplates
    let frame: CompositionFrame
    var artwork: AssetBindings
    /// The width that the part being lowered has, in points. Only the refined finish keeps it up to date.
    var room: Double
    /// Whether the card itself is filled, so that parts on it are lighter than the card.
    var onFill = false
    var notes: [(kind: ProfileTemplates.Limitation, text: String)] = []
    var depth = 0

    mutating func note(_ kind: ProfileTemplates.Limitation, _ text: String) {
        if !notes.contains(where: { $0.text == text }) { notes.append((kind, text)) }
    }

    mutating func instance(_ instance: CompositionInstance, nested: Bool) throws -> Node {
        guard depth < 8 else { note(.nestingLimit, "slots nest deeper than 8 levels; the rest is left out"); return Node("Caption", ["value": "\u{2026}"]) }
        depth += 1
        defer { depth -= 1 }
        let parameters = try templates.registry.effectiveParameters(CompositionRequest(instance: instance, frame: frame))
        let input = instance.declaration.inputWire
        let refined = templates.finish == .refined, framed = nested && instance.profile.isComponent
        let outer = room
        if refined, framed { room -= 2 * Self.panelPadding }
        defer { room = outer }
        let node = try refined ? refinedLower(instance.profile, input, parameters) ?? lower(instance.profile, input, parameters) : lower(instance.profile, input, parameters)
        return framed ? refined ? softPanel(node) : panel(node) : node
    }

    mutating func instance(wire: JSONValue) throws -> Node {
        try instance(CompositionInstance(wire: wire), nested: true)
    }

    // MARK: Building blocks

    func panel(_ content: Node) -> Node {
        Node("Box", ["padding": 3, "radius": "lg", "border": .literal(.object([("size", .number(1)), ("color", .string("subtle"))])),
                     "background": "surface"], [content])
    }

    func numbers(_ p: JSONValue) -> NumberText { NumberText(locale: p.string("locale")) }

    func format(_ p: JSONValue, default fallback: NumberText.Format = .decimal) -> NumberText.Format {
        p.string("numberFormat").flatMap(NumberText.Format.init(rawValue:)) ?? fallback
    }

    func scalarText(_ s: JSONValue, _ p: JSONValue, format: NumberText.Format? = nil) -> String {
        numbers(p).format(s.double("value") ?? 0, format ?? self.format(p), unit: s.string("unit"), currency: s.string("currency"))
    }

    func align(_ p: JSONValue, _ key: String = "alignment") -> Attr {
        switch p.string(key) {
        case "center"?: "center"
        case "trailing"?: "end"
        default: "start"
        }
    }

    func caption(_ text: String, _ extra: [String: Attr] = [:]) -> Node { Node("Caption", ["value": .text(text)].merging(extra) { $1 }) }
    func text(_ text: String, _ extra: [String: Attr] = [:]) -> Node { Node("Text", ["value": .text(text)].merging(extra) { $1 }) }
    func title(_ text: String, size: String = "sm") -> Node { Node("Title", ["value": .text(text), "size": .text(size)]) }
    func col(_ children: [Node], gap: Double = 2, _ extra: [String: Attr] = [:]) -> Node { Node("Col", ["gap": .number(gap)].merging(extra) { $1 }, children) }
    func row(_ children: [Node], gap: Double = 2, _ extra: [String: Attr] = [:]) -> Node { Node("Row", ["gap": .number(gap)].merging(extra) { $1 }, children) }

    func grid(_ children: [Node], columns: Int, gap: Double) -> Node {
        Node("Grid", ["columns": .number(Double(max(1, min(12, columns)))), "gap": .points(gap)], children)
    }

    /// An asset with its alternative text: whole inside its frame unless `fit` is `cover`.
    mutating func asset(_ a: JSONValue, height: Double = 120, width: Attr = "100%", fit: String = "contain") -> Node {
        let id = a.string("assetID") ?? "", kind = a.string("kind") ?? ""
        var attributes: [String: Attr] = ["src": .text("asset:" + id), "kind": .text(kind), "alt": .text(a.string("alt") ?? ""),
                                          "width": width, "height": .number(height)]
        if artwork.kind(for: id)?.rawValue != kind {
            note(.assetPlaceholder, "assets without artwork are drawn as placeholder frames; images are never fetched")
            attributes["radius"] = "md"
        } else if fit == "cover" {
            attributes["fit"] = "cover"
        }
        return col([Node("Image", attributes)], gap: 1)
    }

    mutating func slot(_ slot: JSONValue) throws -> Node {
        let content = slot["content"]
        switch content?.string("kind") {
        case "component"?: return try instance(wire: content?["request"] ?? .null)
        default: return templates.finish == .refined ? pictureInPanel(content?["asset"] ?? .null) : asset(content?["asset"] ?? .null)
        }
    }

    func fieldValue(_ f: JSONValue, _ p: JSONValue) -> String {
        let null = p.string("nullLabel") ?? "\u{2014}"
        let unit = p.bool("showUnits") == false ? nil : f.string("unit")
        switch f["value"] {
        case .string(let s)?: return unit.map { s + "\u{00A0}" + $0 } ?? s
        case .number(let n)?: return numbers(p).format(n.doubleValue ?? 0, .decimal, unit: unit)
        case .bool(let b)?: return b ? "Yes" : "No"
        default: return null
        }
    }

    func fieldRows(_ fields: [JSONValue], _ p: JSONValue) -> [Node] {
        fields.map { f in
            let label = f.string("label") ?? ""
            let value = fieldValue(f, p)
            let missing = f["value"] == nil || f["value"] == .null
            let valueNode = text(value, ["size": "sm", "color": missing ? "tertiary" : "prose"])
            if p.string("labelPosition") == "above" {
                return col([caption(label), valueNode], gap: 0.5)
            }
            return row([text(label, ["size": "sm", "color": "secondary"]), Node("Spacer"), valueNode], gap: 3, ["align": "baseline"])
        }
    }

    func statusColor(_ status: String?) -> Attr {
        switch status {
        case "success"?: "success"
        case "warning"?: "warning"
        case "error"?: "danger"
        case "info"?: "info"
        case "pending"?: "discovery"
        default: "secondary"
        }
    }

    /// A horizontal or vertical track of segments in proportion to their lengths.
    func track(_ segments: [(length: Double, color: Attr?)], vertical: Bool, thickness: Double = 8, length: Double = 140) -> Node {
        let parts = segments.map { s -> Node in
            var a: [String: Attr] = ["flex": .number(max(0, s.length))]
            if let color = s.color { a["background"] = color }
            if vertical { a["width"] = .points(thickness) } else { a["height"] = .points(thickness) }
            if s.length <= 0, s.color != nil {
                a[vertical ? "minHeight" : "minWidth"] = .points(2)
                a["flex"] = 0
            }
            return Node("Box", a)
        }
        var a: [String: Attr] = ["gap": 0, "radius": "full", "background": "surface-tertiary"]
        if vertical { a["height"] = .points(length); a["width"] = .points(thickness) } else { a["height"] = .points(thickness) }
        return Node(vertical ? "Col" : "Row", a, vertical ? segments.indices.reversed().map { parts[$0] } : parts)
    }
}

extension ProfileID {
    var isComponent: Bool {
        switch self {
        case .scalarCard, .deltaCard, .progressCard, .rangeCard, .trendCard, .comparisonCard, .keyValueCard, .factSheet,
             .statusCard, .checklistCard, .quotationCard, .definitionCard, .calloutCard, .figureCard: true
        default: false
        }
    }
}

/// The specimen catalogue (`Examples/Catalog/R0/specimens.json`): its asset bindings and requests.
public struct SpecimenCatalog: Sendable {
    /// One specimen: its ID, tier and admitted request.
    public struct Specimen: Sendable {
        /// The specimen ID, such as `composition.scalar-card.simple`.
        public let id: String
        /// `simple`, `advanced` or `showcase`.
        public let tier: String
        /// The admitted request.
        public let request: CompositionRequest
    }

    /// The catalogue's asset bindings.
    public let bindings: AssetBindings
    /// The specimens, in catalogue order.
    public let specimens: [Specimen]

    /// Reads the catalogue and admits every request with the strict codec.
    public init(json data: Data, registry: ProfileRegistry) throws {
        let root = try CompositionJSON.decode(data)
        bindings = try AssetBindings((root["assetBindings"]?.array ?? []).map { b in
            guard let id = b["assetID"]?.string, let kind = b["kind"]?.string.flatMap(AssetKind.init(rawValue:)) else {
                throw CompositionError(.registry, "catalogueAsset")
            }
            return AssetBinding(id: id, kind: kind)
        })
        let codec = CompositionCodec(registry: registry, bindings: bindings)
        specimens = try (root["specimens"]?.array ?? []).map { s in
            guard let id = s["id"]?.string, let request = s["request"] else { throw CompositionError(.registry, "catalogueSpecimen") }
            let validated = try codec.decode(CompositionJSON.encode(request))
            return Specimen(id: id, tier: s["tier"]?.string ?? "", request: validated.request)
        }
    }
}

extension AssetBindings {
    /// Bindings for every asset a request names, taking each at its stated kind. For drawing a
    /// request on its own, where no resolver supplies the assets. Only the positions where the
    /// contract declares an asset count (`CompositionInstance.assetReferences`).
    public init(declaredIn value: JSONValue) throws {
        var found: [String: AssetKind] = [:]
        let instance = value.object.flatMap { try? CompositionInstance(wire: .object($0.filter { !["schemaVersion", "frame"].contains($0.key) })) }
        for reference in instance?.assetReferences ?? [] where found[reference.assetID] == nil {
            found[reference.assetID] = AssetKind(rawValue: reference.kind.rawValue)
        }
        try self.init(found.keys.sorted().map { AssetBinding(id: $0, kind: found[$0]!) })
    }
}
