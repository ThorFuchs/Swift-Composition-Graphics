// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// A chart read from widget markup, in either spelling:
/// - ChatKit: `<Chart data={[…]} series={[{ type, dataKey, label, color, stack }]} xAxis="date" />`
/// - Export dialect: `<chart content={{ chartType, data, series: [{ dataKey, label, valueSuffix }],
///   xKey, meta: { title, description, footer }, yAxisMin, yAxisMax, xAxisLabel }} />`
struct ChartSpec: Hashable {
    enum Kind: String, Hashable { case bar, line, area }

    struct Series: Hashable {
        var key: String
        var label: String
        var kind: Kind
        /// The `color` value as written; the theme resolves it.
        var color: MarkupLiteral?
        var stack: String?
        var suffix: String?
        /// ChatKit's `curveType` for lines and areas; monotone when not given.
        var curve: String = "monotone"
    }

    struct Row: Hashable {
        var x: String
        var values: [String: Double]
    }

    var rows: [Row] = []
    var series: [Series] = []
    var title: String?
    var description: String?
    var footer: String?
    var xLabel: String?
    var yMin: Double?
    var yMax: Double?
    var showLegend = true
    var showYAxis = true
    /// `xAxis: { hide: true }` leaves out the x labels.
    var showXAxis = true
    /// `xAxis: { labels: { value: label } }` renames x values on the axis.
    var xLabels: [String: String] = [:]
    /// Recharts' `barGap` (between the bars of one x) and `barCategoryGap` (on each side of a
    /// group), as points or `"N%"` of the band.
    var barGap: Dimension?
    var barCategoryGap: Dimension?
    var height = 220.0
    /// `sparkline`: one line without axes, see `LayoutEngine.sparkline`.
    var isSparkline = false

    init?(_ w: Widget) {
        let content = w["content"].flatMap { $0.isObject ? $0 : nil }
        func attr(_ key: String) -> MarkupLiteral? { content?[key] ?? w[key] }

        let defaultKind = Kind(rawValue: attr("chartType")?.string ?? attr("type")?.string ?? "bar") ?? .bar
        let xKey = attr("xKey")?.string ?? attr("xAxis")?["dataKey"]?.string ?? attr("xAxis")?.string
        guard let data = attr("data")?.array, let list = attr("series")?.array, let xKey else { return nil }
        for item in list {
            guard let key = item["dataKey"]?.string ?? item["key"]?.string else { continue }
            series.append(Series(key: key, label: item["label"]?.string ?? item["name"]?.string ?? key,
                                 kind: Kind(rawValue: item["type"]?.string ?? "") ?? defaultKind,
                                 color: item["color"], stack: item["stack"]?.string ?? item["stackId"]?.string,
                                 suffix: item["valueSuffix"]?.string, curve: item["curveType"]?.string ?? attr("curveType")?.string ?? "monotone"))
        }
        for item in data {
            guard let x = item[xKey]?.string else { continue }
            var values: [String: Double] = [:]
            for s in series { if let v = item[s.key]?.number, v.isFinite { values[s.key] = v } }
            rows.append(Row(x: x, values: values))
        }
        guard !rows.isEmpty, !series.isEmpty else { return nil }

        let meta = content?["meta"]
        title = meta?["title"]?.string ?? attr("title")?.string
        description = meta?["description"]?.string
        footer = meta?["footer"]?.string
        xLabel = attr("xAxisLabel")?.string ?? attr("xAxis")?["label"]?.string
        let domain = attr("yAxis")?["domain"]?.array
        yMin = attr("yAxisMin")?.number ?? domain?.first?.number
        yMax = attr("yAxisMax")?.number ?? (domain?.count == 2 ? domain?[1].number : nil)
        showLegend = attr("showLegend")?.bool ?? (series.count > 1)
        showYAxis = attr("showYAxis")?.bool ?? (attr("yAxis")?.bool ?? true)
        isSparkline = attr("sparkline")?.bool ?? false
        if let h = Dimension(attr("height"))?.resolve(nil) { height = max(isSparkline ? 32 : 80, min(h, 600)) }
        if let xAxis = attr("xAxis"), xAxis.isObject {
            showXAxis = !(xAxis["hide"]?.bool ?? false)
            if case .object(let members)? = xAxis["labels"] {
                for member in members { if let label = member.value.string { xLabels[member.key] = label } }
            }
        }
        barGap = Dimension(attr("barGap"))
        barCategoryGap = Dimension(attr("barCategoryGap"))
    }

