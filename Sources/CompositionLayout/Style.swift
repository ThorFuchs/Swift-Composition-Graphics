// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// A length as written: points, or a fraction of the available space (`"50%"`).
enum Dimension: Hashable {
    case points(Double)
    case fraction(Double)

    /// Numbers and `"Npx"` are points; `"N%"` is a fraction.
    init?(_ value: MarkupLiteral?) {
        switch value {
        case .number(let n)?: self = .points(max(0, n))
        case .string(let s)?:
            if s.hasSuffix("%"), let n = Double(s.dropLast()) { self = .fraction(max(0, n) / 100); return }
            if s.hasSuffix("px"), let n = Double(s.dropLast(2)) { self = .points(max(0, n)); return }
            if let n = Double(s) { self = .points(max(0, n)); return }
            if s == "auto" { return nil }
            return nil
        default: return nil
        }
    }

    func resolve(_ available: Double?) -> Double? {
        switch self {
        case .points(let p): p
        case .fraction(let f): available.map { $0 * f }
        }
    }
}

enum Align: String { case start, center, end, stretch, baseline }
enum Justify: String { case start, center, end, between, around, evenly, stretch }

/// The box properties shared by every widget: spacing, size, fill, border.
struct BoxStyle {
    static let unit = 4.0

    var padding = EdgeInsets.zero
    var margin = EdgeInsets.zero
    var gap = 0.0
    var rowGap: Double?
    var columnGap: Double?
    var align: Align?
    var justify: Justify?
    var wrap = false
    var flex = 0.0
    var width: Dimension?
    var height: Dimension?
    var minWidth: Dimension?
    var maxWidth: Dimension?
    var minHeight: Dimension?
    var maxHeight: Dimension?
    var aspectRatio: Double?
    var background: RGBA?
    var border: Stroke?
    /// Borders on single edges (ChatKit's `Borders`), drawn as straight rules.
    var edges: [(edge: Edge, stroke: Stroke)] = []
    var radius = 0.0

    enum Edge: String, CaseIterable { case top, right, bottom, left }

    init() {}

    init(_ w: Widget, theme: WidgetTheme) {
        padding = Self.insets(w["padding"])
        margin = Self.insets(w["margin"])
        gap = Self.spacing(w["gap"]) ?? 0
        rowGap = Self.spacing(w["rowGap"])
        columnGap = Self.spacing(w["columnGap"])
        align = w.string("align").flatMap { Align(rawValue: $0 == "baseline" ? "baseline" : $0) }
        justify = w.string("justify").flatMap { Justify(rawValue: $0 == "space-between" ? "between" : $0) }
        // `wrap-reverse` wraps like `wrap`; the reversed line order is not drawn.
        wrap = w.string("wrap") == "wrap" || w.string("wrap") == "wrap-reverse" || w.isTrue("wrap")
        if let f = w["flex"] {
            if let n = f.number { flex = max(0, n) } else if f.string == "auto" || f.string == "1 1 auto" { flex = 1 }
        }
        if w["grow"]?.number ?? 0 > 0 { flex = max(flex, w["grow"]?.number ?? 0) }
        let size = Dimension(w["size"])
        width = Dimension(w["width"]) ?? size
        // A chart's `height` is the height of its plot, not of the whole widget.
        height = w.kind == .chart ? nil : Dimension(w["height"]) ?? size
        minWidth = Dimension(w["minWidth"]) ?? Dimension(w["minSize"])
        maxWidth = Dimension(w["maxWidth"]) ?? Dimension(w["maxSize"])
        minHeight = Dimension(w["minHeight"]) ?? Dimension(w["minSize"])
        maxHeight = Dimension(w["maxHeight"]) ?? Dimension(w["maxSize"])
        if let ar = w["aspectRatio"] {
            if let n = ar.number, n > 0 { aspectRatio = n }
            else if let s = ar.string, let slash = s.firstIndex(of: "/"),
                    let a = Double(s[..<slash].trimmingCharacters(in: .whitespaces)), let b = Double(s[s.index(after: slash)...].trimmingCharacters(in: .whitespaces)), a > 0, b > 0 {
                aspectRatio = a / b
            }
        }
        background = theme.background(w["background"])
        radius = theme.radius(w["radius"]) ?? 0
        if let b = w["border"], b.bool != false {
            let sideKeys = ["top", "right", "bottom", "left", "x", "y"]
            if b.isObject, sideKeys.contains(where: { b[$0] != nil }) {
                for edge in Edge.allCases {
                    let axisKey = edge == .left || edge == .right ? "x" : "y"
                    if let value = b[edge.rawValue] ?? b[axisKey], value.bool != false, let stroke = Self.stroke(value, theme: theme) {
                        edges.append((edge, stroke))
                    }
                }
            } else {
                border = Self.stroke(b, theme: theme)
            }
        }
    }

    /// One border: a width in points, or `{ size, color, style }`. `double`, `groove`, `ridge`,
    /// `inset` and `outset` are drawn solid.
    static func stroke(_ b: MarkupLiteral, theme: WidgetTheme) -> Stroke? {
        let width = b["size"]?.number ?? b.number ?? 1
        guard width > 0 else { return nil }
        let color = theme.borderColor(b["color"]) ?? theme.border
        let style = b["style"]?.string
        return Stroke(color: color, width: min(8, max(0.5, width)),
                      dash: style == "dashed" ? [4, 3] : style == "dotted" ? [1, 2] : [])
    }

    /// A spacing value: numbers count in units of 4 points; `"Npx"` is points.
    static func spacing(_ value: MarkupLiteral?) -> Double? {
        switch value {
        case .number(let n)?: return n * unit
        case .string(let s)?:
            if s.hasSuffix("px"), let n = Double(s.dropLast(2)) { return n }
            if let n = Double(s) { return n * unit }
            return nil
        default: return nil
        }
    }

    /// Padding or margin: one spacing, or an object with `x`, `y`, `top`, `bottom`, `left`/`start`, `right`/`end`.
    static func insets(_ value: MarkupLiteral?) -> EdgeInsets {
        guard let value else { return .zero }
        if value.isObject {
            let x = spacing(value["x"]), y = spacing(value["y"])
            return EdgeInsets(top: spacing(value["top"]) ?? y ?? 0,
                              leading: spacing(value["left"] ?? value["start"]) ?? x ?? 0,
                              bottom: spacing(value["bottom"]) ?? y ?? 0,
                              trailing: spacing(value["right"] ?? value["end"]) ?? x ?? 0)
        }
        return EdgeInsets(all: spacing(value) ?? 0)
    }
}

