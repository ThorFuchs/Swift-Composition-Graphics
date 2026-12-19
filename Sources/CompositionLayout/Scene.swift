// SPDX-License-Identifier: Apache-2.0

/// A vector path of absolute move, line, cubic curve and close commands.
public struct ScenePath: Hashable, Sendable {
    public enum Command: Hashable, Sendable {
        case move(Point)
        case line(Point)
        case curve(Point, Point, Point)
        case close
    }

    public var commands: [Command]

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

public struct Stroke: Hashable, Sendable {
    public enum Cap: String, Hashable, Sendable { case butt, round, square }
    public var color: RGBA
    public var width: Double
    public var dash: [Double]
    public var cap: Cap
    public var roundJoin: Bool

    public init(color: RGBA, width: Double = 1, dash: [Double] = [], cap: Cap = .butt, roundJoin: Bool = false) {
        self.color = color; self.width = width; self.dash = dash; self.cap = cap; self.roundJoin = roundJoin
    }
}

/// A run of text drawn from its baseline origin in one font.
public struct SceneText: Hashable, Sendable {
    public var text: String
    public var origin: Point
    public var font: FontSpec
    public var color: RGBA
    /// The advance width the layout measured.
    public var width: Double
}

/// One drawing operation. Items draw in order; later items draw on top.
public indirect enum SceneItem: Hashable, Sendable {
    case path(ScenePath, fill: RGBA?, stroke: Stroke?)
    case text(SceneText)
    /// Items clipped to a rounded rectangle, tagged with the source path of the widget that made them.
    case group([SceneItem], clip: ScenePath?, source: String?)
}

/// A laid-out widget: a size in points and drawing operations from the top-left corner.
public struct Scene: Hashable, Sendable {
    public var size: Size
    public var background: RGBA?
    public var items: [SceneItem]

    public init(size: Size, background: RGBA? = nil, items: [SceneItem]) {
        self.size = size; self.background = background; self.items = items
    }
}