    /// The bar slots at one x: each unstacked bar series, and one slot per stack id.
    var barSlots: [String] {
        var slots: [String] = []
        for s in series where s.kind == .bar {
            let slot = s.stack.map { "stack:" + $0 } ?? "series:" + s.key
            if !slots.contains(slot) { slots.append(slot) }
        }
        return slots
    }

    /// The smallest and largest value the chart must show, with stacks summed.
    var valueRange: (Double, Double) {
        var low = 0.0, high = 0.0
        for row in rows {
            var positive: [String: Double] = [:], negative: [String: Double] = [:]
            for s in series {
                guard let v = row.values[s.key] else { continue }
                if let stack = s.stack.map({ "\(s.kind == .bar ? "bar" : "line"):\($0)" }) {
                    if v >= 0 { positive[stack, default: 0] += v } else { negative[stack, default: 0] += v }
                    high = max(high, positive[stack] ?? 0)
                    low = min(low, negative[stack] ?? 0)
                } else {
                    high = max(high, v)
                    low = min(low, v)
                }
            }
        }
        if series.allSatisfy({ $0.kind != .bar }) {
            // Lines and areas need not start at zero, but Swift Charts and Recharts include it by default.
            low = min(low, 0)
        }
        return (low, high)
    }

    /// The lower and upper value of each line or area point, with series of one `stack` drawn on
    /// top of each other in order (as Recharts does).
    func stackedValues() -> [[(low: Double, high: Double)?]] {
        var result: [[(low: Double, high: Double)?]] = series.map { _ in [] }
        for row in rows {
            var positive: [String: Double] = [:], negative: [String: Double] = [:]
            for (si, s) in series.enumerated() {
                guard s.kind != .bar, let v = row.values[s.key] else { result[si].append(nil); continue }
                guard let stack = s.stack else { result[si].append((0, v)); continue }
                let base = v >= 0 ? positive[stack, default: 0] : negative[stack, default: 0]
                if v >= 0 { positive[stack] = base + v } else { negative[stack] = base + v }
                result[si].append((base, base + v))
            }
        }
        return result
    }

    /// The value suffix shared by all series, used on the y axis.
    var sharedSuffix: String? {
        let suffixes = Set(series.map { $0.suffix ?? "" })
        guard suffixes.count == 1, let only = suffixes.first, !only.isEmpty else { return nil }
        return only
    }
}

/// Nice tick values for a linear axis, in the manner of d3's `ticks`.
public enum Ticks {
    /// The tick step for `count` ticks over `low`…`high`: 1, 2 or 5 times a power of ten.
    public static func step(_ low: Double, _ high: Double, count: Int) -> Double {
        let raw = (high - low) / Double(max(1, count))
        guard raw > 0, raw.isFinite else { return 1 }
        let power = pow(10, floor(log10(raw)))
        let error = raw / power
        let factor: Double = error >= 7.07 ? 10 : error >= 3.16 ? 5 : error >= 1.41 ? 2 : 1
        return factor * power
    }

    /// The domain widened to whole steps, and the ticks inside it.
    public static func nice(_ low: Double, _ high: Double, count: Int = 5) -> (low: Double, high: Double, ticks: [Double], step: Double) {
        var low = low, high = high
        if high <= low { high = low + 1 }
        let step = step(low, high, count: count)
        low = floor(low / step) * step
        high = ceil(high / step) * step
        return (low, high, values(low, high, step), step)
    }

