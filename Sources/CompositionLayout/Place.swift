// SPDX-License-Identifier: Apache-2.0

extension LayoutEngine {
    /// Places `w` in its margin box `frame` and returns its drawing.
    func place(_ w: Widget, in frame: Rect) -> [SceneItem] {
        let s = style(w)
        if isRigid(w), case let needed = minimumWidth(w), needed - frame.width > 0.5 {
            note(.overflow, "it needs \(Int(needed.rounded(.up))) pt but has \(Int(frame.width)) pt", w)
        }
        let box = frame.inset(by: s.margin)
        let content = box.inset(by: s.padding)
        var items: [SceneItem] = []
        let shape = ScenePath.roundedRect(box, radius: s.radius)
        if let fill = s.background { items.append(.path(shape, fill: fill, stroke: nil)) }

        var inner: [SceneItem] = []
        switch w.kind {
        case .stack(.vertical): inner = placeColumn(w, content)
        case .stack(.horizontal): inner = s.wrap ? placeWrapped(w, content) : placeRow(w, content)
        case .grid: inner = placeGrid(w, content)
        case .text(let role): inner = drawText(w, role: role, in: content)
        case .badge: inner = drawBadge(w, in: content)
        case .icon: inner = drawIcon(w.string("name") ?? "", color: theme.color(w["color"]) ?? theme.prose,
                                     in: content, size: theme.iconSize(w.string("size")))
        case .divider: inner = drawDivider(w, in: content)
        case .spacer: inner = []
        case .image: inner = drawImage(w, in: content)
        case .overlay: inner = placeOverlay(w, content)
        case .shape: inner = drawShape(w, in: content)
        case .button: inner = drawButton(w, in: content)
        case .checkbox: inner = drawCheckbox(w, in: content)
        case .field: inner = drawField(w, in: content)
        case .table: inner = placeTable(w, content)
        case .chart: inner = chart(w, width: content.width, origin: Point(x: content.x, y: content.y)).items
        case .radio(let selected): inner = drawRadio(selected, in: content)
        case .segmented: inner = drawSegmented(w, in: content)
        case .placeholder: inner = drawPlaceholder(w, in: content)
        }
        let clips = s.radius > 0 && (s.background != nil || s.border != nil) && isContainer(w)
        if clips || !inner.isEmpty {
            items.append(.group(inner, clip: clips ? shape : nil, source: w.path))
        }
        for (edge, stroke) in s.edges {
            let t = stroke.width
            let rule: Rect = switch edge {
            case .top: Rect(x: box.x, y: box.y, width: box.width, height: t)
            case .bottom: Rect(x: box.x, y: box.maxY - t, width: box.width, height: t)
            case .left: Rect(x: box.x, y: box.y, width: t, height: box.height)
            case .right: Rect(x: box.maxX - t, y: box.y, width: t, height: box.height)
            }
            items.append(.path(.roundedRect(rule, radius: 0), fill: stroke.color, stroke: nil))
        }
        if let border = s.border {
            let inset = border.width / 2
            let rect = Rect(x: box.x + inset, y: box.y + inset, width: max(0, box.width - border.width), height: max(0, box.height - border.width))
            items.append(.path(.roundedRect(rect, radius: max(0, s.radius - inset)), fill: nil, stroke: border))
        }
        return items
    }

    func isContainer(_ w: Widget) -> Bool {
        switch w.kind {
        case .stack, .grid: true
        default: false
        }
    }

    // MARK: Stacks

