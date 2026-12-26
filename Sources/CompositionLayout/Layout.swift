// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup

/// Measures and places a widget tree, then emits its scene.
///
/// The layout is a deterministic subset of CSS flexbox: stacks along one axis with gap, padding,
/// margin, `align`, `justify`, `wrap` and `flex` growth; shrinking down to the longest word;
/// equal-column grids; fixed, fractional, minimum and maximum sizes. Sizes are in points.
final class LayoutEngine {
    let theme: WidgetTheme
    let measurer: any TextMeasurer
    let assets: LocalAssets
    /// Items drawn for graphics so far; see `drawAsset`.
    var graphicItems = 0
    var diagnostics: [Diagnostic] = []
    /// Whether drawing a text also checks that no word is wider than its place.
    var checksWords = false
    var breaksWord = false
    private var styles: [String: BoxStyle] = [:]
    private var measured: [MeasureKey: Size] = [:]
    private var reported: Set<String> = []

    struct MeasureKey: Hashable { let path: String; let width: Double? }

    init(theme: WidgetTheme, measurer: any TextMeasurer, assets: LocalAssets = LocalAssets()) {
        self.theme = theme
        self.measurer = measurer
        self.assets = assets
    }

    // MARK: Style

    func style(_ w: Widget) -> BoxStyle {
        if let s = styles[w.path] { return s }
        var s = BoxStyle(w, theme: theme)
        switch w.name {
        case "card":
            if w["padding"] == nil { s.padding = EdgeInsets(all: 16) }
            if w["background"] == nil { s.background = theme.surfaceElevated }
            if w["border"] == nil { s.border = Stroke(color: theme.border, width: 1) }
            if w["radius"] == nil { s.radius = 16 }
            if w["gap"] == nil { s.gap = 8 }
            // ChatKit's card sizes, as a largest width; `full` takes the whole width.
            if w["maxWidth"] == nil, w["width"] == nil {
                switch w.string("size") {
                case "sm": s.maxWidth = .points(360)
                case "md": s.maxWidth = .points(480)
                case "lg": s.maxWidth = .points(640)
                default: break
                }
            }
        case "listview":
            if w["gap"] == nil { s.gap = 4 }
        case "image":
            // A drawing is made for its size: enlarged, its words would be larger than those around it.
            if case .drawing(let drawing)? = assets.content(w), case .points(let wide)? = s.width, wide > drawing.size.width { s.width = .points(drawing.size.width) }
            // One given side sets the other by the picture's proportions.
            if s.aspectRatio == nil, (s.width == nil) != (s.height == nil), let natural = assets.size(w) { s.aspectRatio = natural.width / natural.height }
        default: break
        }
        if case .stack(.horizontal) = w.kind, s.align == nil { s.align = .center }
        if case .spacer = w.kind, w["flex"] == nil { s.flex = 1 }
        styles[w.path] = s
        return s
    }

    func note(_ code: Diagnostic.Code, _ message: String, _ w: Widget) {
        let key = "\(code.rawValue)|\(w.path)"
        guard reported.insert(key).inserted else { return }
        diagnostics.append(Diagnostic(severity: code == .overflow ? .warning : .info, code: code, message: message, path: w.path))
    }

    // MARK: Measuring

    /// The margin-box size of `w` given the available width (nil: unbounded).
    func measure(_ w: Widget, _ available: Double?) -> Size {
        let key = MeasureKey(path: w.path, width: available.map { ($0 * 100).rounded() / 100 })
        if let size = measured[key] { return size }
        let s = style(w)
        let inner = available.map { max(0, $0 - s.margin.horizontal) }
        var fixedWidth = s.width?.resolve(inner)
        if fixedWidth == nil, let ar = s.aspectRatio, let h = s.height?.resolve(nil) { fixedWidth = h * ar }
        let contentAvailable = (fixedWidth ?? inner).map { max(0, $0 - s.padding.horizontal) }
        let content = contentSize(w, contentAvailable)
        var width = fixedWidth ?? (content.width + s.padding.horizontal)
        if fixedWidth == nil, let inner, !isRigid(w) { width = min(width, inner) }
        width = clamp(width, s.minWidth?.resolve(inner), s.maxWidth?.resolve(inner))
        var height = s.height?.resolve(nil) ?? (s.aspectRatio.map { width / $0 } ?? content.height + s.padding.vertical)
        height = clamp(height, s.minHeight?.resolve(nil), s.maxHeight?.resolve(nil))
        let size = Size(width: width + s.margin.horizontal, height: height + s.margin.vertical)
        measured[key] = size
        return size
    }

