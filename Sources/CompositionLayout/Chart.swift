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
    var height = 220.0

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
                                 suffix: item["valueSuffix"]?.string))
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
        if let h = Dimension(attr("height"))?.resolve(nil) { height = max(80, min(h, 600)) }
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
                if s.kind == .bar, let stack = s.stack {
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

    /// The value suffix shared by all series, used on the y axis.
    var sharedSuffix: String? {
        let suffixes = Set(series.map { $0.suffix ?? "" })
        guard suffixes.count == 1, let only = suffixes.first, !only.isEmpty else { return nil }
        return only
    }
}

/// Nice tick values for a linear axis, in the manner of d3's `ticks`.
public enum Ticks {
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

        items += plot(spec, w, in: Rect(x: origin.x, y: y, width: width, height: spec.height))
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
        let names = ["blue", "purple", "orange", "green", "red", "yellow", "pink"]
        if let name = spec.series[index].color?.string, let i = names.firstIndex(of: name) { return theme.chart[i] }
        return theme.color(spec.series[index].color) ?? theme.chart[index % theme.chart.count]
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
        let plot = Rect(x: rect.x + labelWidth, y: rect.y + 6, width: max(1, rect.width - labelWidth),
                        height: max(1, rect.height - 6 - 22 - xLabelHeight))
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
        let widest = spec.rows.map { measurer.width(of: $0.x, font: ChartMetrics.axisFont) }.max() ?? 0
        let every = max(1, Int(ceil((widest + 8) / max(band, 1))))
        if every > 1 { note(.truncated, "x labels are thinned to every \(every)th so they do not overlap", w) }
        for (i, row) in spec.rows.enumerated() where i % every == 0 {
            let width = measurer.width(of: row.x, font: ChartMetrics.axisFont)
            var x = plot.x + band * (Double(i) + 0.5) - width / 2
            x = min(max(x, rect.x), rect.maxX - width)
            items.append(.text(SceneText(text: row.x, origin: Point(x: x.rounded(toPlaces: 2), y: (plot.maxY + 16).rounded(toPlaces: 2)),
                                         font: ChartMetrics.axisFont, color: theme.tertiary, width: width)))
        }
        if let xLabel = spec.xLabel {
            let width = measurer.width(of: xLabel, font: ChartMetrics.smallFont)
            items.append(.text(SceneText(text: xLabel, origin: Point(x: (plot.x + (plot.width - width) / 2).rounded(toPlaces: 2), y: (plot.maxY + 36).rounded(toPlaces: 2)),
                                         font: ChartMetrics.smallFont, color: theme.secondary, width: width)))
        }

        // Bars.
        let slots = spec.barSlots
        if !slots.isEmpty {
            let group = band * 0.72
            let slotWidth = group / Double(slots.count)
            let barWidth = max(1, slotWidth - (slots.count > 1 ? 2 : 0))
            for (i, row) in spec.rows.enumerated() {
                var positive: [String: Double] = [:], negative: [String: Double] = [:]
                for (si, s) in spec.series.enumerated() where s.kind == .bar {
                    guard let v = row.values[s.key] else { continue }
                    let slot = slots.firstIndex(of: s.stack.map { "stack:" + $0 } ?? "series:" + s.key) ?? 0
                    let x = plot.x + band * Double(i) + (band - group) / 2 + slotWidth * Double(slot) + (slotWidth - barWidth) / 2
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
                    let bar = Rect(x: x.rounded(toPlaces: 2), y: top, width: barWidth.rounded(toPlaces: 2), height: height)
                    let radius = s.stack == nil ? min(4, barWidth / 2, height) : 0
                    items.append(.path(.roundedBar(bar, radius: radius, up: v >= 0), fill: seriesColor(spec, si), stroke: nil))
                }
            }
        }

        // Areas under, then lines on top.
        for pass in [ChartSpec.Kind.area, .line] {
            for (si, s) in spec.series.enumerated() where s.kind == pass {
                let points: [Point] = spec.rows.enumerated().compactMap { i, row in
                    row.values[s.key].map { Point(x: (plot.x + band * (Double(i) + 0.5)).rounded(toPlaces: 2), y: yPos(min(max($0, axis.low), axis.high))) }
                }
                guard !points.isEmpty else { continue }
                let color = seriesColor(spec, si)
                let curve = ScenePath.monotone(points)
                if pass == .area, let first = points.first, let last = points.last {
                    let base = yPos(min(max(0, axis.low), axis.high))
                    var fill = curve
                    fill.commands += [.line(Point(x: last.x, y: base)), .line(Point(x: first.x, y: base)), .close]
                    items.append(.path(fill, fill: color.opacity(0.25), stroke: nil))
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
            items.append(.path(.roundedRect(swatch, radius: s.kind == .bar ? 2 : 4), fill: seriesColor(spec, i), stroke: nil))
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