    /// The multiples of `step` from `low` to `high`, at most 50.
    public static func values(_ low: Double, _ high: Double, _ step: Double) -> [Double] {
        var ticks: [Double] = []
        var i = ceil(low / step - 1e-9)
        while i * step <= high + step * 1e-9, ticks.count < 50 {
            let v = (i * step * 1e9).rounded() / 1e9
            ticks.append(v == 0 ? 0 : v)
            i += 1
        }
        return ticks
    }

    /// A tick label: digits to the step's precision, thousands grouped with commas.
    public static func format(_ value: Double, step: Double) -> String {
        let decimals = step >= 1 ? 0 : min(6, Int(ceil(-log10(step) - 1e-9)))
        let negative = value < 0
        let scaled = (abs(value) * pow(10, Double(decimals))).rounded()
        let whole = Int(scaled / pow(10, Double(decimals)))
        var digits = String(whole)
        var grouped = ""
        while digits.count > 3 {
            grouped = "," + digits.suffix(3) + grouped
            digits = String(digits.dropLast(3))
        }
        grouped = digits + grouped
        if decimals > 0 {
            let fraction = Int(scaled) - whole * Int(pow(10, Double(decimals)))
            var text = String(fraction)
            while text.count < decimals { text = "0" + text }
            grouped += "." + text
        }
        return (negative && scaled > 0 ? "\u{2212}" : "") + grouped
    }
}

extension LayoutEngine {
    struct ChartMetrics {
        static let titleFont = FontSpec(size: 14, weight: .semibold)
        static let smallFont = FontSpec(size: 12)
        static let axisFont = FontSpec(size: 11)
    }

    /// Lays out the chart at `width`; returns its height and, from `origin`, its drawing.
    func chart(_ w: Widget, width: Double, origin: Point) -> (height: Double, items: [SceneItem]) {
        guard let spec = ChartSpec(w) else { return (0, []) }
        var items: [SceneItem] = []
        var y = origin.y

        func paragraph(_ text: String?, font: FontSpec, lineHeight: Double, color: RGBA) {
            guard let text, !text.isEmpty else { return }
            let block = LineBreaker(measurer: measurer, baseFont: font).layout(InlineMarkdown.parse(text), width: width, maxLines: nil, lineHeight: lineHeight)
            for line in block.lines {
                let baseline = y + baselineOffset(lineHeight: lineHeight, font: font)
                for f in line.fragments where !f.text.isEmpty {
                    items.append(.text(SceneText(text: f.text, origin: Point(x: (origin.x + f.x).rounded(toPlaces: 2), y: baseline),
                                                 font: f.font, color: color, width: f.width)))
                }
                y += lineHeight
            }
        }

        paragraph(spec.title, font: ChartMetrics.titleFont, lineHeight: 20, color: theme.prose)
        paragraph(spec.description, font: ChartMetrics.smallFont, lineHeight: 16, color: theme.secondary)
        if spec.title != nil || spec.description != nil { y += 8 }

        let area = Rect(x: origin.x, y: y, width: width, height: spec.height)
        items += spec.isSparkline ? sparkline(spec, in: area) : plot(spec, w, in: area)
        y += spec.height

        if spec.showLegend {
            y += 8
            let legend = self.legend(spec, width: width, origin: Point(x: origin.x, y: y))
            items += legend.items
            y += legend.height
        }
        if spec.footer != nil {
            y += 8
            paragraph(spec.footer, font: ChartMetrics.smallFont, lineHeight: 16, color: theme.secondary)
        }
        return (y - origin.y, items)
    }

