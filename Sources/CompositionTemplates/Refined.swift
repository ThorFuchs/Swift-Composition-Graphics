// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// The templates of ``ProfileTemplates/Finish/refined``. A profile that is not here is drawn by its plain template,
/// with the parts inside it in this finish.
extension Context {
    static let panelPadding = 14.0
    /// The area of a part. On a dark card it needs a larger step to stand out.
    static let soft = Attr.literal(.object([("light", .string("surface-secondary")), ("dark", .string("surface-tertiary"))]))

    mutating func refinedLower(_ profile: ProfileID, _ input: JSONValue, _ p: JSONValue) throws -> Node? {
        switch profile {
        case .scalarCard: return bigScalar(input, p)
        case .deltaCard: return bigDelta(input, p)
        case .progressCard: return gaugeProgress(input, p)
        case .rangeCard: return gaugeRange(input, p)
        case .trendCard: return spark(input, p)
        case .comparisonCard: return compare(input, p)
        case .keyValueCard:
            let rows = lines(input.items("fields"), p)
            return col((input.string("title").map { [title($0)] } ?? []) + [rows], gap: 2)
        case .factSheet: return facts(input, p)
        case .statusCard: return state(input, p)
        case .checklistCard: return checks(input, p)
        case .quotationCard: return quote(input, p)
        case .definitionCard: return define(input, p)
        case .calloutCard: return notice(input, p)
        case .figureCard:
            var children = [picture(input["asset"] ?? .null)]
            var words: [Node] = []
            if let c = input.string("caption") { words.append(text(c, ["size": "sm"])) }
            if p.bool("showCredit") ?? true, let credit = input.string("credit") { words.append(caption(credit, ["size": "sm", "color": "tertiary"])) }
            if !words.isEmpty { children.insert(col(words, gap: 0.5), at: p.string("captionPosition") == "above" ? 0 : 1) }
            return col(children, gap: 2.5)
        case .metricStrip, .metricGrid: return numbersInPanels(profile, input, p)
        case .cardCollection:
            return try cells(input.items("cards"), columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12) { try $0.slot($1) }
        case .sideBySide, .beforeAfter:
            let before = profile == .beforeAfter
            let sides = before ? [("beforeLabel", "before"), ("afterLabel", "after")] : [("leftLabel", "left"), ("rightLabel", "right")]
            let gap = p.double("gap") ?? 12, vertical = before && p.string("orientation") == "vertical"
            let equal = before || p.bool("equalWidth") ?? true
            let build: (inout Context, (String, String)) throws -> Node = { context, side in
                let content = try context.slot(input[side.1] ?? .null)
                return context.col([context.heading(input.string(side.0) ?? ""), content.flex(1)], gap: 2)
            }
            let pair: Node
            if equal || vertical { pair = try cells(sides, columns: vertical ? 1 : 2, gap: vertical ? max(gap, 16) : gap, build) } else {
                let nodes = try sharing(1 / 2, gap: gap) { context in try sides.map { try build(&context, $0) } }
                pair = Node("Row", ["gap": .points(gap), "align": "start"], nodes)
            }
            return before ? col([title(input.string("subject") ?? ""), pair], gap: 3) : pair
        case .scorecard: return scores(input, p)
        case .factBoard:
            let sheet = facts(input["facts"] ?? .null, p), evidence = input.items("evidence")
            guard !evidence.isEmpty else { return sheet }
            return try col([sheet, cells(evidence, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12) { try $0.slot($1) }], gap: 5)
        case .executiveSummary:
            let gap = p.double("gap") ?? 12, evidence = input.items("evidence")
            var children = [title(input.string("title") ?? "", size: "md"), numberGrid(input.items("metrics"), p, columns: p.integer("metricColumns") ?? 3, gap: gap)]
            if !evidence.isEmpty { children.append(try cells(evidence, columns: min(2, evidence.count), gap: gap) { try $0.slot($1) }) }
            if p.bool("showConclusion") ?? true, let c = input.string("conclusion") {
                children.append(col([heading(word(.conclusion, p)), text(c, ["size": "sm"])], gap: 1, ["margin": Self.space(top: 4)]))
            }
            return Node("Col", ["gap": .points(gap)], children)
        case .profileSheet: return try person(input, p)
        case .explanatoryFigure: return try explained(input, p)
        case .figureGrid:
            let grid = try cells(input.items("figures"), columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12) { context, f in
                var parts = [context.picture(f["asset"] ?? .null)]
                if p.bool("showCaptions") ?? true, let c = f.string("caption") { parts.append(context.caption(c)) }
                return context.col(parts, gap: 1.5)
            }
            return col((input.string("title").map { [title($0)] } ?? []) + [grid], gap: 3)
        case .smallMultiples:
            let domain = (input["domain"]?.double("minimum") ?? 0, input["domain"]?.double("maximum") ?? 1)
            let grid = try cells(input.items("panels"), columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12) { context, panel in
                context.room -= 2 * Self.panelPadding
                return context.softPanel(context.spark(panel["data"] ?? .null, p, domain: domain))
            }
            return col((input.string("title").map { [title($0)] } ?? []) + [grid], gap: 3)
        case .multiPanelFigure:
            let mode = p.string("panelLabels") ?? "alphabetic"
            let grid = try cells(Array(input.items("panels").enumerated()), columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12) { context, item in
                let content = try context.slot(item.element)
                let label: String? = mode == "none" ? nil : mode == "ids" ? item.element.string("id")
                    : item.offset < 26 ? String(UnicodeScalar(UInt8(65 + item.offset))) : String(item.offset + 1)
                return label.map { context.col([context.heading($0), content.flex(1)], gap: 1.5) } ?? content
            }
            return col((input.string("title").map { [title($0)] } ?? []) + [grid] + (input.string("caption").map { [caption($0)] } ?? []), gap: 3)
        case .dashboardBoard:
            let sections = try input.items("sections").map { section in
                try col([heading(section.string("heading") ?? "", size: "md"),
                         cells(section.items("slots"), columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12) { try $0.slot($1) }], gap: 2)
            }
            return Node("Col", ["gap": .points(p.double("sectionGap") ?? 24)], [title(input.string("title") ?? "", size: "lg")] + sections)
        case .freeform: return try freeform(input, p)
        }
    }

