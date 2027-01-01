// SPDX-License-Identifier: Apache-2.0
import ColorKit
import CompositionLayout
import struct CompositionLayout.SceneTile // DiagramKit 0.4 has one too.
import DiagramKit
import Paint

extension CompositionDiagramEngine {
    /// The gradients and patterns of a document style, at the place of their palette color. A pattern that the tile
    /// catalog does not have is nil, so its series keeps the plain color.
    nonisolated static func fills(of style: DiagramStyle, page: RGBA) -> [SceneFill?] {
        func rgb(_ color: DiagramColor) -> RGBColor { RGBColor(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255) }
        let page = RGBColor(red: page.red, green: page.green, blue: page.blue)
        return zip(style.palette, style.fills).map { color, fill in
            switch fill {
            case .plain: nil
            case .gradient(let gradient):
                .gradient(angle: gradient.angle, stops: gradient.stops.map { .init(offset: $0.offset, color: RGBA(rgb($0.color))) })
            case .pattern(let pattern):
                (try? TileCatalog.bundled().pattern(pattern.name)).flatMap { tile in
                    SceneTile(tile, TileFill(tile, color: rgb(color), page: page, ground: pattern.background.map(rgb), cellWidth: pattern.size))
                }.map(SceneFill.tile)
            }
        }
    }
}

private extension RGBA {
    init(_ color: RGBColor) { self.init(red: color.red, green: color.green, blue: color.blue) }
}

extension SceneTile {
    /// One cell of `pattern` in the colors and the size of `fill`.
    init?(_ pattern: TilePattern, _ fill: TileFill) {
        func color(_ channel: TileChannel) -> RGBA? {
            guard let hex = try? fill.colors[channel]?.hex() else { return nil }
            return RGBColor(hex: hex).map(RGBA.init)
        }
        guard let ground = color(.background) else { return nil }
        self.init(width: fill.cellWidth, height: fill.cellHeight, background: ground,
                  shapes: pattern.shapes(width: fill.cellWidth, height: fill.cellHeight).compactMap { shape in
                      color(shape.channel).map { Shape(ScenePath(shape.outline), color: $0) }
                  })
    }
}

private extension ScenePath {
    init(_ outline: TileShape.Outline) {
        func corners(_ points: [Point]) -> [Command] { points.enumerated().map { $0 == 0 ? .move($1) : .line($1) } + [.close] }
        switch outline {
        case .rectangle(let x, let y, let width, let height):
            self.init(corners([Point(x: x, y: y), Point(x: x + width, y: y), Point(x: x + width, y: y + height), Point(x: x, y: y + height)]))
        case .polygon(let values):
            self.init(corners(stride(from: 0, to: values.count - 1, by: 2).map { Point(x: values[$0], y: values[$0 + 1]) }))
        case .ellipse(let x, let y, let rx, let ry):
            // Four quarters; 0.5523 is the usual distance of the control points of a circle.
            func at(_ dx: Double, _ dy: Double) -> Point { Point(x: x + dx * rx, y: y + dy * ry) }
            let k = 0.5523
            self.init([.move(at(1, 0)), .curve(at(1, k), at(k, 1), at(0, 1)), .curve(at(-k, 1), at(-1, k), at(-1, 0)),
                       .curve(at(-1, -k), at(-k, -1), at(0, -1)), .curve(at(k, -1), at(1, -k), at(1, 0)), .close])
        }
    }
}
