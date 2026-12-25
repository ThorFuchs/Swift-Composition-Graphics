// SPDX-License-Identifier: Apache-2.0

extension LayoutEngine {
    /// The plot of `<Chart sparkline />`: the first line or area from edge to edge without a grid, with a dot on its
    /// last value and labels only for the first and the last one. A hairline marks zero when it lies inside the range.
    func sparkline(_ spec: ChartSpec, in rect: Rect) -> [SceneItem] {
        guard let series = spec.series.first else { return [] }
        let known = spec.rows.enumerated().compactMap { i, row in row.values[series.key].map { (index: i, value: $0) } }
        guard let first = known.first, let last = known.last else { return [] }
        var low = spec.yMin ?? known.map(\.value).min() ?? 0, high = spec.yMax ?? known.map(\.value).max() ?? 1
        // Equal values stand in the middle.
        if high <= low { (low, high) = (low - 1, low + 1) }
        let dot = 4.0, labels = spec.showXAxis ? 18.0 : 0
        let plot = Rect(x: rect.x + 1, y: rect.y + dot, width: max(1, rect.width - 1 - dot), height: max(1, rect.height - 2 * dot - labels))
        func y(_ v: Double) -> Double { (plot.maxY - (min(max(v, low), high) - low) / (high - low) * plot.height).rounded(toPlaces: 2) }
        let step = plot.width / Double(max(1, spec.rows.count - 1))
        func point(_ p: (index: Int, value: Double)) -> Point { Point(x: (plot.x + step * Double(p.index)).rounded(toPlaces: 2), y: y(p.value)) }

        var items: [SceneItem] = []
        if low <= 0, high > 0 {
            items.append(segment(from: Point(x: rect.x, y: y(0)), to: Point(x: rect.maxX, y: y(0)), color: theme.border, width: 1))
        }
        let color = seriesColor(spec, 0)
        // A missing value leaves a gap.
        var runs: [[(index: Int, value: Double)]] = []
        for p in known {
            if let end = runs.last?.last, end.index == p.index - 1 { runs[runs.count - 1].append(p) } else { runs.append([p]) }
        }
        for run in runs {
            let points = run.map(point)
            guard points.count > 1 else {
                if run[0].index != last.index { items.append(.path(.circle(center: points[0], radius: 2), fill: color, stroke: nil)) }
                continue
            }
            let line = ScenePath.curve(points, type: series.curve)
            if series.kind == .area {
                var fill = line
                fill.commands += [.line(Point(x: points[points.count - 1].x, y: y(0))), .line(Point(x: points[0].x, y: y(0))), .close]
                items.append(mark(fill, color: color, opacity: 0.12))
            }
            items.append(.path(line, fill: nil, stroke: Stroke(color: color, width: 2, cap: .round, roundJoin: true)))
        }
        items.append(.path(.circle(center: point(last), radius: dot), fill: color, stroke: nil))
        if spec.showXAxis {
            let ends = spec.rows.count > 1 ? [(first.index, false), (last.index, true)] : [(first.index, false)]
            for (index, trailing) in ends {
                let text = spec.xLabels[spec.rows[index].x] ?? spec.rows[index].x, width = measurer.width(of: text, font: ChartMetrics.axisFont)
                items.append(.text(SceneText(text: text, origin: Point(x: (trailing ? rect.maxX - width : rect.x).rounded(toPlaces: 2), y: (rect.maxY - 3).rounded(toPlaces: 2)),
                                             font: ChartMetrics.axisFont, color: theme.tertiary, width: width)))
            }
        }
        return items
    }
}