    func seriesColor(_ spec: ChartSpec, _ index: Int) -> RGBA {
        let names = WidgetTheme.chartNames
        if let name = spec.series[index].color?.string, let i = names.firstIndex(of: name) { return theme.chart[i] }
        if let color = theme.color(spec.series[index].color) { return color }
        if !theme.seriesColors.isEmpty { return theme.seriesColors[index % theme.seriesColors.count] }
        let order = theme.seriesOrder.compactMap { names.firstIndex(of: $0) }.filter(theme.chart.indices.contains)
        return order.isEmpty ? theme.chart[index % theme.chart.count] : theme.chart[order[index % order.count]]
    }

    /// The gradient or pattern of a series, if its color has one.
    func seriesFill(_ spec: ChartSpec, _ index: Int) -> SceneFill? {
        guard !theme.seriesFills.isEmpty else { return nil }
        let color = seriesColor(spec, index)
        guard let place = theme.seriesColors.firstIndex(of: color), place < theme.seriesFills.count,
              let fill = theme.seriesFills[place], fill.isDrawable else { return nil }
        return fill
    }

    /// `path` in the color of a series, with its own fill or the theme's gradient.
    func mark(_ path: ScenePath, color: RGBA, fill: SceneFill? = nil, opacity: Double = 1) -> SceneItem {
        // A see-through pattern would be too weak to tell apart at the opacity of a plain area.
        if let fill { return .filled(path, opacity < 1 ? fill.opacity(0.5) : fill) }
        guard theme.markGradient > 0 else { return .path(path, fill: opacity < 1 ? color.opacity(opacity) : color, stroke: nil) }
        // A see-through area gets lighter on its paper by fading, a bar by moving towards white.
        guard opacity == 1 else { return .shaded(path, top: color.opacity(opacity), bottom: color.opacity(opacity * theme.markGradient)) }
        return .shaded(path, top: color.mixed(with: .white, theme.markGradient), bottom: color)
    }

