// SPDX-License-Identifier: Apache-2.0

/// A point in points, y growing downwards.
public struct Point: Hashable, Sendable {
    /// Horizontal position.
    public var x: Double
    /// Vertical position, downwards.
    public var y: Double
    /// A point at `x`, `y`.
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// A width and height in points.
public struct Size: Hashable, Sendable {
    /// The width.
    public var width: Double
    /// The height.
    public var height: Double
    /// A size of `width` by `height`.
    public init(width: Double, height: Double) { self.width = width; self.height = height }
    /// No size.
    public static let zero = Size(width: 0, height: 0)
}

/// An axis-aligned rectangle from its top-left corner.
public struct Rect: Hashable, Sendable {
    /// The left edge.
    public var x: Double
    /// The top edge.
    public var y: Double
    /// The width.
    public var width: Double
    /// The height.
    public var height: Double

    /// A rectangle at `x`, `y` of `width` by `height`.
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    /// The right edge.
    public var maxX: Double { x + width }
    /// The bottom edge.
    public var maxY: Double { y + height }
    /// The horizontal center.
    public var midX: Double { x + width / 2 }
    /// The vertical center.
    public var midY: Double { y + height / 2 }

    /// The rectangle shrunk by `e` on each side, never below zero size.
    public func inset(by e: EdgeInsets) -> Rect {
        Rect(x: x + e.leading, y: y + e.top, width: max(0, width - e.horizontal), height: max(0, height - e.vertical))
    }
}

/// Space on each side of a box, in points.
public struct EdgeInsets: Hashable, Sendable {
    /// Space above.
    public var top: Double
    /// Space on the left.
    public var leading: Double
    /// Space below.
    public var bottom: Double
    /// Space on the right.
    public var trailing: Double

    /// Insets per side.
    public init(top: Double = 0, leading: Double = 0, bottom: Double = 0, trailing: Double = 0) {
        self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing
    }

    /// The same inset on every side.
    public init(all: Double) { self.init(top: all, leading: all, bottom: all, trailing: all) }

    /// Left plus right.
    public var horizontal: Double { leading + trailing }
    /// Top plus bottom.
    public var vertical: Double { top + bottom }
    /// No insets.
    public static let zero = EdgeInsets()
}
