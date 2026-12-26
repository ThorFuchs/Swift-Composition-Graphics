// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import Foundation

/// Turns the text of a scene into paths, so that a drawing looks the same without its fonts.
/// `TextOutliner` in CompositionOutlines does it with the faces of `UIFontMetrics`.
public protocol TextOutlining: Sendable {
    /// `scene` with its text drawn as paths where the faces have the glyphs.
    func outlined(_ scene: Scene) -> Scene
}

/// Writes a scene as a static SVG document: paths, text, clip groups, embedded PNG images and
/// drawings of other renderers as images, with no scripts, links or external references. Output is deterministic: equal scenes give equal bytes.
public struct SVGWriter: Sendable {
    /// CSS font stacks for the scene's font families: the faces the layout measured
    /// (`UIFontMetrics`). A viewer without them falls back, and its widths differ.
    public var sansFamily: String
    /// The CSS font stack of code.
    public var monoFamily: String
    /// Whether every run of text states the width the layout measured (`textLength`), so that a
    /// viewer without the faces fits its own font into that width instead of running past the
    /// edge or a clip. With the measured faces it changes nothing visible. On by default.
    public var fitsText = true

    static let sourceSans = "'Source Sans 3', 'Source Sans Pro', sans-serif"
    static let inter = "Inter, sans-serif"

    /// A writer with the given font stacks. The default one of `sansFamily` becomes Inter's for a scene
    /// that was measured in Inter.
    public init(sansFamily: String = "'Source Sans 3', 'Source Sans Pro', sans-serif", monoFamily: String = "'Cascadia Mono', 'Cascadia Code', monospace") {
        self.sansFamily = sansFamily
        self.monoFamily = monoFamily
    }

    /// The scene as an SVG document with clip ids that start with `idPrefix`, so that several
    /// documents can share one HTML page under ids the caller chooses. Use a prefix that is a
    /// valid XML name start, such as ``isValidIDPrefix(_:)`` accepts.
    public func svg(_ scene: Scene, idPrefix: String) -> String {
        document(scene, idPrefix: idPrefix + "-")
    }

    /// Whether `prefix` can start the ids of ``svg(_:idPrefix:)``: 1 to 64 ASCII letters, digits,
    /// `-` or `_`, starting with a letter.
    public static func isValidIDPrefix(_ prefix: String) -> Bool {
        let bytes = Array(prefix.utf8)
        func isLetter(_ b: UInt8) -> Bool { (0x61...0x7A).contains(b) || (0x41...0x5A).contains(b) }
        guard (1...64).contains(bytes.count), let first = bytes.first, isLetter(first) else { return false }
        return bytes.allSatisfy { isLetter($0) || (0x30...0x39).contains($0) || $0 == 0x2D || $0 == 0x5F }
    }

    /// The scene as an SVG document of its size in points, with a `viewBox`.
    public func svg(_ scene: Scene) -> String {
        let body = document(scene, idPrefix: "\u{1}")
        guard body.contains("\u{1}") else { return body }
        // Clip ids are derived from the content, so several SVGs can share one HTML page.
        var hash: UInt32 = 2_166_136_261
        for byte in body.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        let hex = String(hash, radix: 16)
        return body.replacingOccurrences(of: "\u{1}", with: "c" + String(repeating: "0", count: 8 - hex.count) + hex + "-")
    }

    func document(_ scene: Scene, idPrefix: String) -> String {
        var out = ""
        var state = State()
        // The stack the caller chose wins; the default one follows the family of the scene.
        state.sansFamily = scene.sansFamily == .inter && sansFamily == Self.sourceSans ? Self.inter : sansFamily
        let w = number(scene.size.width), h = number(scene.size.height)
        out += "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(w)\" height=\"\(h)\" viewBox=\"0 0 \(w) \(h)\">\n"
        if let background = scene.background {
            out += "<rect width=\"\(w)\" height=\"\(h)\"\(paint("fill", background))/>\n"
        }
        write(scene.items, into: &out, indent: "", prefix: idPrefix, state: &state)
        out += "</svg>\n"
        return out
    }