    func placeColumn(_ w: Widget, _ rect: Rect) -> [SceneItem] {
        let s = style(w)
        let gap = s.rowGap ?? s.gap
        let align = s.align ?? .stretch
        var heights: [Double] = []
        var widths: [Double] = []
        for child in w.children {
            let size = measure(child, rect.width)
            let cs = style(child)
            let stretch = (align == .stretch || child.kind == .divider) && cs.width == nil && !isRigid(child)
            var width = stretch ? rect.width : min(size.width, rect.width)
            if stretch, let maxWidth = cs.maxWidth?.resolve(rect.width - cs.margin.horizontal) {
                width = min(width, maxWidth + cs.margin.horizontal)
            }
            widths.append(width)
            heights.append(stretch ? measure(child, width).height : size.height)
        }
        let used = heights.reduce(0, +) + gapTotal(gap, w.children.count)
        var extra = rect.height - used
        if extra < -0.5 { note(.overflow, "the content needs \(Int(used)) pt of height but has \(Int(rect.height)) pt", w) }
        let flexTotal = w.children.map { style($0).flex }.reduce(0, +)
        var y = rect.y
        var spacing = gap
        if extra > 0.001 {
            if flexTotal > 0 {
                for (i, child) in w.children.enumerated() where style(child).flex > 0 {
                    heights[i] += extra * style(child).flex / flexTotal
                }
                extra = 0
            } else {
                (y, spacing) = distribute(s.justify, extra: extra, count: w.children.count, start: rect.y, gap: gap)
            }
        }
        var items: [SceneItem] = []
        for (i, child) in w.children.enumerated() {
            let x: Double = switch align {
            case .center: rect.x + (rect.width - widths[i]) / 2
            case .end: rect.maxX - widths[i]
            default: rect.x
            }
            items += place(child, in: Rect(x: x, y: y, width: widths[i], height: heights[i]))
            y += heights[i] + spacing
        }
        return items
    }

    func placeRow(_ w: Widget, _ rect: Rect) -> [SceneItem] {
        let s = style(w)
        let gap = s.columnGap ?? s.gap
        let widths = rowWidths(w, rect.width)
        let align = s.align ?? .center
        let used = widths.reduce(0, +) + gapTotal(gap, w.children.count)
        var x = rect.x
        var spacing = gap
        if rect.width - used > 0.001 {
            (x, spacing) = distribute(s.justify, extra: rect.width - used, count: w.children.count, start: rect.x, gap: gap)
        }
        let baselines = align == .baseline ? w.children.enumerated().map { firstBaseline($1, width: widths[$0]) } : []
        let maxBaseline = baselines.max() ?? 0
        var items: [SceneItem] = []
        for (i, child) in w.children.enumerated() {
            let natural = measure(child, widths[i]).height
            let stretch = (align == .stretch || child.kind == .divider) && style(child).height == nil && !isRigid(child)
            let height = stretch ? rect.height : min(natural, max(rect.height, natural))
            let y: Double = switch align {
            case .start, .stretch: rect.y
            case .end: rect.maxY - height
            case .baseline: rect.y + maxBaseline - baselines[i]
            case .center: rect.y + (rect.height - height) / 2
            }
            items += place(child, in: Rect(x: x, y: y, width: widths[i], height: height))
            x += widths[i] + spacing
        }
        return items
    }

    func placeWrapped(_ w: Widget, _ rect: Rect) -> [SceneItem] {
        let s = style(w)
        let layout = wrapLines(w, rect.width)
        let columnGap = s.columnGap ?? s.gap, rowGap = s.rowGap ?? s.gap
        var y = rect.y
        var items: [SceneItem] = []
        for line in layout.lines {
            let used = line.items.map(\.1).reduce(0, +) + gapTotal(columnGap, line.items.count)
            var (x, spacing) = (rect.x, columnGap)
            if rect.width - used > 0.001 {
                (x, spacing) = distribute(s.justify, extra: rect.width - used, count: line.items.count, start: rect.x, gap: columnGap)
            }
            if used - rect.width > 0.5 { note(.overflow, "the row needs \(Int(used.rounded(.up))) pt but has \(Int(rect.width)) pt", w) }
            for (child, width) in line.items {
                let height = measure(child, width).height
                let dy: Double = switch s.align ?? .center {
                case .start, .stretch, .baseline: 0
                case .end: line.height - height
                case .center: (line.height - height) / 2
                }
                items += place(child, in: Rect(x: x, y: y + dy, width: width, height: height))
                x += width + spacing
            }
            y += line.height + rowGap
        }
        return items
    }

