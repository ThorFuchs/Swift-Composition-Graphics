// SPDX-License-Identifier: Apache-2.0
import CompositionLayout

/// Measures whether everything in a scene can be read: text inside its clip and the canvas, enough
/// contrast with what is painted behind it, and visible icons.
public struct SceneAudit: Sendable {
    public enum Problem: String, Sendable, CaseIterable {
        /// Text or an icon reaches past a clip or the canvas.
        case cut
        /// Text below 4.5:1, or below 3:1 from 24 pt, or from 18.5 pt in bold (WCAG AA).
        case textContrast
        /// An icon or another small stroke below 3:1.
        case iconContrast
        /// Two runs of text cover each other.
        case overlap
    }
    public struct Finding: Sendable, CustomStringConvertible {
        public let problem: Problem
        /// The text, or `icon`.
        public let subject: String
        /// The contrast ratio, or the points past the edge or of overlap.
        public let value: Double
        public var description: String { "\(problem.rawValue) \((value * 100).rounded() / 100): \(subject)" }
    }

    /// The runs of text in drawing order.
    public private(set) var texts: [SceneText] = []
    public private(set) var findings: [Finding] = []
    /// The lowest contrast of any text and of any icon.
    public private(set) var lowestTextContrast = 21.0
    public private(set) var lowestIconContrast = 21.0

    private var painted: [(polygons: [[Point]], box: Rect, color: RGBA)] = []
    private var boxes: [(text: String, box: Rect)] = []
    private let page: RGBA

    /// `page` is the color behind a scene without a background.
    public init(_ scene: Scene, page: RGBA) {
        self.page = scene.background ?? page
        visit(scene.items, clip: Rect(x: 0, y: 0, width: scene.size.width, height: scene.size.height))
    }

    private mutating func visit(_ items: [SceneItem], clip: Rect) {
        for item in items {
            switch item {
            case .group(let children, let path, _):
                visit(children, clip: path.map { Self.box(Self.polygons($0)).intersection(clip) } ?? clip)
            case .labeled(let children, _): visit(children, clip: clip)
            case .text(let text): check(text, clip)
            case .image, .drawing: break
            case .shaded(let path, _, let bottom): check(path, bottom, nil, clip)
            case .filled(let path, let fill): check(path, fill.plain, nil, clip)
            case .path(let path, let fill, let stroke): check(path, fill, stroke, clip)
            }
        }
    }

    private mutating func check(_ text: SceneText, _ clip: Rect) {
        texts.append(text)
        guard !text.text.allSatisfy(\.isWhitespace) else { return }
        let size = text.font.size
        let box = Rect(x: text.origin.x, y: text.origin.y - 0.72 * size, width: text.width, height: 0.92 * size)
        let past = max(clip.x - box.x, box.maxX - clip.maxX, clip.y - box.y, box.maxY - clip.maxY)
        if past > 0.5 { findings.append(Finding(problem: .cut, subject: text.text, value: past)) }
        for other in boxes {
            let common = box.intersection(other.box)
            if min(common.width, common.height) > 1 { findings.append(Finding(problem: .overlap, subject: "\(other.text) | \(text.text)", value: min(common.width, common.height))) }
        }
        boxes.append((text.text, box))
        let large = size >= 24 || (size >= 18.5 && text.font.weight.rawValue >= 700)
        // The background can change along a run, so look behind its start, middle and end.
        let ratio = [0.02, 0.5, 0.98].map { contrast(text.color, at: Point(x: box.x + box.width * $0, y: text.origin.y - 0.25 * size)) }.min()!
        lowestTextContrast = min(lowestTextContrast, ratio)
        if ratio < (large ? 3 : 4.5) { findings.append(Finding(problem: .textContrast, subject: text.text, value: ratio)) }
    }

    private mutating func check(_ path: ScenePath, _ fill: RGBA?, _ stroke: Stroke?, _ clip: Rect) {
        let polygons = Self.polygons(path), box = Self.box(polygons)
        // Icons are strokes in a box of up to 40 pt; longer strokes are rules, borders and grid lines.
        if fill == nil, let stroke, stroke.cap == .round, max(box.width, box.height) <= 40, max(box.width, box.height) > 0 {
            let past = max(clip.x - box.x, box.maxX - clip.maxX, clip.y - box.y, box.maxY - clip.maxY)
            if past > 0.5 { findings.append(Finding(problem: .cut, subject: "icon", value: past)) }
            let ratio = contrast(stroke.color, at: Point(x: box.x + box.width / 2, y: box.y + box.height / 2))
            lowestIconContrast = min(lowestIconContrast, ratio)
            if ratio < 3 { findings.append(Finding(problem: .iconContrast, subject: "icon", value: ratio)) }
        }
        if let fill, fill.alpha > 0 { painted.append((polygons, box, fill)) }
    }

    /// The contrast of `color` with everything painted so far at `point`.
    private func contrast(_ color: RGBA, at point: Point) -> Double {
        var behind = page
        for layer in painted where layer.box.contains(point) && Self.contains(point, layer.polygons) { behind = Self.over(layer.color, behind) }
        return Self.over(color, behind).contrast(with: behind)
    }

    private static func over(_ top: RGBA, _ bottom: RGBA) -> RGBA {
        var opaque = top; opaque.alpha = 1
        return bottom.mixed(with: opaque, top.alpha)
    }

    /// Subpaths as polygons, with eight chords for each curve.
    static func polygons(_ path: ScenePath) -> [[Point]] {
        var out: [[Point]] = [], current: [Point] = []
        for command in path.commands {
            switch command {
            case .move(let p): if !current.isEmpty { out.append(current) }; current = [p]
            case .line(let p): current.append(p)
            case .curve(let a, let b, let c):
                let s = current.last ?? a
                for i in 1...8 {
                    let t = Double(i) / 8, u = 1 - t
                    func at(_ s: Double, _ a: Double, _ b: Double, _ c: Double) -> Double { u * u * u * s + 3 * u * u * t * a + 3 * u * t * t * b + t * t * t * c }
                    current.append(Point(x: at(s.x, a.x, b.x, c.x), y: at(s.y, a.y, b.y, c.y)))
                }
            case .close: break
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    static func box(_ polygons: [[Point]]) -> Rect {
        let points = polygons.joined()
        guard let first = points.first else { return Rect(x: 0, y: 0, width: 0, height: 0) }
        var (x0, y0, x1, y1) = (first.x, first.y, first.x, first.y)
        for p in points { x0 = min(x0, p.x); y0 = min(y0, p.y); x1 = max(x1, p.x); y1 = max(y1, p.y) }
        return Rect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Nonzero winding, as SVG and PDF fill.
    static func contains(_ p: Point, _ polygons: [[Point]]) -> Bool {
        var winding = 0
        for polygon in polygons {
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                let side = (b.x - a.x) * (p.y - a.y) - (p.x - a.x) * (b.y - a.y)
                if a.y <= p.y, b.y > p.y, side > 0 { winding += 1 } else if a.y > p.y, b.y <= p.y, side < 0 { winding -= 1 }
            }
        }
        return winding != 0
    }
}

private extension Rect {
    func contains(_ p: Point) -> Bool { p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY }
    func intersection(_ o: Rect) -> Rect {
        let x0 = max(x, o.x), y0 = max(y, o.y)
        return Rect(x: x0, y: y0, width: max(0, min(maxX, o.maxX) - x0), height: max(0, min(maxY, o.maxY) - y0))
    }
}