    // MARK: Parts

    /// A soft area without a border. The columns of a row are equally high, and a part that may grow fills the area.
    func softPanel(_ content: Node) -> Node {
        var panel = content.name == "Col" ? content : Node("Col", [:], [content])
        for (key, value) in ["padding": Attr.points(Self.panelPadding), "radius": "lg", "background": onFill ? "surface" : Self.soft] {
            panel.attributes[key] = value.value
        }
        return panel
    }

    /// Lowers with a share of the room, as the columns of a grid have it.
    mutating func sharing<T>(_ share: Double, gap: Double, _ body: (inout Context) throws -> T) rethrows -> T {
        let outer = room
        room = (room - gap * (1 / share - 1)) * share
        defer { room = outer }
        return try body(&self)
    }

    mutating func cells<T>(_ items: [T], columns: Int, gap: Double, _ build: (inout Context, T) throws -> Node) rethrows -> Node {
        let columns = max(1, min(12, columns))
        let nodes = try items.map { item in try sharing(1 / Double(columns), gap: gap) { try build(&$0, item) } }
        return grid(nodes, columns: columns, gap: gap)
    }

    func heading(_ words: String, size: String = "sm") -> Node { text(words, ["size": .text(size), "weight": "semibold"]) }

    static func space(top: Double = 0, left: Double = 0) -> Attr {
        .literal(.object([("top", .string(Attr.number(top) + "px")), ("left", .string(Attr.number(left) + "px"))]))
    }

    /// The width of `text` in the rounded font. Digits are at most 0.66 of the size wide, separators less.
    func width(_ text: String, _ size: Double, digit: Double = 0.66) -> Double {
        text.reduce(0) { $0 + ($1.isNumber ? digit : ",.\u{00A0}\u{202F} ".contains($1) ? 0.3 : digit + 0.04) } * size
    }

    static let sizes: [(name: String, points: Double)] = [("4xl", 40), ("3xl", 36), ("2xl", 32), ("xl", 28), ("lg", 24), ("md", 20), ("sm", 16)]

    /// The largest size in which every one of `numbers` fits its room, and whether the smallest one does.
    func fitting(_ numbers: [String], in room: Double, atMost limit: Double) -> (name: String, points: Double, fits: Bool) {
        let candidates = Self.sizes.filter { $0.points <= limit }
        for s in candidates where numbers.allSatisfy({ width($0, s.points) <= room }) { return (s.name, s.points, true) }
        return (candidates.last?.name ?? "sm", candidates.last?.points ?? 16, false)
    }

    /// The largest size of numbers: a card on its own shows them larger than a part of a composite.
    var largest: Double { depth == 1 ? 40 : 28 }

    /// Number and unit, and the unit apart when it is a word. Whole amounts of money have no cents.
    func amount(_ value: Double, unit: String?, currency: String? = nil, _ p: JSONValue, format: NumberText.Format? = nil) -> (number: String, unit: String) {
        let format = format ?? self.format(p), n = numbers(p)
        var number = n.format(value, format, unit: unit == "%" ? unit : nil, currency: currency)
        if format == .currency, value == value.rounded(), let cents = number.range(of: n.decimalSeparator + "00", options: .backwards) { number.removeSubrange(cents) }
        return (number, unit == "%" ? "" : unit ?? "")
    }

    func amount(_ s: JSONValue, _ p: JSONValue, format: NumberText.Format? = nil) -> (number: String, unit: String) {
        amount(s.double("value") ?? 0, unit: s.string("unit"), currency: s.string("currency"), p, format: format)
    }