    /// Start offset and spacing for `justify` when there is `extra` room.
    func distribute(_ justify: Justify?, extra: Double, count: Int, start: Double, gap: Double) -> (Double, Double) {
        switch justify {
        case .center?: (start + extra / 2, gap)
        case .end?: (start + extra, gap)
        case .between?: count > 1 ? (start, gap + extra / Double(count - 1)) : (start, gap)
        case .around?: count > 0 ? (start + extra / Double(count) / 2, gap + extra / Double(count)) : (start, gap)
        case .evenly?: (start + extra / Double(count + 1), gap + extra / Double(count + 1))
        default: (start, gap)
        }
    }

    func firstBaseline(_ w: Widget, width: Double) -> Double {
        let s = style(w)
        let top = s.margin.top + s.padding.top
        switch w.kind {
        case .text(let role):
            let (type, _, _) = typeStyle(w, role: role)
            let font = breaker(w).baseFont
            return top + baselineOffset(lineHeight: type.lineHeight, font: font)
        case .stack, .grid:
            guard let first = w.children.first else { return top }
            return top + firstBaseline(first, width: width)
        default:
            return measure(w, width).height * 0.75
        }
    }

    func baselineOffset(lineHeight: Double, font: FontSpec) -> Double {
        let ascent = measurer.ascent(font), descent = measurer.descent(font)
        return ((lineHeight - ascent - descent) / 2 + ascent).rounded(toPlaces: 2)
    }

    // MARK: Grid

    func placeGrid(_ w: Widget, _ rect: Rect) -> [SceneItem] {
        let layout = gridLayout(w, rect.width)
        var items: [SceneItem] = []
        var y = rect.y
        for row in layout.rows {
            for cell in row.cells {
                let x = rect.x + Double(cell.column) * (layout.columnWidth + layout.columnGap)
                let width = cellWidth(cell.span, layout.columnWidth, layout.columnGap)
                items += place(cell.widget, in: Rect(x: x, y: y, width: width, height: row.height))
            }
            y += row.height + layout.rowGap
        }
        return items
    }

    // MARK: Leaves

    func drawText(_ w: Widget, role: Widget.TextRole, in rect: Rect) -> [SceneItem] {
        let (type, _, color) = typeStyle(w, role: role)
        let block = textBlock(w, role: role, width: rect.width)
        if checksWords, breaker(w).minimumWidth(w.runs) > rect.width + 0.01 { breaksWord = true }
        var items: [SceneItem] = []
        if role == .code {
            items.append(.path(.roundedRect(rect, radius: 6), fill: theme.surfaceSecondary, stroke: nil))
        }
        let align = w.string("textAlign") ?? w.string("align")
        var y = rect.y
        for line in block.lines {
            let dx: Double = switch align {
            case "center": (rect.width - line.width) / 2
            case "end", "right": rect.width - line.width
            default: 0
            }
            let baseline = y + baselineOffset(lineHeight: type.lineHeight, font: block.font)
            for fragment in line.fragments where !fragment.text.isEmpty {
                var fragmentColor = color
                if fragment.run.link { fragmentColor = theme.info }
                if fragment.run.code { fragmentColor = theme.color(w["color"]) ?? theme.prose }
                let origin = Point(x: (rect.x + dx + fragment.x).rounded(toPlaces: 2), y: baseline)
                if fragment.run.code {
                    let pad = 2.0
                    let box = Rect(x: origin.x - pad, y: y + 2, width: fragment.width + 2 * pad, height: type.lineHeight - 4)
                    items.append(.path(.roundedRect(box, radius: 4), fill: theme.surfaceTertiary, stroke: nil))
                }
                items.append(.text(SceneText(text: fragment.text, origin: origin, font: fragment.font, color: fragmentColor, width: fragment.width)))
                let thickness = max(0.75, fragment.font.size / 16)
                if fragment.run.strike || w.isTrue("lineThrough") {
                    let ly = baseline - fragment.font.size * 0.3
                    items.append(segment(from: Point(x: origin.x, y: ly), to: Point(x: origin.x + fragment.width, y: ly), color: fragmentColor, width: thickness))
                }
                if fragment.run.link {
                    let ly = baseline + fragment.font.size * 0.12
                    items.append(segment(from: Point(x: origin.x, y: ly), to: Point(x: origin.x + fragment.width, y: ly), color: fragmentColor.opacity(0.5), width: thickness))
                }
            }
            y += type.lineHeight
        }
        return items
    }