    /// Leaves that keep their size whatever the available width (they overflow instead of shrinking).
    func isRigid(_ w: Widget) -> Bool {
        switch w.kind {
        case .icon, .badge, .button, .checkbox, .radio, .shape, .overlay: true
        case .segmented: !w.isTrue("block")
        default: false
        }
    }

    func clamp(_ v: Double, _ low: Double?, _ high: Double?) -> Double {
        var v = v
        if let high { v = min(v, high) }
        if let low { v = max(v, low) }
        return v
    }

    /// The narrowest margin-box width `w` can take without overflowing.
    func minimumWidth(_ w: Widget) -> Double {
        let s = style(w)
        if let fixed = s.width?.resolve(nil) { return fixed + s.margin.horizontal }
        var content: Double
        switch w.kind {
        case .text:
            content = breaker(w).minimumWidth(w.runs)
        case .stack(.horizontal):
            if s.wrap {
                content = w.children.map(minimumWidth).max() ?? 0
            } else {
                content = w.children.map(minimumWidth).reduce(0, +) + gapTotal(s.columnGap ?? s.gap, w.children.count)
            }
        case .stack(.vertical), .grid:
            content = w.children.map(minimumWidth).max() ?? 0
        case .table:
            content = tableMinimumWidth(w)
        case .chart:
            content = 120
        case .segmented:
            content = w.isTrue("block") ? Double(segmentedMetrics(w).widths.count) * 40 : contentSize(w, nil).width
        case .spacer:
            content = w.parentAxis == .horizontal ? (Dimension(w["minSize"])?.resolve(nil) ?? 0) : 0
        case .divider, .image, .placeholder, .field:
            content = 0
        default:
            content = contentSize(w, nil).width
        }
        let width = clamp(content + s.padding.horizontal, s.minWidth?.resolve(nil), nil)
        return width + s.margin.horizontal
    }

    func gapTotal(_ gap: Double, _ count: Int) -> Double { count > 1 ? gap * Double(count - 1) : 0 }