    /// A number and its unit in one line, for running text.
    func inline(_ a: (number: String, unit: String)) -> String { a.unit.isEmpty ? a.number : a.number + "\u{00A0}" + a.unit }

    /// The number large, its unit quiet beside it, or under it when it is long.
    func large(_ number: String, _ unit: String, size: (name: String, points: Double, fits: Bool), alignment: Attr = "start") -> Node {
        let value = title(number, size: size.name)
        guard !unit.isEmpty else { return value }
        let small = size.points < 28, quiet = text(unit, ["color": "secondary", "size": small ? "sm" : "md"])
        let beside = width(number, size.points) + 6 + width(unit, small ? 14 : 16, digit: 0.6) <= room
        return beside ? row([value, quiet], gap: 1.5, ["align": "baseline"]) : col([value, quiet], gap: 0, ["align": alignment])
    }

    // MARK: Numbers

    func bigScalar(_ s: JSONValue, _ p: JSONValue) -> Node {
        let a = amount(s, p), value = large(a.number, a.unit, size: fitting([a.number], in: room, atMost: largest), alignment: align(p))
        let label = caption(s.string("title") ?? "", ["size": "md"])
        return col(p.string("titlePosition") == "below" ? [value, label] : [label, value], gap: 1, ["align": align(p)])
    }

    func bigDelta(_ input: JSONValue, _ p: JSONValue) -> Node {
        let current = input["current"] ?? .null, baseline = input["baseline"] ?? .null
        let b = baseline.double("value") ?? 0, difference = (current.double("value") ?? 0) - b
        var words = p.string("deltaMode") == "relative" && b != 0 ? numbers(p).format(difference / abs(b), .percent)
            : inline(amount(difference, unit: current.string("unit"), currency: current.string("currency"), p))
        if difference > 0, p.string("deltaSign") != "negativeOnly" { words = "+" + words }
        if difference == 0 { words = "\u{00B1}0" }
        let desirability = p.string("desirability") ?? "higher"
        let color: Attr = difference == 0 || desirability == "neutral" ? "secondary" : (difference > 0) == (desirability == "higher") ? "success" : "danger"
        var change = [text(words, ["size": "sm", "weight": "semibold", "color": color])]
        if difference != 0 { change.insert(Node("Icon", ["name": difference > 0 ? "arrow-up" : "arrow-down", "size": "sm", "color": color]), at: 0) }
        let since = caption((baseline.string("title") ?? "") + " " + inline(amount(baseline, p)).replacingOccurrences(of: " ", with: "\u{00A0}"))
        let a = amount(current, p), value = large(a.number, a.unit, size: fitting([a.number], in: room, atMost: largest), alignment: align(p))
        let label = caption(current.string("title") ?? "", ["size": "md"])
        let below = row([row(change, gap: 0.5), since], gap: 2, ["wrap": "wrap", "rowGap": 0.5, "justify": align(p)])
        return col((p.string("titlePosition") == "below" ? [value, label] : [label, value]) + [below], gap: 1, ["align": align(p)])
    }

    /// A track with one filled part from `start` to `end`, both shares of its length, and a mark across it.
    func gauge(from start: Double, to end: Double, mark: Double? = nil, vertical: Bool) -> Node {
        let thick = vertical ? 16.0 : 10, length = vertical ? 112 : room
        // A single value is a dot on its place.
        let point = end <= start && start > 0, long = point ? thick : max((end - start) * length, end > start ? 2 : 0)
        let first = min(max(start * length - (point ? thick / 2 : 0), 0), length - long)
        let track: Attr = depth == 1 && !onFill ? "surface-tertiary" : "border"
        func part(_ size: Double, _ fill: Bool) -> Node {
            var a: [String: Attr] = [vertical ? "height" : "width": .points(size), vertical ? "width" : "height": .points(thick)]
            if fill { a["background"] = "blue"; a["radius"] = .points(min(thick, size) / 2) }
            return Node("Box", a)
        }
        let frame: [String: Attr] = ["background": track, "radius": "full", "gap": 0, "align": "start", vertical ? "height" : "width": .points(length), vertical ? "width" : "height": .points(thick)]
        let parts = vertical ? [part(length - first - long, false), part(long, true)] : [part(first, false), part(long, true)]
        let bar = Node(vertical ? "Col" : "Row", frame, parts)
        guard let mark else { return bar }
        // The mark reaches past the track on both sides.
        let at = min(max(mark * length - 1.5, 0), length - 3)
        if vertical {
            let line = Node("Box", ["width": .points(thick + 8), "height": .points(3), "radius": "full", "background": "prose", "margin": Self.space(top: length - at - 3, left: -thick - 4)])
            return Node("Row", ["gap": 0, "align": "start", "margin": Self.space(left: 4)], [bar, line])
        }
        let line = Node("Box", ["width": .points(3), "height": .points(thick + 8), "radius": "full", "background": "prose", "margin": Self.space(top: -thick - 4, left: at)])
        return Node("Col", ["gap": 0, "align": "start", "margin": Self.space(top: 4)], [bar, line])
    }

