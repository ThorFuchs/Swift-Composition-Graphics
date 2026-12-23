// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// Converts a static SVG of shapes into a scene. The subset is closed: an element, attribute or value
/// outside it fails, so a conversion never leaves out part of a picture without saying so.
enum StaticSVG {
    typealias Failure = LocalAssets.Failure

    /// Fill and stroke as they are inherited.
    struct Paint {
        var fill: RGBA? = .black
        var stroke: RGBA?
        var width = 1.0, fillOpacity = 1.0, strokeOpacity = 1.0
        var cap = Stroke.Cap.butt, roundJoin = false, dash: [Double] = []
    }

    struct Matrix {
        var a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0
        func then(_ m: Matrix) -> Matrix {
            Matrix(a: a * m.a + c * m.b, b: b * m.a + d * m.b, c: a * m.c + c * m.d, d: b * m.c + d * m.d, e: a * m.e + c * m.f + e, f: b * m.e + d * m.f + f)
        }
        func callAsFunction(_ p: Point) -> Point { Point(x: a * p.x + c * p.y + e, y: b * p.x + d * p.y + f) }
        /// The scale when the matrix keeps shapes similar, else nil.
        var uniformScale: Double? {
            let x = (a * a + b * b).squareRoot(), y = (c * c + d * d).squareRoot()
            return abs(x - y) <= 1e-6 * max(x, y) && abs(a * c + b * d) <= 1e-6 * x * y ? x : nil
        }
    }

    static func scene(_ source: String, maximumItems: Int) throws(Failure) -> Scene {
        let root: MarkupElement
        do { root = try MarkupParser.parse(try body(source)) } catch let error as Failure { throw error } catch { throw .corrupt("the SVG cannot be read: \(error)") }
        guard root.name == "svg" else { throw .unsupported("the root element \(root.name)") }
        var converter = Converter(maximumItems: maximumItems)
        let attributes = try converter.attributes(root, allowed: ["width", "height", "viewBox", "version", "preserveAspectRatio"])
        let width = try converter.length(attributes, "width"), height = try converter.length(attributes, "height")
        var box: [Double]
        if let text = attributes["viewBox"] {
            guard let numbers = PathData.numbers(text), numbers.count == 4 else { throw .corrupt("viewBox does not hold four numbers") }
            box = numbers
        } else {
            guard let width, let height else { throw .corrupt("the SVG has neither a viewBox nor a width and height") }
            box = [0, 0, width, height]
        }
        guard box[2] > 0, box[3] > 0 else { throw .corrupt("the SVG has no size") }
        let items = try converter.children(root, Paint(), Matrix(e: -box[0], f: -box[1]), depth: 0, attributes)
        return Scene(size: Size(width: box[2], height: box[3]), items: items)
    }

    /// The source without its XML declaration and comments. A document type could define entities, so it fails.
    static func body(_ source: String) throws(Failure) -> String {
        var rest = source[...], out = ""
        if rest.hasPrefix("\u{FEFF}") { rest = rest.dropFirst() }
        rest = rest.drop { $0.isWhitespace }
        if rest.hasPrefix("<?xml") {
            guard let end = rest.range(of: "?>") else { throw .corrupt("the XML declaration has no end") }
            rest = rest[end.upperBound...]
        }
        while let start = rest.range(of: "<!") {
            guard rest[start.lowerBound...].hasPrefix("<!--") else { throw .unsupported("a document type or CDATA section") }
            out += rest[..<start.lowerBound]
            guard let end = rest[start.upperBound...].range(of: "-->") else { throw .corrupt("a comment has no end") }
            rest = rest[end.upperBound...]
        }
        guard !rest.contains("<?") else { throw .unsupported("a processing instruction") }
        return out + rest
    }

    struct Converter {
        let maximumItems: Int
        var count = 0

        static let paints: Set<String> = ["fill", "fill-opacity", "fill-rule", "stroke", "stroke-width", "stroke-opacity", "stroke-linecap", "stroke-linejoin",
                                          "stroke-dasharray", "opacity"]
        static let shapes: [String: Set<String>] = [
            "rect": ["x", "y", "width", "height", "rx", "ry"], "circle": ["cx", "cy", "r"], "ellipse": ["cx", "cy", "rx", "ry"],
            "line": ["x1", "y1", "x2", "y2"], "polyline": ["points"], "polygon": ["points"], "path": ["d"], "g": [],
        ]