    /// The content size (inside padding).
    func contentSize(_ w: Widget, _ available: Double?) -> Size {
        let s = style(w)
        switch w.kind {
        case .stack(.vertical):
            var width = 0.0, height = 0.0
            for child in w.children {
                let size = measure(child, available)
                width = max(width, size.width)
                height += size.height
            }
            height += gapTotal(s.rowGap ?? s.gap, w.children.count)
            return Size(width: width, height: height)
        case .stack(.horizontal):
            if s.wrap { return wrapLines(w, available).size }
            let widths = rowWidths(w, available)
            var height = 0.0
            for (child, width) in zip(w.children, widths) { height = max(height, measure(child, width).height) }
            var width = widths.reduce(0, +) + gapTotal(s.columnGap ?? s.gap, w.children.count)
            if let available, w.children.contains(where: { style($0).flex > 0 }) { width = max(width, available) }
            return Size(width: width, height: height)
        case .grid:
            let layout = gridLayout(w, available)
            return Size(width: layout.width, height: layout.rows.reduce(0) { $0 + $1.height } + gapTotal(layout.rowGap, layout.rows.count))
        case .text(let role):
            let block = textBlock(w, role: role, width: available)
            // `minLines` reserves the height of that many lines.
            let minLines = Double(min(50, max(0, Int(w["minLines"]?.number ?? 0))))
            return Size(width: block.width, height: max(block.height, minLines * block.lineHeight))
        case .badge:
            let m = badgeMetrics(w)
            let text = breaker(w, font: m.font).maximumWidth(w.runs)
            return Size(width: text + 2 * m.padding, height: m.height)
        case .icon:
            let size = theme.iconSize(w.string("size"))
            return Size(width: size, height: size)
        case .divider:
            let thickness = dividerThickness(w), spacing = BoxStyle.spacing(w["spacing"]) ?? 0
            return w.parentAxis == .vertical
                ? Size(width: available ?? 0, height: thickness + 2 * spacing)
                : Size(width: thickness + 2 * spacing, height: 0)
        case .spacer:
            let minSize = Dimension(w["minSize"])?.resolve(nil) ?? 0
            return w.parentAxis == .vertical ? Size(width: 0, height: minSize) : Size(width: minSize, height: 0)
        case .overlay:
            return .zero
        case .shape:
            return ShapeSpec(w)?.box.size ?? .zero
        case .image:
            if let natural = assets.size(w) {
                let width = s.width != nil ? available ?? natural.width : min(available ?? natural.width, natural.width)
                return Size(width: width, height: width * natural.height / natural.width)
            }
            return Size(width: min(available ?? 64, 64), height: 64)
        case .button:
            let m = buttonMetrics(w)
            if w.isTrue("uniform") { return Size(width: m.height, height: m.height) }
            var width = breaker(w, font: m.font).maximumWidth(w.runs) + 2 * m.padding
            if w.string("iconStart") != nil { width += m.iconSize + 6 }
            if w.string("iconEnd") != nil { width += m.iconSize + 6 }
            if w.isTrue("block"), let available { width = max(width, available) }
            return Size(width: width, height: m.height)
        case .checkbox:
            let font = FontSpec(size: 14)
            let label = breaker(w, font: font).maximumWidth(w.runs)
            return Size(width: 16 + (label > 0 ? 8 + label : 0), height: 20)
        case .field:
            let height = w.name == "textarea" ? Double(Int(w["rows"]?.number ?? 3)) * 20 + 12 : theme.controlHeight(w.string("size"), default: 32)
            return Size(width: available ?? 200, height: height)
        case .table:
            let layout = tableLayout(w, available)
            return Size(width: layout.width, height: layout.height)
        case .chart:
            let width = available ?? 360
            return Size(width: width, height: chart(w, width: width, origin: Point(x: 0, y: 0)).height)
        case .radio:
            return Size(width: 16, height: 20)
        case .segmented:
            let m = segmentedMetrics(w)
            var width = m.widths.reduce(0, +) + 4
            if w.isTrue("block"), let available { width = max(width, available) }
            return Size(width: width, height: m.height)
        case .placeholder:
            let height = w.name == "chart" ? (Dimension(w["height"])?.resolve(nil) ?? 160) : 64
            return Size(width: available ?? 240, height: height)
        }
    }

    // MARK: Rows

    /// Widths of a row's children (margin boxes), fitting `available` where possible.
    func rowWidths(_ w: Widget, _ available: Double?) -> [Double] {
        let s = style(w)
        let children = w.children
        let gaps = gapTotal(s.columnGap ?? s.gap, children.count)
        var widths: [Double] = children.map { child in
            style(child).flex > 0 ? minimumWidth(child) : measure(child, nil).width
        }
        guard let available else { return widths }
        let space = available - gaps
        let total = widths.reduce(0, +)
        if total > space + 0.001 {
            // Shrink in proportion to how far each child can give, down to its minimum.
            let minimums = children.map(minimumWidth)
            let give = zip(widths, minimums).map { max(0, $0 - $1) }
            let giveTotal = give.reduce(0, +)
            let deficit = total - space
            if giveTotal > 0 {
                let ratio = min(1, deficit / giveTotal)
                widths = zip(widths, give).map { $0 - $1 * ratio }
            }
            if widths.reduce(0, +) > space + 0.5 {
                note(.overflow, "the row needs \(Int(widths.reduce(0, +) + gaps)) pt but has \(Int(available)) pt", w)
            }
        } else {
            let flexTotal = children.map { style($0).flex }.reduce(0, +)
            if flexTotal > 0 {
                let extra = space - total
                widths = zip(children, widths).map { child, width in
                    let f = style(child).flex
                    return f > 0 ? width + extra * f / flexTotal : width
                }
            } else if s.justify == .stretch, !children.isEmpty {
                let extra = (space - total) / Double(children.count)
                widths = widths.map { $0 + extra }
            }
        }
        return widths
    }

