// SPDX-License-Identifier: Apache-2.0
import Foundation

/// A gradient or a pattern in place of the one color of an area that stands for a category.
public enum SceneFill: Hashable, Sendable {
    /// A straight gradient across the box of the path. `angle` in degrees: 0 from left to right, 90 from top to bottom.
    case gradient(angle: Double, stops: [Stop])
    /// A tile repeated from the corner of the scene, so that neighboring areas continue it.
    case tile(SceneTile)

    /// A color of a gradient at `offset`, from 0 to 1.
    public struct Stop: Hashable, Sendable {
        /// The place, from 0 to 1; the offsets of a gradient rise.
        public var offset: Double
        /// The color there.
        public var color: RGBA

        /// `color` at `offset`.
        public init(offset: Double, color: RGBA) { self.offset = offset; self.color = color }
    }

    /// Whether it can be drawn; an area with another one keeps its color.
    public var isDrawable: Bool {
        switch self {
        case .gradient(let angle, let stops):
            angle.isFinite && stops.count >= 2 && stops.allSatisfy { (0...1).contains($0.offset) }
                && zip(stops, stops.dropFirst()).allSatisfy { $0.offset <= $1.offset }
        case .tile(let tile):
            (1...1000).contains(tile.width) && (1...1000).contains(tile.height)
        }
    }

    /// The same fill with every alpha multiplied by `factor`.
    public func opacity(_ factor: Double) -> SceneFill {
        switch self {
        case .gradient(let angle, let stops):
            return .gradient(angle: angle, stops: stops.map { Stop(offset: $0.offset, color: $0.color.opacity(factor)) })
        case .tile(var tile):
            tile.background = tile.background.opacity(factor)
            for i in tile.shapes.indices { tile.shapes[i].color = tile.shapes[i].color.opacity(factor) }
            return .tile(tile)
        }
    }

    /// The color that stands for the fill where one is needed: the last stop, or the ground of the tile.
    package var plain: RGBA {
        switch self {
        case .gradient(_, let stops): stops.last?.color ?? .clear
        case .tile(let tile): tile.background
        }
    }

    /// Both ends of a gradient in `box`, from edge to edge at every angle.
    package static func ends(angle: Double, in box: Rect) -> (start: Point, end: Point) {
        let x = cos(angle * .pi / 180), y = sin(angle * .pi / 180), reach = 0.5 / max(abs(x), abs(y))
        func at(_ sign: Double) -> Point { Point(x: box.x + (0.5 + sign * x * reach) * box.width, y: box.y + (0.5 + sign * y * reach) * box.height) }
        return (at(-1), at(1))
    }
}

/// The cell of a pattern: shapes on a ground, in points, y pointing down.
///
/// A shape that crosses an edge has to come again at the opposite one, because each cell is clipped. No shape is
/// larger than the cell.
public struct SceneTile: Hashable, Sendable {
    /// One shape in one color, inside by the even-odd rule.
    public struct Shape: Hashable, Sendable {
        /// The outline.
        public var path: ScenePath
        /// The color.
        public var color: RGBA

        /// `path` in `color`.
        public init(_ path: ScenePath, color: RGBA) { self.path = path; self.color = color }
    }

    /// The width of the cell, from 1 to 1000.
    public var width: Double
    /// The height of the cell, from 1 to 1000.
    public var height: Double
    /// The ground.
    public var background: RGBA
    /// The shapes, back to front.
    public var shapes: [Shape]

    /// A cell of `width` × `height` with `shapes` on `background`.
    public init(width: Double, height: Double, background: RGBA, shapes: [Shape]) {
        self.width = width; self.height = height; self.background = background; self.shapes = shapes
    }
}