    func segment(from a: Point, to b: Point, color: RGBA, width: Double) -> SceneItem {
        .path(ScenePath([.move(a), .line(b)]), fill: nil, stroke: Stroke(color: color, width: width))
    }

    /// Fill and foreground for badges and buttons from `color` and `variant`.
    func tint(_ w: Widget, defaultColor: RGBA, defaultVariant: String) -> (fill: RGBA?, stroke: RGBA?, text: RGBA) {
        let color = theme.color(w["color"]) ?? defaultColor
        switch w.string("variant") ?? defaultVariant {
        case "solid": return (color, nil, theme.contrastingText(on: color))
        case "outline": return (nil, color.opacity(0.55), color)
        case "ghost": return (nil, nil, color)
        default:
            // The fill is see-through, so the word has to be readable on every surface under it.
            return (color.opacity(theme.appearance == .light ? 0.12 : 0.2), nil, theme.readable(color))
        }
    }

    func drawBadge(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let m = badgeMetrics(w)
        let colors = tint(w, defaultColor: theme.secondary, defaultVariant: "soft")
        let pill = w["pill"]?.bool ?? true
        let box = Rect(x: rect.x, y: rect.y + (rect.height - m.height) / 2, width: rect.width, height: m.height)
        let shape = ScenePath.roundedRect(box, radius: pill ? m.height / 2 : 6)
        var items: [SceneItem] = []
        if colors.fill != nil || colors.stroke != nil {
            items.append(.path(shape, fill: colors.fill, stroke: colors.stroke.map { Stroke(color: $0, width: 1) }))
        }
        items += label(w.runs, font: m.font, color: colors.text, in: Rect(x: box.x + m.padding, y: box.y, width: box.width - 2 * m.padding, height: box.height))
        return items
    }

    /// One line of text centered vertically in `rect`.
    func label(_ runs: [InlineRun], font: FontSpec, color: RGBA, in rect: Rect) -> [SceneItem] {
        let block = LineBreaker(measurer: measurer, baseFont: font).layout(runs, width: .infinity, maxLines: 1, lineHeight: font.size * 1.3)
        guard let line = block.lines.first else { return [] }
        let baseline = rect.y + baselineOffset(lineHeight: rect.height, font: font)
        return line.fragments.filter { !$0.text.isEmpty }.map {
            .text(SceneText(text: $0.text, origin: Point(x: (rect.x + $0.x).rounded(toPlaces: 2), y: baseline), font: $0.font, color: color, width: $0.width))
        }
    }

    func drawIcon(_ name: String, color: RGBA, in rect: Rect, size: Double) -> [SceneItem] {
        let icon = IconCatalog.icon(named: name)
        let scale = size / 24
        let origin = Point(x: rect.x + (rect.width - size) / 2, y: rect.y + (rect.height - size) / 2)
        let stroke = Stroke(color: color, width: 2 * scale, cap: .round, roundJoin: true)
        return icon.paths.enumerated().map { index, path in
            let p = path.transformed(scale: scale, offset: origin)
            if icon.filled && index == 0 { return .path(p, fill: color, stroke: Stroke(color: color, width: 2 * scale, cap: .round, roundJoin: true)) }
            if icon.filled { return .path(p, fill: nil, stroke: Stroke(color: theme.contrastingText(on: color), width: 2 * scale, cap: .round, roundJoin: true)) }
            return .path(p, fill: nil, stroke: stroke)
        }
    }

    func drawDivider(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let thickness = dividerThickness(w), spacing = BoxStyle.spacing(w["spacing"]) ?? 0
        let color = theme.borderColor(w["color"]) ?? theme.borderSubtle
        if w.parentAxis == .vertical {
            let box = Rect(x: rect.x, y: rect.y + spacing, width: rect.width, height: thickness)
            return [.path(.roundedRect(box, radius: 0), fill: color, stroke: nil)]
        }
        let box = Rect(x: rect.x + spacing, y: rect.y, width: thickness, height: rect.height)
        return [.path(.roundedRect(box, radius: 0), fill: color, stroke: nil)]
    }