    struct WrapLine { var items: [(Widget, Double)]; var height: Double }
    struct WrapLayout { var lines: [WrapLine]; var size: Size }

    func wrapLines(_ w: Widget, _ available: Double?) -> WrapLayout {
        let s = style(w)
        let columnGap = s.columnGap ?? s.gap, rowGap = s.rowGap ?? s.gap
        var lines: [WrapLine] = []
        var current: [(Widget, Double)] = []
        var x = 0.0
        for child in w.children {
            var width = measure(child, available).width
            if let available { width = min(width, available) }
            if let available, !current.isEmpty, x + columnGap + width > available + 0.001 {
                lines.append(WrapLine(items: current, height: 0))
                current = []
                x = 0
            }
            x += (current.isEmpty ? 0 : columnGap) + width
            current.append((child, width))
        }
        if !current.isEmpty { lines.append(WrapLine(items: current, height: 0)) }
        var width = 0.0
        for i in lines.indices {
            lines[i].height = lines[i].items.map { measure($0.0, $0.1).height }.max() ?? 0
            width = max(width, lines[i].items.map(\.1).reduce(0, +) + gapTotal(columnGap, lines[i].items.count))
        }
        let height = lines.map(\.height).reduce(0, +) + gapTotal(rowGap, lines.count)
        return WrapLayout(lines: lines, size: Size(width: width, height: height))
    }

    // MARK: Grids

    struct GridCell { var widget: Widget; var column: Int; var span: Int }
    struct GridRow { var cells: [GridCell]; var height: Double }
    struct GridLayout { var columns: Int; var columnWidth: Double; var columnGap: Double; var rowGap: Double; var rows: [GridRow]; var width: Double }

    func gridLayout(_ w: Widget, _ available: Double?) -> GridLayout {
        let s = style(w)
        var columns = Int(w["columns"]?.number ?? 0)
        if columns <= 0, let text = w.string("columns"), text.hasPrefix("repeat("),
           let n = Int(text.dropFirst(7).prefix(while: { $0.isNumber })) { columns = n }
        if columns <= 0 { columns = 2 }
        columns = min(columns, 24)
        let columnGap = s.columnGap ?? s.gap, rowGap = s.rowGap ?? s.gap
        let columnWidth: Double
        if let available {
            columnWidth = max(0, (available - Double(columns - 1) * columnGap) / Double(columns))
        } else {
            columnWidth = w.children.map { measure($0, nil).width }.max() ?? 0
        }
        var rows: [GridRow] = []
        var cells: [GridCell] = []
        var column = 0
        for child in w.children {
            let span = min(columns, max(1, Int(child["colSpan"]?.number ?? child["span"]?.number ?? 1)))
            if column + span > columns { rows.append(GridRow(cells: cells, height: 0)); cells = []; column = 0 }
            cells.append(GridCell(widget: child, column: column, span: span))
            column += span
        }
        if !cells.isEmpty { rows.append(GridRow(cells: cells, height: 0)) }
        for i in rows.indices {
            rows[i].height = rows[i].cells.map { measure($0.widget, cellWidth($0.span, columnWidth, columnGap)).height }.max() ?? 0
        }
        let width = Double(columns) * columnWidth + Double(columns - 1) * columnGap
        return GridLayout(columns: columns, columnWidth: columnWidth, columnGap: columnGap, rowGap: rowGap, rows: rows, width: width)
    }

    func cellWidth(_ span: Int, _ columnWidth: Double, _ gap: Double) -> Double {
        Double(span) * columnWidth + Double(span - 1) * gap
    }

    // MARK: Text

