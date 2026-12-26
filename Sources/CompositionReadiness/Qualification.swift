// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import CompositionTemplates
import DiagramKit
import Foundation

/// Evidence that the 87 originals of the R0 catalogue are drawn with everything they say.
///
/// The inventory tells what the engine reports about its drawings. This looks at the drawings
/// themselves: every authored text and number must be in the scene, every picture must be painted, and
/// nothing may be cut, overlap or have too little contrast. The digests make two platforms comparable:
/// a test on each draws the originals again and compares the bytes.
public struct Qualification: Sendable {
    /// One original in one appearance.
    public struct Drawing: Sendable {
        public let appearance: Appearance
        /// SHA-256 of the SVG document.
        public let digest: String
        public let size: Size
        /// The number of authored texts and values in the request, each found in the drawing.
        public let authored: Int
        /// Authored texts and values that are not in the drawing.
        public let absent: [String]
        /// The local assets painted, once for each place, in drawing order.
        public let pictures: [String]
        public let findings: [SceneAudit.Finding]
        public let diagnostics: [Diagnostic]
        public let lowestTextContrast: Double
        /// Whether it is complete, readable and without anything reported except intended states.
        public var passes: Bool {
            absent.isEmpty && findings.isEmpty && diagnostics.allSatisfy { $0.code == .archivedControl }
        }
    }
    public struct Entry: Sendable {
        public let id: String
        /// SHA-256 of the request, so that no other request can stand in for the original.
        public let request: String
        public let drawings: [Drawing]
    }

    public let engineVersion: String
    public let entries: [Entry]

    /// Draws every original of `inventory` with `assets`, in light and dark, in the themes of `options`.
    public init(_ inventory: SpecimenInventory, assets: LocalAssets, options: CompositionDiagramOptions = CompositionDiagramOptions()) throws {
        var options = options
        options.assets = assets
        engineVersion = options.engineVersion
        entries = try inventory.entries.map { entry in
            let data = try CompositionJSON.encode(entry.request.wireValue)
            return Entry(id: entry.id, request: Self.digest(data), drawings: try Appearance.allCases.map {
                try Self.draw(data, entry.request, $0, options)
            })
        }
    }

    static func digest(_ data: Data) -> String { LocalAssets.digest(data) }