    func plot(_ spec: ChartSpec, _ w: Widget, in rect: Rect) -> [SceneItem] {
        var items: [SceneItem] = []
        let (dataLow, dataHigh) = spec.valueRange
        var axis = Ticks.nice(spec.yMin ?? dataLow, spec.yMax ?? dataHigh)
        if let yMin = spec.yMin { axis.low = yMin }
        if let yMax = spec.yMax { axis.high = yMax }
        if axis.high <= axis.low { axis.high = axis.low + 1 }
        axis.ticks = axis.ticks.filter { $0 >= axis.low - 1e-9 && $0 <= axis.high + 1e-9 }

        let suffix = spec.sharedSuffix ?? ""
        let labels = axis.ticks.map { Ticks.format($0, step: axis.step) + suffix }
        let labelWidth = spec.showYAxis ? (labels.map { measurer.width(of: $0, font: ChartMetrics.axisFont) }.max() ?? 0) + 8 : 0
        let xLabelHeight = spec.xLabel == nil ? 0.0 : 18
        let tickHeight = spec.showXAxis ? 22.0 : 6
        let plot = Rect(x: rect.x + labelWidth, y: rect.y + 6, width: max(1, rect.width - labelWidth),
                        height: max(1, rect.height - 6 - tickHeight - xLabelHeight))
        func yPos(_ v: Double) -> Double {
            (plot.maxY - (v - axis.low) / (axis.high - axis.low) * plot.height).rounded(toPlaces: 2)
        }

        // Grid lines and y labels.
        for (tick, label) in zip(axis.ticks, labels) {
            let y = yPos(tick)
            let color = tick == 0 ? theme.border : theme.borderSubtle
            items.append(segment(from: Point(x: plot.x, y: y), to: Point(x: plot.maxX, y: y), color: color, width: 1))
            if spec.showYAxis {
                let width = measurer.width(of: label, font: ChartMetrics.axisFont)
                items.append(.text(SceneText(text: label, origin: Point(x: (plot.x - 8 - width).rounded(toPlaces: 2), y: (y + 4).rounded(toPlaces: 2)),
                                             font: ChartMetrics.axisFont, color: theme.tertiary, width: width)))
            }
        }

        // X labels, thinned so that they do not collide.
        let band = plot.width / Double(spec.rows.count)
        let xTexts = spec.rows.map { spec.xLabels[$0.x] ?? $0.x }
        if spec.showXAxis {
            let widest = xTexts.map { measurer.width(of: $0, font: ChartMetrics.axisFont) }.max() ?? 0
            let every = max(1, Int(ceil((widest + 8) / max(band, 1))))
            if every > 1 { note(.truncated, "x labels are thinned to every \(every)th so they do not overlap", w) }
            for (i, text) in xTexts.enumerated() where i % every == 0 {
                let width = measurer.width(of: text, font: ChartMetrics.axisFont)
                var x = plot.x + band * (Double(i) + 0.5) - width / 2
                x = min(max(x, rect.x), rect.maxX - width)
                items.append(.text(SceneText(text: text, origin: Point(x: x.rounded(toPlaces: 2), y: (plot.maxY + 16).rounded(toPlaces: 2)),
                                             font: ChartMetrics.axisFont, color: theme.tertiary, width: width)))
            }
        }
        if let xLabel = spec.xLabel {
            let width = measurer.width(of: xLabel, font: ChartMetrics.smallFont)
            items.append(.text(SceneText(text: xLabel, origin: Point(x: (plot.x + (plot.width - width) / 2).rounded(toPlaces: 2), y: (plot.maxY + 36).rounded(toPlaces: 2)),
                                         font: ChartMetrics.smallFont, color: theme.secondary, width: width)))
        }

        // Bars.
        let slots = spec.barSlots
        if !slots.isEmpty {
            let n = Double(slots.count)
            let side = spec.barCategoryGap?.resolve(band) ?? band * 0.14
            let group = max(1, band - 2 * min(side, band * 0.45))
            let slotWidth = group / n
            var barWidth = max(1, slotWidth - (slots.count > 1 ? 2 : 0))
            var pitch = slotWidth
            if let gap = spec.barGap?.resolve(band), slots.count > 1 {
                barWidth = max(1, (group - gap * (n - 1)) / n)
                pitch = barWidth + gap
            }
            for (i, row) in spec.rows.enumerated() {
                var positive: [String: Double] = [:], negative: [String: Double] = [:]
                for (si, s) in spec.series.enumerated() where s.kind == .bar {
                    guard let v = row.values[s.key] else { continue }
                    let slot = slots.firstIndex(of: s.stack.map { "stack:" + $0 } ?? "series:" + s.key) ?? 0
                    let x = plot.x + band * Double(i) + (band - group) / 2 + pitch * Double(slot) + (pitch - barWidth) / 2
                    var base = 0.0
                    if let stack = s.stack {
                        base = v >= 0 ? positive[stack, default: 0] : negative[stack, default: 0]
                        if v >= 0 { positive[stack] = base + v } else { negative[stack] = base + v }
                    }
                    let clampedBase = min(max(base, axis.low), axis.high)
                    let clampedTop = min(max(base + v, axis.low), axis.high)
                    let y0 = yPos(clampedBase), y1 = yPos(clampedTop)
                    let top = min(y0, y1), height = abs(y0 - y1)
                    guard height > 0 else { continue }
                    var bar = Rect(x: x.rounded(toPlaces: 2), y: top, width: barWidth.rounded(toPlaces: 2), height: height)
                    let shape: ScenePath
                    if theme.markGap > 0 {
                        // The gap comes off the end near the axis, so the far end stays on its value.
                        if base != 0, height > theme.markGap + 1 {
                            bar.height = (height - theme.markGap).rounded(toPlaces: 2)
                            if v < 0 { bar.y = (top + theme.markGap).rounded(toPlaces: 2) }
                        }
                        shape = .roundedRect(bar, radius: min(theme.markRadius, bar.width / 4, bar.height / 2))
                    } else {
                        shape = .roundedBar(bar, radius: s.stack == nil ? min(theme.markRadius, barWidth / 2, height) : 0, up: v >= 0)
                    }
                    items.append(mark(shape, color: seriesColor(spec, si), fill: seriesFill(spec, si)))
                }
            }
        }

        // Areas under, then lines on top.
        let stacked = spec.stackedValues()
        for pass in [ChartSpec.Kind.area, .line] {
            for (si, s) in spec.series.enumerated() where s.kind == pass {
                func clamp(_ v: Double) -> Double { yPos(min(max(v, axis.low), axis.high)) }
                var points: [Point] = [], lows: [Point] = []
                for (i, value) in stacked[si].enumerated() {
                    guard let value else { continue }
                    let x = (plot.x + band * (Double(i) + 0.5)).rounded(toPlaces: 2)
                    points.append(Point(x: x, y: clamp(value.high)))
                    lows.append(Point(x: x, y: clamp(value.low)))
                }
                guard !points.isEmpty else { continue }
                let color = seriesColor(spec, si)
                let curve = ScenePath.curve(points, type: s.curve)
                if pass == .area, points.count > 1 {
                    var fill = curve
                    if s.stack != nil {
                        // The band between this series and the one below it.
                        let lower = ScenePath.curve(lows.reversed(), type: s.curve)
                        if case .move(let start)? = lower.commands.first { fill.commands.append(.line(start)) }
                        fill.commands += lower.commands.dropFirst()
                    } else if let first = points.first, let last = points.last {
                        let base = clamp(0)
                        fill.commands += [.line(Point(x: last.x, y: base)), .line(Point(x: first.x, y: base))]
                    }
                    fill.commands.append(.close)
                    items.append(mark(fill, color: color, fill: seriesFill(spec, si), opacity: 0.25))
                }
                if points.count > 1 {
                    items.append(.path(curve, fill: nil, stroke: Stroke(color: color, width: 2, cap: .round, roundJoin: true)))
                }
                if pass == .line {
                    for p in points { items.append(.path(.circle(center: p, radius: 3), fill: color, stroke: nil)) }
                }
            }
        }
        return items
    }