    /// The ids given out so far.
    struct State { var clips = 0; var gradients = 0; var tiles: [SceneTile: String] = [:]; var sansFamily = ""; var images: [SceneImage: String] = [:] }

    func write(_ items: [SceneItem], into out: inout String, indent: String, prefix: String, state: inout State) {
        for item in items {
            switch item {
            case .path(let path, let fill, let stroke):
                out += indent + "<path d=\"\(data(path))\""
                out += fill.map { paint("fill", $0) } ?? " fill=\"none\""
                if let stroke { out += strokeAttributes(stroke) }
                out += "/>\n"
            case .shaded(let path, let top, let bottom):
                // In points of the drawing, because a flat path has no box to measure the gradient in.
                state.gradients += 1
                let id = "\(prefix)g\(state.gradients)", range = path.verticalRange
                out += indent + "<linearGradient id=\"\(id)\" gradientUnits=\"userSpaceOnUse\" x1=\"0\" y1=\"\(number(range.lowerBound))\" x2=\"0\" y2=\"\(number(range.upperBound))\">"
                out += "<stop offset=\"0\"\(paint("stop", top))/><stop offset=\"1\"\(paint("stop", bottom))/></linearGradient>\n"
                out += indent + "<path d=\"\(data(path))\" fill=\"url(#\(id))\"/>\n"
            case .filled(let path, let fill):
                let id: String
                switch fill {
                case .gradient(let angle, let stops):
                    state.gradients += 1
                    id = "\(prefix)g\(state.gradients)"
                    let (a, b) = SceneFill.ends(angle: angle, in: path.endPointBox)
                    out += indent + "<linearGradient id=\"\(id)\" gradientUnits=\"userSpaceOnUse\" x1=\"\(number(a.x))\" y1=\"\(number(a.y))\" x2=\"\(number(b.x))\" y2=\"\(number(b.y))\">"
                    out += stops.map { "<stop offset=\"\(number($0.offset))\"\(paint("stop", $0.color))/>" }.joined() + "</linearGradient>\n"
                case .tile(let tile):
                    if let known = state.tiles[tile] { id = known } else {
                        id = "\(prefix)t\(state.tiles.count + 1)"
                        state.tiles[tile] = id
                        let w = precise(tile.width), h = precise(tile.height)
                        out += indent + "<pattern id=\"\(id)\" patternUnits=\"userSpaceOnUse\" width=\"\(w)\" height=\"\(h)\"><rect width=\"\(w)\" height=\"\(h)\"\(paint("fill", tile.background))/>"
                        out += tile.shapes.map { "<path d=\"\(data($0.path))\" fill-rule=\"evenodd\"\(paint("fill", $0.color))/>" }.joined() + "</pattern>\n"
                    }
                }
                out += indent + "<path d=\"\(data(path))\" fill=\"url(#\(id))\"/>\n"
            case .text(let text):
                out += indent + "<text x=\"\(number(text.origin.x))\" y=\"\(number(text.origin.y))\""
                out += " font-family=\"\(escape(text.font.family == .mono ? monoFamily : state.sansFamily))\""
                out += " font-size=\"\(number(text.font.size))\""
                if text.font.family == .sans, text.font.weight != .regular { out += " font-weight=\"\(text.font.weight.rawValue)\"" }
                if text.font.italic { out += " font-style=\"italic\"" }
                out += paint("fill", text.color)
                if fitsText, text.width > 0 { out += " textLength=\"\(number(text.width))\" lengthAdjust=\"spacingAndGlyphs\"" }
                out += " xml:space=\"preserve\">\(escape(text.text))</text>\n"
            case .image(let image, let rect):
                // The file is written once, in its pixels; every place it is drawn at refers to it.
                let id: String
                if let known = state.images[image] { id = known } else {
                    id = "\(prefix)i\(state.images.count + 1)"
                    state.images[image] = id
                    out += indent + "<defs><image id=\"\(id)\" width=\"\(image.pixelWidth)\" height=\"\(image.pixelHeight)\" preserveAspectRatio=\"none\""
                    out += " href=\"data:image/png;base64,\(image.png.base64EncodedString())\"/></defs>\n"
                }
                let sx = precise(rect.width / Double(image.pixelWidth)), sy = precise(rect.height / Double(image.pixelHeight))
                out += indent + "<use href=\"#\(id)\" transform=\"matrix(\(sx) 0 0 \(sy) \(number(rect.x)) \(number(rect.y)))\"/>\n"
            case .drawing(let drawing, let rect):
                // An image of its own: its scripts don't run, nothing is loaded, and its IDs can't meet others.
                guard let svg = drawing.svg else {
                    if let image = drawing.image { write([.image(image, in: rect)], into: &out, indent: indent, prefix: prefix, state: &state) }
                    continue
                }
                out += indent + "<image x=\"\(number(rect.x))\" y=\"\(number(rect.y))\" width=\"\(number(rect.width))\" height=\"\(number(rect.height))\""
                out += " href=\"data:image/svg+xml;base64,\(Data(svg.utf8).base64EncodedString())\"/>\n"
            case .labeled(let children, let label):
                guard !children.isEmpty else { continue }
                out += indent + "<g role=\"img\" aria-label=\"\(escape(label))\">\n"
                write(children, into: &out, indent: indent + " ", prefix: prefix, state: &state)
                out += indent + "</g>\n"
            case .group(let children, let clip, let source):
                guard !children.isEmpty else { continue }
                var open = indent + "<g"
                if let source { open += " data-source=\"\(escape(source))\"" }
                if let clip {
                    state.clips += 1
                    let id = "\(prefix)\(state.clips)"
                    out += indent + "<clipPath id=\"\(id)\"><path d=\"\(data(clip))\"/></clipPath>\n"
                    open += " clip-path=\"url(#\(id))\""
                }
                out += open + ">\n"
                write(children, into: &out, indent: indent + " ", prefix: prefix, state: &state)
                out += indent + "</g>\n"
            }
        }
    }