    /// The ends of a scale, quiet, below a track or beside it.
    func scale(_ gauge: Node, _ low: String, _ high: String, vertical: Bool) -> Node {
        let low = caption(low, ["size": "sm", "color": "tertiary"]), high = caption(high, ["size": "sm", "color": "tertiary"])
        if vertical { return Node("Row", ["gap": 2, "align": "stretch"], [gauge, col([high, Node("Spacer"), low], gap: 0)]) }
        return col([gauge, row([low, Node("Spacer"), high], gap: 2)], gap: 1)
    }

    func gaugeProgress(_ input: JSONValue, _ p: JSONValue) -> Node {
        let low = input.double("minimum") ?? 0, high = input.double("maximum") ?? 1, value = input.double("value") ?? 0
        let share = min(max((value - low) / max(high - low, .leastNonzeroMagnitude), 0), 1), n = numbers(p)
        let vertical = p.string("orientation") == "vertical", whole = low == 0 && p.bool("showFraction") ?? true
        let a = amount(input, p, format: .decimal)
        var words = [caption(input.string("title") ?? "", ["size": "md"])]
        if p.bool("showValue") ?? true {
            let unit = whole ? word(.of, p) + "\u{00A0}" + inline(amount(high, unit: input.string("unit"), p, format: .decimal)) : a.unit
            words.append(large(a.number, unit, size: fitting([a.number], in: vertical ? room - 80 : room, atMost: min(largest, 32)), alignment: align(p)))
        }
        let bar = gauge(from: 0, to: share, vertical: vertical)
        let track = whole ? bar : scale(bar, n.format(low, .decimal), n.format(high, .decimal), vertical: vertical)
        if vertical { return row([track, col(words, gap: 1)], gap: 4, ["align": "end"]) }
        return col([col(words, gap: 1, ["align": align(p)]), track], gap: 2)
    }

    func gaugeRange(_ input: JSONValue, _ p: JSONValue) -> Node {
        let low = input.double("domainMin") ?? 0, high = input.double("domainMax") ?? 1, span = max(high - low, .leastNonzeroMagnitude)
        let lower = min(max(input.double("lower") ?? low, low), high), upper = min(max(input.double("upper") ?? high, lower), high)
        let f = format(p, default: .decimal), n = numbers(p), vertical = p.string("orientation") == "vertical"
        let unit = input.string("unit") ?? "", percent = unit == "%" ? unit : nil
        // A dash next to a minus sign cannot be read.
        let joint = lower < 0 || upper < 0 ? " " + word(.to, p) + " " : "\u{2013}"
        let number = (lower == upper ? "" : n.format(lower, f) + joint) + n.format(upper, f, unit: percent)
        let words = col([caption(input.string("title") ?? "", ["size": "md"]),
                         large(number, percent == nil ? unit : "", size: fitting([number], in: vertical ? room - 80 : room, atMost: min(largest, 32)))], gap: 1)
        let reference = p.bool("showReference") ?? true ? input.double("reference") : nil
        let bar = gauge(from: (lower - low) / span, to: (upper - low) / span, mark: reference.map { min(max(($0 - low) / span, 0), 1) }, vertical: vertical)
        let track = scale(bar, n.format(low, f), n.format(high, f), vertical: vertical)
        let key = reference.map { r in
            row([Node("Box", ["width": .points(3), "height": .points(12), "radius": "full", "background": "prose"]),
                 caption(word(.reference, p) + " " + n.format(r, f, unit: input.string("unit")))], gap: 1.5)
        }
        if vertical { return row([track, col([words] + (key.map { [$0] } ?? []), gap: 2)], gap: 4, ["align": "end"]) }
        return col([words, track] + (key.map { [$0] } ?? []), gap: 2)
    }

    /// The last value large, above a line without a grid.
    func spark(_ input: JSONValue, _ p: JSONValue, domain: (Double, Double)? = nil) -> Node {
        let observations = input.items("observations")
        var children = [caption(input.string("title") ?? "", ["size": "md"])]
        if p.bool("showLast") ?? true, let last = observations.last?.double("value") {
            let a = amount(last, unit: input.string("unit"), p, format: .decimal)
            let value = large(a.number, a.unit, size: fitting([a.number], in: room, atMost: min(largest, 32)))
            children += domain == nil ? [value, Node("Spacer")] : [Node("Spacer"), value]
        }
        let data = JSONLiteral.array(observations.map { o in
            .object([("x", .string(o.string("label") ?? ""))] + (o.double("value").map { [("y", .number($0))] } ?? []))
        })
        // An area stands on zero, so it is only filled where the range begins there.
        let filled = domain?.0 == 0
        var a: [String: Attr] = [
            "sparkline": true, "data": .literal(data), "height": .points(depth == 1 && domain == nil ? 88 : 56), "showLegend": false,
            "series": .literal(.array([.object([("type", .string(filled ? "area" : "line")), ("dataKey", .string("y")), ("label", .string("Value")), ("color", .string("blue")),
                                                 ("curveType", .string(p.string("lineMode") == "step-after" ? "stepAfter" : "linear"))])])),
            "xAxis": .literal(.object([("dataKey", .string("x")), ("hide", .bool(!(p.bool("showEndpoints") ?? false)))])),
        ]
        if let domain { a["yAxisMin"] = .number(domain.0); a["yAxisMax"] = .number(domain.1) }
        return col(children + [Node("Chart", a).setting("margin", Self.space(top: 4))], gap: 1)
    }

