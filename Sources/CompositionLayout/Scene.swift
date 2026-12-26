// SPDX-License-Identifier: Apache-2.0

/// A vector path of absolute move, line, cubic curve and close commands.
public struct ScenePath: Hashable, Sendable {
    /// One path command, in points from the scene's top-left corner.
    public enum Command: Hashable, Sendable {
        /// Starts a subpath.
        case move(Point)
        /// A straight line.
        case line(Point)
        /// A cubic Bézier curve: two control points, then the end point.
        case curve(Point, Point, Point)
        /// Closes the subpath.
        case close
    }

    /// The commands, in order.
    public var commands: [Command]

    /// A path of `commands`.
    public init(_ commands: [Command] = []) { self.commands = commands }

    /// Parses the generated icon format: `M x y`, `L x y`, `C x1 y1 x2 y2 x y`, `Z`.
    init(iconData: String) {
        var commands: [Command] = []
        let tokens = iconData.split(separator: " ")
        var i = 0
        func n() -> Double { defer { i += 1 }; return i < tokens.count ? Double(tokens[i]) ?? 0 : 0 }
        while i < tokens.count {
            let op = tokens[i]; i += 1
            switch op {
            case "M": commands.append(.move(Point(x: n(), y: n())))
            case "L": commands.append(.line(Point(x: n(), y: n())))
            case "C": commands.append(.curve(Point(x: n(), y: n()), Point(x: n(), y: n()), Point(x: n(), y: n())))
            case "Z": commands.append(.close)
            default: break
            }
        }
        self.commands = commands
    }

    /// The smallest and largest y of the end points: the height a gradient spans. Marks have no
    /// curve that leaves it.
    package var verticalRange: ClosedRange<Double> {
        let ys = commands.compactMap { command -> Double? in
            switch command {
            case .move(let p), .line(let p), .curve(_, _, let p): p.y
            case .close: nil
            }
        }
        return (ys.min() ?? 0)...(ys.max() ?? 0)
    }

    /// The box around the end points.
    package var endPointBox: Rect {
        let xs = commands.compactMap { command -> Double? in
            switch command {
            case .move(let p), .line(let p), .curve(_, _, let p): p.x
            case .close: nil
            }
        }
        let left = xs.min() ?? 0, range = verticalRange
        return Rect(x: left, y: range.lowerBound, width: (xs.max() ?? 0) - left, height: range.upperBound - range.lowerBound)
    }

    /// The path scaled by `scale` and moved by `offset`.
    public func transformed(scale: Double, offset: Point) -> ScenePath {
        func t(_ p: Point) -> Point { Point(x: p.x * scale + offset.x, y: p.y * scale + offset.y) }
        return ScenePath(commands.map {
            switch $0 {
            case .move(let p): .move(t(p))
            case .line(let p): .line(t(p))
            case .curve(let a, let b, let c): .curve(t(a), t(b), t(c))
            case .close: .close
            }
        })
    }

    /// A rectangle with corner radius `r` (clamped to half the shorter side).
    public static func roundedRect(_ rect: Rect, radius r: Double) -> ScenePath {
        let r = min(max(0, r), rect.width / 2, rect.height / 2)
        guard r > 0 else {
            return ScenePath([.move(Point(x: rect.x, y: rect.y)), .line(Point(x: rect.maxX, y: rect.y)),
                              .line(Point(x: rect.maxX, y: rect.maxY)), .line(Point(x: rect.x, y: rect.maxY)), .close])
        }
        let k = 0.5522847498 * r
        let (x0, y0, x1, y1) = (rect.x, rect.y, rect.maxX, rect.maxY)
        return ScenePath([
            .move(Point(x: x0 + r, y: y0)), .line(Point(x: x1 - r, y: y0)),
            .curve(Point(x: x1 - r + k, y: y0), Point(x: x1, y: y0 + r - k), Point(x: x1, y: y0 + r)),
            .line(Point(x: x1, y: y1 - r)),
            .curve(Point(x: x1, y: y1 - r + k), Point(x: x1 - r + k, y: y1), Point(x: x1 - r, y: y1)),
            .line(Point(x: x0 + r, y: y1)),
            .curve(Point(x: x0 + r - k, y: y1), Point(x: x0, y: y1 - r + k), Point(x: x0, y: y1 - r)),
            .line(Point(x: x0, y: y0 + r)),
            .curve(Point(x: x0, y: y0 + r - k), Point(x: x0 + r - k, y: y0), Point(x: x0 + r, y: y0)),
            .close,
        ])
    }
}

/// How a path's outline is drawn.
public struct Stroke: Hashable, Sendable {
    /// Line ends, as in SVG and CoreGraphics.
    public enum Cap: String, Hashable, Sendable {
        /// Flat, at the end point.
        case butt
        /// Rounded past the end point.
        case round
        /// Square past the end point.
        case square
    }
    /// The color.
    public var color: RGBA
    /// The width, in points.
    public var width: Double
    /// Dash and gap lengths in points; empty for a solid line.
    public var dash: [Double]
    /// The line ends.
    public var cap: Cap
    /// Whether corners are rounded instead of mitered.
    public var roundJoin: Bool

    /// A stroke of `color` and `width`.
    public init(color: RGBA, width: Double = 1, dash: [Double] = [], cap: Cap = .butt, roundJoin: Bool = false) {
        self.color = color; self.width = width; self.dash = dash; self.cap = cap; self.roundJoin = roundJoin
    }
}

/// A run of text drawn from its baseline origin in one font.
public struct SceneText: Hashable, Sendable {
    /// The text.
    public var text: String
    /// The baseline origin.
    public var origin: Point
    /// The font.
    public var font: FontSpec
    /// The fill color.
    public var color: RGBA
    /// The advance width the layout measured.
    public var width: Double

    /// A run of `text` from the baseline `origin`.
    public init(text: String, origin: Point, font: FontSpec, color: RGBA, width: Double) {
        self.text = text; self.origin = origin; self.font = font; self.color = color; self.width = width
    }
}

/// One drawing operation. Items draw in order; later items draw on top.
public indirect enum SceneItem: Hashable, Sendable {
    /// A path filled, stroked or both; a nil paint is not drawn.
    case path(ScenePath, fill: RGBA?, stroke: Stroke?)
    /// A path filled with a vertical gradient over its own height, from its top edge to its bottom edge.
    case shaded(ScenePath, top: RGBA, bottom: RGBA)
    /// A path filled with a gradient or a pattern.
    case filled(ScenePath, SceneFill)
    /// A run of text in one font and color.
    case text(SceneText)
    /// A picture that fills a rectangle.
    case image(SceneImage, in: Rect)
    /// A drawing of another renderer that fills a rectangle.
    case drawing(SceneDrawing, in: Rect)
    /// Items clipped to a rounded rectangle, tagged with the source path of the widget that made them.
    case group([SceneItem], clip: ScenePath?, source: String?)
    /// Items that stand for one picture or text, with the words a screen reader says for them.
    case labeled([SceneItem], label: String)
}

/// A laid-out widget: a size in points and drawing operations from the top-left corner.
public struct Scene: Hashable, Sendable {
    /// The size, in points.
    public var size: Size
    /// A fill behind everything, or nil for transparent.
    public var background: RGBA?
    /// The drawing operations, back to front.
    public var items: [SceneItem]
    /// The family that proportional text was measured in, and that writers draw it in.
    public var sansFamily = UIFontMetrics.Family.sourceSans3

    /// A scene of `size` with `items`.
    public init(size: Size, background: RGBA? = nil, items: [SceneItem]) {
        self.size = size; self.background = background; self.items = items
    }
}