    func typeStyle(_ w: Widget, role: Widget.TextRole) -> (WidgetTheme.TypeStyle, FontWeight, RGBA) {
        let size = w.string("size")
        let weight = FontWeight(token: w.string("weight"))
        let color = theme.color(w["color"])
        switch role {
        case .title: return (theme.titleStyle(size), weight ?? .semibold, color ?? theme.prose)
        case .caption: return (theme.captionStyle(size), weight ?? .regular, color ?? theme.secondary)
        case .label: return (theme.labelStyle(size), weight ?? .medium, color ?? theme.secondary)
        case .code: return (theme.textStyle("sm"), .regular, color ?? theme.prose)
        case .text, .markdown: return (theme.textStyle(size), weight ?? .regular, color ?? theme.prose)
        }
    }

    func breaker(_ w: Widget, font: FontSpec? = nil) -> LineBreaker {
        if let font { return LineBreaker(measurer: measurer, baseFont: font) }
        if case .text(let role) = w.kind {
            let (type, weight, _) = typeStyle(w, role: role)
            return LineBreaker(measurer: measurer, baseFont: FontSpec(family: role == .code ? .mono : .sans, size: type.size, weight: weight, italic: w.isTrue("italic")))
        }
        return LineBreaker(measurer: measurer, baseFont: FontSpec(size: 14))
    }

    func textBlock(_ w: Widget, role: Widget.TextRole, width: Double?) -> TextBlock {
        let (type, _, _) = typeStyle(w, role: role)
        let truncate = w.isTrue("truncate")
        let maxLines = w["maxLines"]?.number.map { Int($0) } ?? (truncate ? 1 : nil)
        let block = breaker(w).layout(w.runs, width: width ?? .infinity, maxLines: maxLines, lineHeight: type.lineHeight)
        if block.truncated, maxLines == nil { note(.truncated, "text is cut to fit \(Int(width ?? 0)) pt", w) }
        return block
    }

    struct BadgeMetrics { var font: FontSpec; var height: Double; var padding: Double }

    func badgeMetrics(_ w: Widget) -> BadgeMetrics {
        switch w.string("size") {
        case "lg": BadgeMetrics(font: FontSpec(size: 14, weight: .medium), height: 26, padding: 10)
        case "md": BadgeMetrics(font: FontSpec(size: 13, weight: .medium), height: 22, padding: 8)
        default: BadgeMetrics(font: FontSpec(size: 12, weight: .medium), height: 20, padding: 7)
        }
    }

    struct ButtonMetrics { var font: FontSpec; var height: Double; var padding: Double; var iconSize: Double }

    func buttonMetrics(_ w: Widget) -> ButtonMetrics {
        let height = theme.controlHeight(w.string("size"), default: 32)
        let iconSize = w.string("iconSize").map { theme.iconSize($0) } ?? (height <= 28 ? 14 : 16)
        return ButtonMetrics(font: FontSpec(size: height <= 28 ? 13 : 14, weight: .semibold), height: height,
                             padding: (height * 0.4).rounded(), iconSize: iconSize)
    }

    struct SegmentedMetrics { var labels: [String]; var selected: Int?; var widths: [Double]; var height: Double; var font: FontSpec }

    func segmentedMetrics(_ w: Widget) -> SegmentedMetrics {
        let options = w["options"]?.array ?? []
        let value = w.string("defaultValue") ?? w.string("value")
        let labels = options.map { $0["label"]?.string ?? $0["value"]?.string ?? "" }
        let selected = options.firstIndex { $0["value"]?.string != nil && $0["value"]?.string == value }
        let height = theme.controlHeight(w.string("size"), default: 32)
        let font = FontSpec(size: height <= 28 ? 13 : 14, weight: .semibold)
        let widths = labels.map { measurer.width(of: $0, font: font) + 24 }
        return SegmentedMetrics(labels: labels, selected: selected, widths: widths, height: height, font: font)
    }

    func dividerThickness(_ w: Widget) -> Double { max(0.5, Dimension(w["size"])?.resolve(nil) ?? 1) }
}