    func strokeAttributes(_ s: Stroke) -> String {
        var out = paint("stroke", s.color) + " stroke-width=\"\(number(s.width))\""
        if s.cap != .butt { out += " stroke-linecap=\"\(s.cap.rawValue)\"" }
        if s.roundJoin { out += " stroke-linejoin=\"round\"" }
        if !s.dash.isEmpty { out += " stroke-dasharray=\"\(s.dash.map(number).joined(separator: " "))\"" }
        return out
    }

    func paint(_ attribute: String, _ c: RGBA) -> String {
        var out = " \(attribute == "stop" ? "stop-color" : attribute)=\"\(c.hex)\""
        if c.alpha < 1 { out += " \(attribute)-opacity=\"\(number(c.alpha))\"" }
        return out
    }

    func data(_ path: ScenePath) -> String {
        path.commands.map { command in
            switch command {
            case .move(let p): "M\(number(p.x)) \(number(p.y))"
            case .line(let p): "L\(number(p.x)) \(number(p.y))"
            case .curve(let a, let b, let c): "C\(number(a.x)) \(number(a.y)) \(number(b.x)) \(number(b.y)) \(number(c.x)) \(number(c.y))"
            case .close: "Z"
            }
        }.joined()
    }

    /// At most two decimals, no trailing zeros, no negative zero.
    func number(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        if r == r.rounded() && abs(r) < 1e15 { return String(Int(r)) }
        var s = String(format2(r))
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    /// A positive factor with eight decimals, without trailing zeros.
    func precise(_ v: Double) -> String {
        let units = Int((v * 1e8).rounded())
        var digits = String(units % 100_000_000)
        digits = String(repeating: "0", count: 8 - digits.count) + digits
        while digits.hasSuffix("0") { digits.removeLast() }
        return digits.isEmpty ? "\(units / 100_000_000)" : "\(units / 100_000_000).\(digits)"
    }

    func format2(_ v: Double) -> String {
        let negative = v < 0
        let cents = Int((abs(v) * 100).rounded())
        let whole = cents / 100, frac = cents % 100
        return (negative ? "-" : "") + "\(whole)." + (frac < 10 ? "0\(frac)" : "\(frac)")
    }

    func escape(_ s: String) -> String {
        var out = ""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default:
                if scalar.value < 0x20 && scalar != "\t" { continue }
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