    func drawImage(_ w: Widget, in rect: Rect) -> [SceneItem] {
        if let drawn = drawAsset(w, in: rect) { return labeled(drawn, w) }
        let radius = theme.radius(w["radius"]) ?? 8
        var items: [SceneItem] = [.path(.roundedRect(rect, radius: radius), fill: theme.surfaceTertiary, stroke: nil)]
        let size = min(24, rect.width * 0.5, rect.height * 0.5)
        if size >= 8 { items += drawIcon("image", color: theme.tertiary, in: rect, size: size) }
        return labeled(items, w)
    }

    func drawButton(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let m = buttonMetrics(w)
        let style = w.string("style")
        var colors = tint(w, defaultColor: theme.prose, defaultVariant: style == "secondary" ? "outline" : "solid")
        if w.isTrue("disabled") {
            colors = (colors.fill?.opacity(0.5), colors.stroke?.opacity(0.5), colors.text.opacity(0.5))
        }
        let box = Rect(x: rect.x, y: rect.y + (rect.height - m.height) / 2, width: rect.width, height: m.height)
        let pill = w["pill"]?.bool ?? true
        var items: [SceneItem] = []
        let shape = ScenePath.roundedRect(box, radius: pill ? m.height / 2 : 8)
        if colors.fill != nil || colors.stroke != nil {
            items.append(.path(shape, fill: colors.fill, stroke: colors.stroke.map { Stroke(color: $0, width: 1) }))
        }
        let textWidth = LineBreaker(measurer: measurer, baseFont: m.font).maximumWidth(w.runs)
        let start = w.string("iconStart"), end = w.string("iconEnd")
        var contentWidth = textWidth
        if start != nil { contentWidth += m.iconSize + (textWidth > 0 ? 6 : 0) }
        if end != nil { contentWidth += m.iconSize + (textWidth > 0 ? 6 : 0) }
        var x = box.x + (box.width - contentWidth) / 2
        if let start {
            items += drawIcon(start, color: colors.text, in: Rect(x: x, y: box.y, width: m.iconSize, height: box.height), size: m.iconSize)
            x += m.iconSize + (textWidth > 0 ? 6 : 0)
        }
        items += label(w.runs, font: m.font, color: colors.text, in: Rect(x: x, y: box.y, width: textWidth, height: box.height))
        x += textWidth
        if let end {
            items += drawIcon(end, color: colors.text, in: Rect(x: x + (textWidth > 0 ? 6 : 0), y: box.y, width: m.iconSize, height: box.height), size: m.iconSize)
        }
        return items
    }

    func drawCheckbox(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let checked = w.isTrue("checked") || w.isTrue("defaultChecked")
        let box = Rect(x: rect.x, y: rect.y + (rect.height - 16) / 2, width: 16, height: 16)
        var items: [SceneItem] = []
        if checked {
            items.append(.path(.roundedRect(box, radius: 4), fill: theme.info, stroke: nil))
            items += drawIcon("check", color: .white, in: box, size: 12)
        } else {
            items.append(.path(.roundedRect(Rect(x: box.x + 0.5, y: box.y + 0.5, width: 15, height: 15), radius: 3.5), fill: nil, stroke: Stroke(color: theme.borderStrong, width: 1)))
        }
        items += label(w.runs, font: FontSpec(size: 14), color: theme.prose, in: Rect(x: rect.x + 24, y: rect.y, width: max(0, rect.width - 24), height: rect.height))
        return items
    }