    static func draw(_ data: Data, _ request: CompositionRequest, _ appearance: Appearance, _ options: CompositionDiagramOptions) throws -> Drawing {
        let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: String(decoding: data, as: UTF8.self),
                                                                              appearance: appearance == .dark ? .dark : .light), options: options)
        let audit = SceneAudit(drawing.scene, page: options.theme(for: appearance == .dark ? .dark : .light).surface)
        let authored = Self.authored(in: request.wireValue)
        let drawn = Self.plain((audit.texts.map(\.text) + Self.labels(drawing.scene.items)).joined(separator: " "))
        return Drawing(appearance: appearance, digest: digest(Data(drawing.svg.utf8)), size: drawing.scene.size, authored: authored.count,
                       absent: authored.filter { spellings in !spellings.contains { drawn.contains(Self.plain($0)) } }.map { $0[0] } + Self.missingSeries(request.wireValue, drawing.scene.items),
                       pictures: Self.pictures(drawing.widget), findings: audit.findings, diagnostics: drawing.diagnostics, lowestTextContrast: audit.lowestTextContrast)
    }

    /// Text without the line breaks, hyphens and spaces that layout decides about.
    static func plain(_ text: String) -> String { String(text.filter { !$0.isWhitespace && $0 != "\u{00AD}" }) }

    static func labels(_ items: [SceneItem]) -> [String] {
        items.flatMap { item -> [String] in
            switch item {
            case .labeled(let children, let label): [label] + labels(children)
            case .group(let children, _, _): labels(children)
            case .path, .shaded, .filled, .text, .image, .drawing: []
            }
        }
    }

    static func pictures(_ widget: Widget) -> [String] {
        let own = widget.kind == .image ? (widget.string("src")?.split(separator: ":", maxSplits: 1).last).map { [String($0)] } ?? [] : []
        return own + widget.children.flatMap(pictures)
    }

    /// Properties whose text is a name for the program: it decides about form, not about words.
    static let names: Set<String> = ["key", "id", "kind", "assetID", "profile", "panelProfile", "status", "state", "meaning", "direction", "currency", "op",
                                     "orientation", "role", "align", "fit", "parameters", "styleRef"]
    /// Numbers that are drawn as text, by property. Coordinates are geometry.
    static let values: Set<String> = ["value", "left", "right", "before", "after"]

    /// The texts and numbers a reader must find, each with its possible spellings. `request` is a whole
    /// request or a nested one; what its own parameters switch off, such as `showDetail`, is left out.
    static func authored(in request: JSONValue) -> [[String]] {
        let parameters = request["parameters"]?.object ?? [:]
        let hidden = Set(parameters.filter { $0.key.hasPrefix("show") && $0.value.bool == false }.map { String($0.key.dropFirst(4)).lowercased() })
        let text = NumberText(locale: parameters["locale"]?.string ?? "en-US")

        func collect(_ value: JSONValue, _ key: String) -> [[String]] {
            if let object = value.object {
                if object["profile"] != nil, object["input"] != nil { return authored(in: value) }
                return object.sorted { $0.key < $1.key }.flatMap { collect($0.value, $0.key) }
            }
            // The points of a series are a line; see `missingSeries`.
            guard !names.contains(key), key != "observations", !hidden.contains(key), !hidden.contains("group\(key)s") else { return [] }
            if let array = value.array { return array.flatMap { collect($0, key) } }
            if let string = value.string { return string.isEmpty ? [] : [[string]] }
            if let number = value.number?.doubleValue, values.contains(key) {
                return [["\(number)"] + [.integer, .decimal, .percent, .currency, .compact, .scientific].map { text.format(number, $0, currency: "EUR") }]
            }
            return []
        }
        return collect(request["input"] ?? .null, "")
    }

    /// Series of observations for which no line with that many points is drawn.
    static func missingSeries(_ request: JSONValue, _ items: [SceneItem]) -> [String] {
        func series(_ value: JSONValue) -> [Int] {
            if let object = value.object { return object.sorted { $0.key < $1.key }.flatMap { $0.key == "observations" ? [$0.value.array?.count ?? 0] : series($0.value) } }
            return value.array?.flatMap(series) ?? []
        }
        func lines(_ items: [SceneItem]) -> [Int] {
            items.flatMap { item -> [Int] in
                switch item {
                case .path(let path, nil, .some): path.commands.contains(.close) ? [] : [path.commands.count]
                case .labeled(let children, _), .group(let children, _, _): lines(children)
                case .path, .shaded, .filled, .text, .image, .drawing: []
                }
            }
        }
        var drawn = lines(items).sorted(by: >), missing: [String] = []
        for count in series(request).sorted(by: >) {
            if let longest = drawn.first, longest >= count { drawn.removeFirst() } else { missing.append("a series of \(count) points") }
        }
        return missing
    }

    /// The report as JSON, without the diagnostics' wording.
    public func json() throws -> Data {
        func number(_ n: Int) -> JSONValue { .number(JSONNumber(n)) }
        func hundredths(_ n: Double) -> JSONValue { .string("\(Int((n * 100).rounded(.down)) / 100).\(String(100 + Int((n * 100).rounded(.down)) % 100).dropFirst())") }
        return try PrettyJSON.data(.object([
            "schemaVersion": number(1), "engineVersion": .string(engineVersion),
            "summary": .object(["originals": number(entries.count), "distinctRequests": number(Set(entries.map(\.request)).count),
                                "drawings": number(entries.reduce(0) { $0 + $1.drawings.count }), "passing": number(entries.reduce(0) { $0 + $1.drawings.filter(\.passes).count }),
                                "authored": number(entries.reduce(0) { $0 + ($1.drawings.first?.authored ?? 0) }), "pictures": number(entries.reduce(0) { $0 + ($1.drawings.first?.pictures.count ?? 0) })]),
            "originals": .array(entries.map { e in
                .object(["id": .string(e.id), "request": .string(e.request), "drawings": .array(e.drawings.map { d in
                    .object(["appearance": .string(d.appearance.rawValue), "svg": .string(d.digest), "authored": number(d.authored), "absent": .array(d.absent.map(JSONValue.string)),
                             "pictures": .array(d.pictures.map(JSONValue.string)), "findings": .array(d.findings.map { .string($0.description) }),
                             "lowestTextContrast": hundredths(d.lowestTextContrast), "passes": .bool(d.passes)])
                })])
            }),
        ]))
    }
}