    func legend(_ spec: ChartSpec, width: Double, origin: Point) -> (height: Double, items: [SceneItem]) {
        var items: [SceneItem] = []
        var x = origin.x, y = origin.y
        let lineHeight = 16.0
        for (i, s) in spec.series.enumerated() {
            let textWidth = measurer.width(of: s.label, font: ChartMetrics.smallFont)
            let itemWidth = 8 + 6 + textWidth
            if x > origin.x, x + itemWidth > origin.x + width + 0.001 {
                x = origin.x
                y += lineHeight + 4
            }
            let swatch = Rect(x: x, y: y + (lineHeight - 8) / 2, width: 8, height: 8)
            let dot = ScenePath.roundedRect(swatch, radius: s.kind == .bar ? 2 : 4)
            items.append(s.kind == .line ? .path(dot, fill: seriesColor(spec, i), stroke: nil)
                : seriesFill(spec, i).map { .filled(dot, $0) } ?? .path(dot, fill: seriesColor(spec, i), stroke: nil))
            items += label([InlineRun(s.label)], font: ChartMetrics.smallFont, color: theme.secondary,
                           in: Rect(x: x + 14, y: y, width: textWidth, height: lineHeight))
            x += itemWidth + 16
        }
        return (y + lineHeight - origin.y, items)
    }
}