    func compare(_ input: JSONValue, _ p: JSONValue) -> Node {
        let sides = [input["left"] ?? .null, input["right"] ?? .null], vertical = p.string("orientation") == "vertical"
        let amounts = sides.map { amount($0, p) }, width = vertical ? room : (room - 16) / 2
        let size = fitting(amounts.map(\.number), in: width, atMost: min(largest, 32))
        var half = self
        half.room = width
        let parts = zip(sides, amounts).map { s, a in
            half.col([half.caption(s.string("title") ?? "", ["size": "md"]), Node("Spacer"), half.large(a.number, a.unit, size: size)], gap: 1)
        }
        var children = [vertical ? col(parts, gap: 3) : grid(parts, columns: 2, gap: 16)]
        if p.bool("showDifference") ?? false {
            let l = sides[0].double("value") ?? 0, r = sides[1].double("value") ?? 0
            let difference = inline(amount(abs(l - r), unit: sides[0].string("unit"), currency: sides[0].string("currency"), p))
            children += [Node("Divider", ["color": "subtle"]), row([caption(word(.difference, p)), Node("Spacer"), text(difference, ["size": "sm", "weight": "semibold"])], gap: 2)]
        }
        return col(children, gap: 2.5)
    }

    func numbersInPanels(_ profile: ProfileID, _ input: JSONValue, _ p: JSONValue) -> Node {
        let metrics = input.items("metrics"), gap = p.double("gap") ?? 12
        if profile == .metricGrid { return numberGrid(metrics, p, columns: p.integer("columns") ?? 2, gap: gap) }
        let share = (room - gap * Double(max(0, metrics.count - 1))) / Double(max(1, metrics.count)) - 2 * Self.panelPadding
        if p.string("orientation") != "vertical", metrics.count <= 12, fitting(metrics.map { amount($0, p).number }, in: share, atMost: largest).fits {
            return numberGrid(metrics, p, columns: metrics.count, gap: gap)
        }
        // One axis is what the strip promises, so numbers without room beside each other go below each other.
        let rows = metrics.map { m in
            row([text(m.string("title") ?? "", ["size": "sm", "color": "secondary"]), Node("Spacer"), title(inline(amount(m, p)))], gap: 3, ["align": "baseline"])
        }
        return softPanel(ruled(rows))
    }

    /// Panels with one number each, all in the same size and on one line per row.
    func numberGrid(_ metrics: [JSONValue], _ p: JSONValue, columns: Int, gap: Double) -> Node {
        let columns = max(1, min(12, columns))
        var part = self
        part.room = (room - gap * Double(columns - 1)) / Double(columns) - 2 * Self.panelPadding
        let amounts = metrics.map { amount($0, p) }, size = fitting(amounts.map(\.number), in: part.room, atMost: 28)
        return grid(zip(metrics, amounts).map { m, a in
            let label = part.caption(m.string("title") ?? "", ["size": "md"]), value = part.large(a.number, a.unit, size: size)
            return softPanel(part.col(p.string("titlePosition") == "below" ? [value, label] : [label, Node("Spacer"), value], gap: 1))
        }, columns: columns, gap: gap)
    }

    // MARK: Words and records

    /// Rows with a hairline between them.
    func ruled(_ rows: [Node]) -> Node {
        col(rows.enumerated().flatMap { i, row in i == 0 ? [row] : [Node("Divider", ["color": "subtle"]), row] }, gap: 2)
    }

    /// Fields as rows: the name quiet, the value at the end of the line, or below the name when it needs the room.
    func lines(_ fields: [JSONValue], _ p: JSONValue) -> Node {
        // A whole number from 1500 to 2100 without a unit reads as a year, unless other thousands stand with it.
        let thousands = fields.filter { $0.string("unit") == nil }.compactMap { $0.double("value") }.filter { abs($0) >= 1000 }
        let years = thousands.allSatisfy { (1500...2100).contains($0) && $0 == $0.rounded() }
        return ruled(fields.map { f in
            let label = f.string("label") ?? "", missing = f["value"] == nil || f["value"] == .null
            var value = fieldValue(f, p)
            if case .bool(let b)? = f["value"] { value = word(b ? .yes : .no, p) }
            if years, f.string("unit") == nil, abs(f.double("value") ?? 0) >= 1000 { value = value.filter(\.isNumber) }
            let long = width(label, 14, digit: 0.49) + 12 + width(value, 14, digit: 0.5) > room
            let words: [String: Attr] = ["size": "sm", "color": missing ? "tertiary" : "prose"]
            if long || p.string("labelPosition") == "above" { return col([caption(label), text(value, words)], gap: 0.5) }
            return row([text(label, ["size": "sm", "color": "secondary"]), Node("Spacer"), text(value, words)], gap: 3, ["align": "baseline"])
        })
    }