        func attributes(_ element: MarkupElement, allowed: Set<String>) throws(Failure) -> [String: String] {
            var out: [String: String] = [:]
            for attribute in element.attributes {
                let name = attribute.name
                guard let value = attribute.value.string else { throw .corrupt("the attribute \(name) has no plain value") }
                if name == "href" || name.hasSuffix(":href") || name == "src" || value.lowercased().contains("url(") { throw .externalReference("\(name) on \(element.name)") }
                // Names and descriptions draw nothing.
                if name == "id" || name == "role" || name == "xmlns" || name.hasPrefix("xmlns:") || name.hasPrefix("aria-") || name.hasPrefix("data-") { continue }
                guard allowed.contains(name) || Self.paints.contains(name) || (name == "transform" && element.name != "svg") else {
                    throw .unsupported("the attribute \(name) on \(element.name)")
                }
                out[name] = value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return out
        }

        func length(_ a: [String: String], _ key: String) throws(Failure) -> Double? {
            guard let text = a[key] else { return nil }
            guard let numbers = PathData.numbers(text.hasSuffix("px") ? String(text.dropLast(2)) : text), numbers.count == 1 else { throw .unsupported("\(key)=\"\(text)\"") }
            return numbers[0]
        }

        func color(_ text: String) throws(Failure) -> RGBA? {
            let names: [String: UInt32] = ["black": 0, "white": 0xFFFFFF, "silver": 0xC0C0C0, "gray": 0x808080, "red": 0xFF0000, "maroon": 0x800000, "yellow": 0xFFFF00,
                                           "olive": 0x808000, "lime": 0x00FF00, "green": 0x008000, "aqua": 0x00FFFF, "teal": 0x008080, "blue": 0x0000FF, "navy": 0x000080,
                                           "fuchsia": 0xFF00FF, "purple": 0x800080]
            if text == "none" { return nil }
            if let named = names[text.lowercased()] { return RGBA(named) }
            guard let color = RGBA.css(text) else { throw .unsupported("the color \(text)") }
            return color
        }

        func opacity(_ a: [String: String], _ key: String) throws(Failure) -> Double? { try length(a, key).map { min(1, max(0, $0)) } }

        func paint(_ a: [String: String], _ inherited: Paint) throws(Failure) -> Paint {
            var p = inherited
            if let v = a["fill"] { p.fill = try color(v) }
            if let v = a["stroke"] { p.stroke = try color(v) }
            if let v = try length(a, "stroke-width") { p.width = max(0, v) }
            if let v = try opacity(a, "fill-opacity") { p.fillOpacity = v }
            if let v = try opacity(a, "stroke-opacity") { p.strokeOpacity = v }
            if let v = a["stroke-linecap"] {
                guard let cap = Stroke.Cap(rawValue: v) else { throw .unsupported("stroke-linecap=\"\(v)\"") }
                p.cap = cap
            }
            if let v = a["stroke-linejoin"] {
                guard v == "miter" || v == "round" else { throw .unsupported("stroke-linejoin=\"\(v)\"") }
                p.roundJoin = v == "round"
            }
            if let v = a["stroke-dasharray"] {
                if v == "none" { p.dash = [] } else {
                    guard let dash = PathData.numbers(v, maximum: 32), !dash.isEmpty, dash.allSatisfy({ $0 >= 0 }), dash.contains(where: { $0 > 0 }) else { throw .unsupported("stroke-dasharray=\"\(v)\"") }
                    p.dash = dash.count % 2 == 0 ? dash : dash + dash
                }
            }
            if let v = a["fill-rule"], v != "nonzero" { throw .unsupported("fill-rule=\"\(v)\"") }
            return p
        }

        func matrix(_ text: String) throws(Failure) -> Matrix {
            var out = Matrix(), rest = text[...]
            let failure = Failure.unsupported("transform=\"\(text)\"")
            while true {
                rest = rest.drop { $0.isWhitespace || $0 == "," }
                if rest.isEmpty { return out }
                guard let open = rest.firstIndex(of: "("), let close = rest.firstIndex(of: ")"), open < close,
                      let n = PathData.numbers(String(rest[rest.index(after: open)..<close])) else { throw failure }
                let next: Matrix
                switch (rest[..<open].trimmingCharacters(in: .whitespaces), n.count) {
                case ("translate", 1), ("translate", 2): next = Matrix(e: n[0], f: n.count > 1 ? n[1] : 0)
                case ("scale", 1), ("scale", 2): next = Matrix(a: n[0], d: n.count > 1 ? n[1] : n[0])
                case ("rotate", 1), ("rotate", 3):
                    let r = n[0] * .pi / 180, turn = Matrix(a: cos(r), b: sin(r), c: -sin(r), d: cos(r))
                    next = n.count == 1 ? turn : Matrix(e: n[1], f: n[2]).then(turn).then(Matrix(e: -n[1], f: -n[2]))
                case ("matrix", 6): next = Matrix(a: n[0], b: n[1], c: n[2], d: n[3], e: n[4], f: n[5])
                default: throw failure
                }
                out = out.then(next)
                rest = rest[rest.index(after: close)...]
            }
        }

        mutating func children(_ element: MarkupElement, _ inherited: Paint, _ matrix: Matrix, depth: Int, _ attributes: [String: String]) throws(Failure) -> [SceneItem] {
            guard depth <= 32 else { throw .oversized("groups nest deeper than 32 levels") }
            if let opacity = try opacity(attributes, "opacity"), opacity < 1 { throw .unsupported("opacity on \(element.name)") }
            let paint = try paint(attributes, inherited)
            var items: [SceneItem] = []
            for node in element.children {
                switch node {
                case .element(let child): items += try item(child, paint, matrix, depth: depth)
                case .text, .expression: throw .unsupported("text in \(element.name)")
                }
            }
            return items
        }

        mutating func item(_ element: MarkupElement, _ inherited: Paint, _ outer: Matrix, depth: Int) throws(Failure) -> [SceneItem] {
            let name = element.name
            if name == "title" || name == "desc" { return [] }
            guard let allowed = Self.shapes[name] else { throw .unsupported("the element \(name)") }
            let a = try attributes(element, allowed: allowed)
            var matrix = outer
            if let transform = a["transform"] { matrix = outer.then(try self.matrix(transform)) }
            if name == "g" { return try children(element, inherited, matrix, depth: depth + 1, a) }
            count += 1
            guard count <= maximumItems else { throw .oversized("the graphic has more than \(maximumItems) shapes") }
            for child in element.children {
                guard case .element(let e) = child, e.name == "title" || e.name == "desc" else { throw .unsupported("content in \(name)") }
            }
            let paint = try paint(a, inherited)
            func number(_ key: String) throws(Failure) -> Double { try length(a, key) ?? 0 }
            func size(_ key: String) throws(Failure) -> Double {
                let value = try number(key)
                guard value >= 0 else { throw .corrupt("\(key) on \(name) is negative") }
                return value
            }
            var path: ScenePath, isOpen = false
            switch name {
            case "rect":
                let w = try size("width"), h = try size("height")
                let x = try length(a, "rx"), y = try length(a, "ry"), rx = x ?? y ?? 0, ry = y ?? rx
                guard rx == ry else { throw .unsupported("different rx and ry on rect") }
                path = w > 0 && h > 0 ? .roundedRect(Rect(x: try number("x"), y: try number("y"), width: w, height: h), radius: rx) : ScenePath()
            case "circle", "ellipse":
                let rx = try size(name == "circle" ? "r" : "rx"), ry = try size(name == "circle" ? "r" : "ry")
                path = rx > 0 && ry > 0 ? .ellipse(in: Rect(x: try number("cx") - rx, y: try number("cy") - ry, width: 2 * rx, height: 2 * ry)) : ScenePath()
            case "line":
                path = ScenePath([.move(Point(x: try number("x1"), y: try number("y1"))), .line(Point(x: try number("x2"), y: try number("y2")))])
                isOpen = true
            case "path":
                let d = a["d"] ?? ""
                if d.isEmpty { path = ScenePath() } else {
                    guard let parsed = PathData.parse(d) else { throw .corrupt("the path data cannot be read") }
                    path = parsed
                }
            default:
                guard let n = PathData.numbers(a["points"] ?? ""), n.count % 2 == 0 else { throw .corrupt("points does not hold pairs of numbers") }
                path = .polygon(stride(from: 0, to: n.count, by: 2).map { Point(x: n[$0], y: n[$0 + 1]) }, closed: name == "polygon")
            }
            guard !path.commands.isEmpty else { return [] }
            path = ScenePath(path.commands.map {
                switch $0 {
                case .move(let p): .move(matrix(p))
                case .line(let p): .line(matrix(p))
                case .curve(let p, let q, let r): .curve(matrix(p), matrix(q), matrix(r))
                case .close: .close
                }
            })
            let opacity = try opacity(a, "opacity") ?? 1
            let fill = isOpen ? nil : paint.fill?.opacity(paint.fillOpacity * opacity)
            var stroke: Stroke?
            if let color = paint.stroke, paint.width > 0 {
                // One opacity for both would show the fill through the inner half of the stroke.
                guard opacity == 1 || fill == nil else { throw .unsupported("opacity on a shape with a fill and a stroke") }
                guard let scale = matrix.uniformScale else { throw .unsupported("a stroke under an uneven transform") }
                stroke = Stroke(color: color.opacity(paint.strokeOpacity * opacity), width: paint.width * scale, dash: paint.dash.map { $0 * scale }, cap: paint.cap, roundJoin: paint.roundJoin)
            }
            return fill == nil && stroke == nil ? [] : [.path(path, fill: fill, stroke: stroke)]
        }
    }
}

extension ScenePath {
    /// Straight lines through `points`.
    static func polygon(_ points: [Point], closed: Bool) -> ScenePath {
        guard let first = points.first, points.count > 1 else { return ScenePath() }
        return ScenePath([.move(first)] + points.dropFirst().map { .line($0) } + (closed ? [.close] : []))
    }
}