extension ScenePath {
    /// A bar with its two corners away from the baseline rounded.
    static func roundedBar(_ rect: Rect, radius r: Double, up: Bool) -> ScenePath {
        let r = min(max(0, r), rect.width / 2, rect.height)
        guard r > 0 else { return .roundedRect(rect, radius: 0) }
        let k = 0.5522847498 * r
        let (x0, y0, x1, y1) = (rect.x, rect.y, rect.maxX, rect.maxY)
        if up {
            return ScenePath([
                .move(Point(x: x0, y: y1)), .line(Point(x: x0, y: y0 + r)),
                .curve(Point(x: x0, y: y0 + r - k), Point(x: x0 + r - k, y: y0), Point(x: x0 + r, y: y0)),
                .line(Point(x: x1 - r, y: y0)),
                .curve(Point(x: x1 - r + k, y: y0), Point(x: x1, y: y0 + r - k), Point(x: x1, y: y0 + r)),
                .line(Point(x: x1, y: y1)), .close,
            ])
        }
        return ScenePath([
            .move(Point(x: x0, y: y0)), .line(Point(x: x1, y: y0)), .line(Point(x: x1, y: y1 - r)),
            .curve(Point(x: x1, y: y1 - r + k), Point(x: x1 - r + k, y: y1), Point(x: x1 - r, y: y1)),
            .line(Point(x: x0 + r, y: y1)),
            .curve(Point(x: x0 + r - k, y: y1), Point(x: x0, y: y1 - r + k), Point(x: x0, y: y1 - r)),
            .close,
        ])
    }