    mutating func facts(_ input: JSONValue, _ p: JSONValue) -> Node {
        let groups = cells(input.items("groups"), columns: p.integer("columns") ?? 1, gap: 24) { (context: inout Context, g: JSONValue) -> Node in
            var parts: [Node] = []
            if p.bool("showGroupHeadings") ?? true { parts.append(context.heading(g.string("heading") ?? "")) }
            return context.col(parts + [context.lines(g.items("fields"), p)], gap: 2)
        }
        return col([title(input.string("title") ?? "", size: "md"), groups], gap: 4)
    }

    func state(_ input: JSONValue, _ p: JSONValue) -> Node {
        let label = input.string("statusLabel") ?? "", color = statusColor(input.string("status")), name = input.string("title") ?? ""
        let indicator: Node = switch p.string("indicator") {
        case "dot"?: row([Node("Box", ["width": .points(8), "height": .points(8), "radius": "full", "background": color]), text(label, ["size": "sm"])], gap: 1.5)
        case "text"?: text(label, ["size": "sm", "weight": "semibold", "color": color])
        default: Node("Badge", ["label": .text(label), "color": color])
        }
        let beside = width(name, 16, digit: 0.58) + width(label, 14, digit: 0.56) + 40 <= room
        var children = beside ? [row([title(name), Node("Spacer"), indicator], gap: 3)] : [title(name), indicator]
        if p.bool("showDetail") ?? true, let detail = input.string("detail") { children.append(caption(detail)) }
        return col(children, gap: beside ? 1 : 1.5, ["align": beside ? "stretch" : "start"])
    }

    func checks(_ input: JSONValue, _ p: JSONValue) -> Node {
        let items = input.items("items")
        let states: [String: (icon: String, color: Attr, word: Word)] = [
            "complete": ("circle-check", "success", .complete), "incomplete": ("circle", "tertiary", .incomplete),
            "blocked": ("x-circle", "danger", .blocked), "notApplicable": ("minus-circle", "tertiary", .notApplicable),
        ]
        var head = [title(input.string("title") ?? "")]
        if p.bool("showSummary") ?? false {
            let done = items.filter { $0.string("state") == "complete" }.count, counted = items.filter { $0.string("state") != "notApplicable" }.count
            head += [Node("Spacer"), text("\(done) \(word(.of, p)) \(counted)".replacingOccurrences(of: " ", with: "\u{00A0}"), ["size": "sm", "color": "secondary"])]
        }
        let rows = items.map { item -> Node in
            let name = item.string("state") ?? "", state = states[name] ?? ("circle", "tertiary", .incomplete), wordsOnly = p.string("indicator") == "text"
            // The empty and the checked circle speak for themselves; the other two states are also written out.
            let written = wordsOnly || name == "blocked" || name == "notApplicable"
            var words = [text(item.string("label") ?? "", ["size": "sm", "color": name == "complete" || name == "notApplicable" ? "secondary" : "prose"])]
            if written { words.append(caption(word(state.word, p), ["size": "sm", "color": state.color])) }
            let label = col(words, gap: 0, ["flex": 1])
            return wordsOnly ? label : row([Node("Icon", ["name": .text(state.icon), "size": "lg", "color": state.color]), label], gap: 2, ["align": "start"])
        }
        return col([row(head, gap: 3, ["align": "baseline"]), col(rows, gap: 2)], gap: 2.5)
    }

    func quote(_ input: JSONValue, _ p: JSONValue) -> Node {
        var children = [text("\u{201C}" + (input.string("quote") ?? "") + "\u{201D}", ["size": depth == 1 ? "xl" : "md", "weight": "medium", "textAlign": align(p)])]
        var from: [Node] = []
        if p.bool("showAttribution") ?? true, let a = input.string("attribution") { from.append(text(a, ["size": "sm", "weight": "semibold", "textAlign": align(p)])) }
        if p.bool("showSource") ?? true, let s = input.string("source") { from.append(caption(s, ["textAlign": align(p)])) }
        if !from.isEmpty { children.append(col(from, gap: 0, ["align": align(p)])) }
        return col(children, gap: depth == 1 ? 3 : 2, ["align": align(p)])
    }