    func drawField(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let height = w.name == "textarea" ? rect.height : min(rect.height, theme.controlHeight(w.string("size"), default: 32))
        let box = Rect(x: rect.x, y: rect.y + (rect.height - height) / 2, width: rect.width, height: height)
        let pill = w.isTrue("pill")
        var items: [SceneItem] = [.path(.roundedRect(Rect(x: box.x + 0.5, y: box.y + 0.5, width: box.width - 1, height: box.height - 1), radius: pill ? height / 2 : 8),
                                        fill: theme.surface, stroke: Stroke(color: theme.border, width: 1))]
        let value = w.string("value") ?? w.string("defaultValue")
        var display = value
        if w.name == "select", let value, let options = w["options"]?.array {
            display = options.first { $0["value"]?.string == value }?["label"]?.string ?? value
        }
        if w.string("inputType") == "password", let shown = display { display = String(repeating: "\u{2022}", count: shown.count) }
        let text = display ?? w.string("placeholder") ?? ""
        let icon: String? = w.name == "select" ? "chevron-down" : w.name == "date-picker" ? "calendar" : nil
        let textRect = Rect(x: box.x + 12, y: w.name == "textarea" ? box.y + 6 : box.y, width: max(0, box.width - 24 - (icon == nil ? 0 : 20)),
                            height: w.name == "textarea" ? 20 : box.height)
        items += label([InlineRun(text)], font: FontSpec(size: 14), color: display == nil ? theme.tertiary : theme.prose, in: textRect)
        if let icon {
            items += drawIcon(icon, color: theme.secondary, in: Rect(x: box.maxX - 28, y: box.y, width: 16, height: box.height), size: 16)
        }
        return items
    }

    func drawRadio(_ selected: Bool, in rect: Rect) -> [SceneItem] {
        let box = Rect(x: rect.x, y: rect.y + (rect.height - 16) / 2, width: 16, height: 16)
        let center = Point(x: box.x + 8, y: box.y + 8)
        if selected {
            return [.path(.circle(center: center, radius: 8), fill: theme.info, stroke: nil),
                    .path(.circle(center: center, radius: 3), fill: .white, stroke: nil)]
        }
        return [.path(.circle(center: center, radius: 7.5), fill: nil, stroke: Stroke(color: theme.borderStrong, width: 1))]
    }

    func drawSegmented(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let m = segmentedMetrics(w)
        let box = Rect(x: rect.x, y: rect.y + (rect.height - m.height) / 2, width: rect.width, height: m.height)
        var items: [SceneItem] = [.path(.roundedRect(box, radius: 8), fill: theme.surfaceTertiary, stroke: nil)]
        let natural = m.widths.reduce(0, +)
        let extra = max(0, box.width - 4 - natural) / Double(max(1, m.widths.count))
        var x = box.x + 2
        for (i, text) in m.labels.enumerated() {
            let width = m.widths[i] + extra
            let segment = Rect(x: x, y: box.y + 2, width: width, height: box.height - 4)
            let isOn = i == m.selected
            if isOn {
                let fill = theme.appearance == .light ? theme.surface : theme.border
                items.append(.path(.roundedRect(segment, radius: 6), fill: fill, stroke: Stroke(color: theme.borderSubtle, width: 0.5)))
            }
            var font = m.font
            if !isOn { font.weight = .medium }
            let textWidth = measurer.width(of: text, font: font)
            items += label([InlineRun(text)], font: font, color: isOn ? theme.prose : theme.secondary,
                           in: Rect(x: segment.x + (segment.width - textWidth) / 2, y: segment.y, width: textWidth, height: segment.height))
            x += width
        }
        return items
    }

    func drawPlaceholder(_ w: Widget, in rect: Rect) -> [SceneItem] {
        let frame = Rect(x: rect.x + 0.5, y: rect.y + 0.5, width: max(0, rect.width - 1), height: max(0, rect.height - 1))
        var items: [SceneItem] = [.path(.roundedRect(frame, radius: 8), fill: theme.surfaceSecondary, stroke: Stroke(color: theme.border, width: 1, dash: [4, 3]))]
        let text = "<\(w.name)>"
        let font = FontSpec(family: .mono, size: 12)
        let width = measurer.width(of: text, font: font)
        items += label([InlineRun(text)], font: font, color: theme.secondary, in: Rect(x: rect.x + (rect.width - width) / 2, y: rect.y, width: width, height: rect.height))
        return items
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        var scale = 1.0
        for _ in 0..<places { scale *= 10 }
        return (self * scale).rounded() / scale
    }
}