    /// A circle from four cubic curves.
    static func circle(center c: Point, radius r: Double) -> ScenePath {
        .roundedRect(Rect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), radius: r)
    }

    /// A line through `points` in one of ChatKit's curve types, which are d3's: `linear`, `natural`,
    /// `step`, `stepBefore`, `stepAfter`, `basis`, `basisOpen`, `bumpX`, `bumpY`, and `monotone`
    /// (also for `monotoneX` and `monotoneY`). Closed types draw their open form; unknown names
    /// are monotone.
    public static func curve(_ points: [Point], type: String) -> ScenePath {
        guard let first = points.first else { return ScenePath() }
        func r(_ v: Double) -> Double { v.rounded(toPlaces: 2) }
        func pt(_ x: Double, _ y: Double) -> Point { Point(x: r(x), y: r(y)) }
        var commands: [Command] = [.move(first)]
        switch type {
        case "linear", "linearClosed":
            commands += points.dropFirst().map { .line($0) }
        case "step", "stepBefore", "stepAfter":
            let t = type == "stepBefore" ? 0.0 : type == "stepAfter" ? 1 : 0.5
            for (p0, p1) in zip(points, points.dropFirst()) {
                if t <= 0 {
                    commands += [.line(pt(p0.x, p1.y)), .line(p1)]
                } else {
                    let x = p0.x * (1 - t) + p1.x * t
                    commands += [.line(pt(x, p0.y)), .line(pt(x, p1.y))]
                }
            }
            if t > 0, t < 1, let last = points.last, points.count > 1 { commands.append(.line(last)) }
        case "bump", "bumpX", "bumpY":
            for (p0, p1) in zip(points, points.dropFirst()) {
                if type == "bumpY" {
                    let y = (p0.y + p1.y) / 2
                    commands.append(.curve(pt(p0.x, y), pt(p1.x, y), p1))
                } else {
                    let x = (p0.x + p1.x) / 2
                    commands.append(.curve(pt(x, p0.y), pt(x, p1.y), p1))
                }
            }
        case "natural":
            guard points.count > 2 else { return curve(points, type: "linear") }
            let (ax, bx) = naturalControls(points.map(\.x)), (ay, by) = naturalControls(points.map(\.y))
            for i in 0..<(points.count - 1) {
                commands.append(.curve(pt(ax[i], ay[i]), pt(bx[i], by[i]), points[i + 1]))
            }
        case "basis", "basisClosed", "basisOpen":
            // d3's uniform cubic B-spline; `basis` is clamped to the first and last point.
            guard points.count > 2 else { return curve(points, type: "linear") }
            func segment(_ p0: Point, _ p1: Point, _ p: Point) -> Command {
                .curve(pt((2 * p0.x + p1.x) / 3, (2 * p0.y + p1.y) / 3), pt((p0.x + 2 * p1.x) / 3, (p0.y + 2 * p1.y) / 3),
                       pt((p0.x + 4 * p1.x + p.x) / 6, (p0.y + 4 * p1.y + p.y) / 6))
            }
            if type == "basisOpen" {
                let (a, b, c) = (points[0], points[1], points[2])
                commands = [.move(pt((a.x + 4 * b.x + c.x) / 6, (a.y + 4 * b.y + c.y) / 6))]
                for i in 3..<points.count { commands.append(segment(points[i - 2], points[i - 1], points[i])) }
            } else {
                let (a, b) = (points[0], points[1])
                commands.append(.line(pt((5 * a.x + b.x) / 6, (5 * a.y + b.y) / 6)))
                for i in 2..<points.count { commands.append(segment(points[i - 2], points[i - 1], points[i])) }
                let (p0, p1) = (points[points.count - 2], points[points.count - 1])
                commands.append(segment(p0, p1, p1))
                commands.append(.line(p1))
            }
        default:
            return monotone(points)
        }
        return ScenePath(commands)
    }

    /// The two control points of each segment of a natural cubic spline through `x` (d3's `curveNatural`).
    static func naturalControls(_ x: [Double]) -> ([Double], [Double]) {
        let n = x.count - 1
        var a = [Double](repeating: 0, count: n), b = [Double](repeating: 0, count: n), r = [Double](repeating: 0, count: n)
        a[0] = 0; b[0] = 2; r[0] = x[0] + 2 * x[1]
        if n > 1 { for i in 1..<(n - 1) { a[i] = 1; b[i] = 4; r[i] = 4 * x[i] + 2 * x[i + 1] } }
        a[n - 1] = 2; b[n - 1] = 7; r[n - 1] = 8 * x[n - 1] + x[n]
        for i in 1..<n { let m = a[i] / b[i - 1]; b[i] -= m; r[i] -= m * r[i - 1] }
        a[n - 1] = r[n - 1] / b[n - 1]
        if n > 1 { for i in stride(from: n - 2, through: 0, by: -1) { a[i] = (r[i] - a[i + 1]) / b[i] } }
        b[n - 1] = (x[n] + a[n - 1]) / 2
        for i in 0..<(n - 1) { b[i] = 2 * x[i + 1] - a[i + 1] }
        return (a, b)
    }

    /// A curve through `points` that never overshoots in y (monotone cubic interpolation along x,
    /// as d3's `curveMonotoneX` and Swift Charts' `.monotone`).
    static func monotone(_ points: [Point]) -> ScenePath {
        guard let first = points.first else { return ScenePath() }
        guard points.count > 2 else { return ScenePath([.move(first)] + points.dropFirst().map { .line($0) }) }
        let n = points.count
        var slopes = [Double](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            let dx = points[i + 1].x - points[i].x
            slopes[i] = dx == 0 ? 0 : (points[i + 1].y - points[i].y) / dx
        }
        var tangents = [Double](repeating: 0, count: n)
        tangents[0] = slopes[0]
        tangents[n - 1] = slopes[n - 2]
        for i in 1..<(n - 1) {
            let a = slopes[i - 1], b = slopes[i]
            tangents[i] = a * b <= 0 ? 0 : 3 * (a + b) / ((2 * b + a) / a + (2 * a + b) / b)
        }
        func r(_ v: Double) -> Double { v.rounded(toPlaces: 2) }
        var commands: [Command] = [.move(first)]
        for i in 0..<(n - 1) {
            let p0 = points[i], p1 = points[i + 1]
            let h = (p1.x - p0.x) / 3
            commands.append(.curve(Point(x: r(p0.x + h), y: r(p0.y + h * tangents[i])),
                                   Point(x: r(p1.x - h), y: r(p1.y - h * tangents[i + 1])), p1))
        }
        return ScenePath(commands)
    }
}