    func define(_ input: JSONValue, _ p: JSONValue) -> Node {
        var children = [title(input.string("term") ?? "", size: depth == 1 ? "md" : "sm")]
        if p.bool("showContext") ?? true, let c = input.string("context") { children.append(caption(c, ["textAlign": align(p)])) }
        return col([col(children, gap: 0, ["align": align(p)]), text(input.string("definition") ?? "", ["size": "sm", "textAlign": align(p)])], gap: 2, ["align": align(p)])
    }

    func notice(_ input: JSONValue, _ p: JSONValue) -> Node {
        let meanings: [String: (color: Attr, fill: Attr, word: Word, icon: String)] = [
            "note": ("info", "blue", .note, "info"), "tip": ("success", "success", .tip, "lightbulb"), "important": ("discovery", "discovery", .important, "star"),
            "warning": ("warning", "warning", .warning, "alert-triangle"), "error": ("danger", "danger", .error, "alert-circle"),
        ]
        let m = meanings[input.string("meaning") ?? ""] ?? ("info", "blue", .note, "info")
        let bar = p.string("indicator") == "bar"
        var words: [Node] = bar ? [] : [text(word(m.word, p), ["size": "xs", "weight": "semibold", "color": m.color])]
        if p.bool("showTitle") ?? true, let t = input.string("title") { words.append(text(t, ["weight": "semibold"])) }
        words.append(text(input.string("message") ?? "", ["size": "sm"]))
        let sign = bar ? Node("Box", ["width": .points(4), "radius": "full", "background": m.fill]) : Node("Icon", ["name": .text(m.icon), "size": "lg", "color": m.color])
        return row([sign, col(words, gap: 0.5, ["flex": 1])], gap: 3, ["align": bar ? "stretch" : "start"])
    }

    func scores(_ input: JSONValue, _ p: JSONValue) -> Node {
        let difference = p.bool("showDelta") ?? true, f = format(p, default: .decimal), n = numbers(p), items = input.items("scores")
        // A long unit in three columns leaves no room for the names, so it goes below the name.
        let long = items.contains { ($0.string("unit")?.count ?? 0) > 3 }
        func cell(_ words: String, _ extra: [String: Attr] = [:], end: Bool = true) -> Node {
            Node("Table.Cell", ["align": end ? "end" : "start"], [text(words, ["size": "sm"].merging(extra) { $1 })])
        }
        var rows = [Node("Table.Row", ["header": true], [cell(word(.measure, p), ["weight": "regular"], end: false)]
            + ([.actual, .target] + (difference ? [.difference] : [])).map { cell(word($0, p), ["weight": "regular"]) })]
        for s in items {
            let actual = s.double("actual") ?? 0, target = s.double("target") ?? 0, unit = s.string("unit"), shown = long && unit != "%" ? nil : unit
            var name = [text(s.string("title") ?? "", ["size": "sm"])]
            if let unit, shown == nil { name.append(caption(unit, ["size": "sm"])) }
            var cells = [Node("Table.Cell", [:], [col(name, gap: 0)]), cell(n.format(actual, f, unit: shown), ["weight": "semibold"]),
                         cell(n.format(target, f, unit: shown), ["color": "secondary"])]
            if difference {
                let d = actual - target
                let good: Bool? = s.string("direction") == "neutral" || d == 0 ? nil : (d > 0) == (s.string("direction") == "higher")
                cells.append(cell((d > 0 ? "+" : d < 0 ? "\u{2212}" : "\u{00B1}") + n.format(abs(d), f, unit: d == 0 ? nil : shown),
                                  ["weight": good == nil ? "regular" : "semibold", "color": good.map { $0 ? "success" : "danger" } ?? "secondary"]))
            }
            rows.append(Node("Table.Row", [:], cells))
        }
        return col([title(input.string("title") ?? ""), Node("Table", [:], rows)], gap: 2)
    }

    // MARK: Pictures and pages

    /// A picture as wide as its room, in its own proportions. Without artwork the frame of the plain finish stands in.
    mutating func picture(_ a: JSONValue, atMost height: Double = 420) -> Node {
        let plain = asset(a)
        guard artwork.kind(for: a.string("assetID") ?? "")?.rawValue == a.string("kind"), var image = plain.children.first else { return plain }
        image.attributes["height"] = nil
        image.attributes["maxHeight"] = Attr.points(height).value
        return a.string("kind") == "image" ? Node("Box", ["radius": "md", "background": "transparent"], [image]) : image
    }

    mutating func pictureInPanel(_ a: JSONValue) -> Node {
        room -= 2 * Self.panelPadding
        defer { room += 2 * Self.panelPadding }
        return softPanel(col([Node("Spacer"), picture(a, atMost: 240), Node("Spacer")], gap: 0))
    }

    mutating func person(_ input: JSONValue, _ p: JSONValue) throws -> Node {
        let gap = p.double("gap") ?? 12
        var header = col([title(input.string("name") ?? "", size: "lg")] + (input.string("subtitle").map { [caption($0, ["size": "lg"])] } ?? []), gap: 0.5)
        if let portrait = input["portrait"] {
            let image = asset(portrait, height: 72, width: .points(72), fit: "cover")
            let round = Node("Box", ["radius": "full", "background": "surface-tertiary", "width": .points(72), "height": .points(72)], image.children)
            header = p.string("portraitPosition") == "above" ? col([round, header], gap: 3, ["align": "start"]) : row([round, header.flex(1)], gap: 4)
        }
        let outer = room
        room -= 2 * Self.panelPadding
        let identity = input["identity"] ?? .null
        let record = softPanel(col((identity.string("title").map { [heading($0)] } ?? []) + [lines(identity.items("fields"), p)], gap: 2.5))
        room = outer
        var children = [header.setting("margin", .literal(.object([("bottom", .string("4px"))]))), record]
        let panels = input.items("panels")
        if !panels.isEmpty { children.append(try cells(panels, columns: p.integer("columns") ?? 2, gap: gap) { try $0.slot($1) }) }
        return Node("Col", ["gap": .points(gap)], children)
    }

    mutating func explained(_ input: JSONValue, _ p: JSONValue) throws -> Node {
        let gap = p.double("gap") ?? 12, side = p.string("explanationPosition"), beside = side == "leading" || side == "trailing"
        func build(_ context: inout Context, _ slot: JSONValue) throws -> Node {
            slot["content"]?.string("kind") == "component" ? try context.slot(slot) : context.picture(slot["content"]?["asset"] ?? .null)
        }
        let wide = beside ? (room - gap - 8) * 0.6 : room, outer = room
        room = wide
        let figure = try build(&self, input["figure"] ?? .null)
        room = beside ? outer - gap - 8 - wide : outer
        let explanations = Node("Col", ["gap": .points(gap)], try input.items("explanations").map { try slot($0) })
        let narrow = room
        room = outer
        let body: Node
        if beside {
            let parts = [Node("Col", ["width": .points(wide)], [figure]), explanations.setting("width", .points(narrow))]
            body = Node("Row", ["gap": .points(gap + 8), "align": "start"], side == "leading" ? parts.reversed() : parts)
        } else { body = Node("Col", ["gap": .points(gap)], [figure, explanations]) }
        var children = [title(input.string("title") ?? "", size: "md"), body]
        if p.bool("showCaption") ?? true, let c = input.string("caption") { children.append(caption(c)) }
        return col(children, gap: 3)
    }

    // MARK: Words

    /// The few words that the templates write themselves.
    enum Word: Int { case of, to, reference, difference, yes, no, measure, actual, target, conclusion, complete, incomplete, blocked, notApplicable, note, tip, important, warning, error }

    func word(_ w: Word, _ p: JSONValue) -> String {
        let words: [String] = switch numbers(p).language {
        case "de": ["von", "bis", "Referenz", "Differenz", "Ja", "Nein", "Ziel", "Ist", "Soll", "Fazit", "Erledigt", "Offen", "Blockiert", "Entfällt", "Hinweis", "Tipp", "Wichtig", "Warnung", "Fehler"]
        case "fr": ["sur", "à", "Référence", "Différence", "Oui", "Non", "Mesure", "Réel", "Objectif", "Conclusion", "Terminé", "À faire", "Bloqué", "Sans objet", "Note", "Conseil", "Important", "Attention", "Erreur"]
        case "es": ["de", "a", "Referencia", "Diferencia", "Sí", "No", "Medida", "Real", "Objetivo", "Conclusión", "Hecho", "Pendiente", "Bloqueado", "No aplica", "Nota", "Consejo", "Importante", "Atención", "Error"]
        case "it": ["di", "a", "Riferimento", "Differenza", "Sì", "No", "Misura", "Effettivo", "Obiettivo", "Conclusione", "Fatto", "Da fare", "Bloccato", "Non applicabile", "Nota", "Consiglio", "Importante", "Attenzione", "Errore"]
        case "nl": ["van", "tot", "Referentie", "Verschil", "Ja", "Nee", "Maat", "Werkelijk", "Doel", "Conclusie", "Klaar", "Open", "Geblokkeerd", "Niet van toepassing", "Opmerking", "Tip", "Belangrijk", "Waarschuwing", "Fout"]
        case "pt": ["de", "a", "Referência", "Diferença", "Sim", "Não", "Medida", "Real", "Meta", "Conclusão", "Concluído", "Por fazer", "Bloqueado", "Não se aplica", "Nota", "Dica", "Importante", "Atenção", "Erro"]
        default: ["of", "to", "Reference", "Difference", "Yes", "No", "Measure", "Actual", "Target", "Conclusion", "Complete", "Incomplete", "Blocked", "Not applicable", "Note", "Tip", "Important", "Warning", "Error"]
        }
        return words[w.rawValue]
    }
}

extension Node {
    func setting(_ key: String, _ value: Attr) -> Node { var c = self; c.attributes[key] = value.value; return c }
}
