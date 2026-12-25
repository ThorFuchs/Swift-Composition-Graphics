// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

extension Context {
    /// One profile's template: `input` and the effective `p`arameters to a widget tree.
    mutating func lower(_ profile: ProfileID, _ input: JSONValue, _ p: JSONValue) throws -> Node {
        switch profile {
        case .scalarCard: return templates.finish == .refined && depth == 1 ? largeScalar(input, p) : scalar(input, p)
        case .deltaCard: return delta(input, p)
        case .progressCard: return progress(input, p)
        case .rangeCard: return range(input, p)
        case .trendCard: return trend(input, p)
        case .comparisonCard: return comparison(input, p)
        case .keyValueCard: return keyValue(input, p)
        case .factSheet: return factSheet(input, p)
        case .statusCard: return status(input, p)
        case .checklistCard: return checklist(input, p)
        case .quotationCard: return quotation(input, p)
        case .definitionCard: return definition(input, p)
        case .calloutCard: return callout(input, p)
        case .figureCard: return figure(input, p)
        case .metricStrip, .metricGrid: return metrics(profile, input, p)
        case .cardCollection:
            return grid(try input.items("cards").map { try slot($0) }, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12)
        case .sideBySide:
            return try pair([(input.string("leftLabel") ?? "", input["left"]), (input.string("rightLabel") ?? "", input["right"])],
                            vertical: false, gap: p.double("gap") ?? 12, equal: p.bool("equalWidth") ?? true)
        case .beforeAfter:
            let panels = try pair([(input.string("beforeLabel") ?? "", input["before"]), (input.string("afterLabel") ?? "", input["after"])],
                                  vertical: p.string("orientation") == "vertical", gap: p.double("gap") ?? 12, equal: true)
            return col([title(input.string("subject") ?? ""), panels], gap: 3)
        case .scorecard: return scorecard(input, p)
        case .factBoard:
            var children = [factSheet(input["facts"] ?? .null, p)]
            let evidence = try input.items("evidence").map { try slot($0) }
            if !evidence.isEmpty { children.append(grid(evidence, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12)) }
            return col(children, gap: 4)
        case .executiveSummary: return try summary(input, p)
        case .profileSheet: return try profileSheet(input, p)
        case .explanatoryFigure: return try explanatory(input, p)
        case .figureGrid:
            var children: [Node] = []
            if let t = input.string("title") { children.append(title(t)) }
            let figures = input.items("figures").map { f -> Node in
                var parts = [asset(f["asset"] ?? .null)]
                if p.bool("showCaptions") ?? true, let c = f.string("caption") { parts.append(caption(c)) }
                return col(parts, gap: 1)
            }
            children.append(grid(figures, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12))
            return col(children, gap: 3)
        case .smallMultiples: return smallMultiples(input, p)
        case .multiPanelFigure: return try multiPanel(input, p)
        case .dashboardBoard:
            var children = [title(input.string("title") ?? "", size: "md")]
            for section in input.items("sections") {
                let slots = try section.items("slots").map { try slot($0) }
                children.append(col([text(section.string("heading") ?? "", ["weight": "semibold"]),
                                     grid(slots, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12)], gap: 2))
            }
            return Node("Col", ["gap": .points(p.double("sectionGap") ?? 24)], children)
        case .freeform: return try freeform(input, p)
        }
    }

    // MARK: Components

    func scalar(_ s: JSONValue, _ p: JSONValue) -> Node {
        let label = caption(s.string("title") ?? "")
        let value = Node("Title", ["value": .text(scalarText(s, p)), "size": "lg"])
        let below = p.string("titlePosition") == "below"
        return col(below ? [value, label] : [label, value], gap: 1, ["align": align(p)])
    }

    /// The number is the message: as large as fits, never broken. A long unit goes under it.
    func largeScalar(_ s: JSONValue, _ p: JSONValue) -> Node {
        let format = format(p), unit = s.string("unit") ?? ""
        let attached = unit.isEmpty || unit == "%"
        let number = numbers(p).format(s.double("value") ?? 0, format, unit: attached ? unit : nil, currency: s.string("currency"))
        let room = (frame.width.doubleValue ?? 480) - 2 * (frame.padding?.doubleValue ?? 0)
        // Semibold digits of the rounded font are at most 0.66 of the size wide, separators and signs less.
        func width(_ text: String, _ digit: Double, _ size: Double) -> Double {
            text.reduce(0) { $0 + ($1.isNumber ? digit : ",.\u{00A0} ".contains($1) ? 0.3 : digit + 0.04) } * size
        }
        let sizes: [(name: String, points: Double)] = [("4xl", 40), ("3xl", 36), ("2xl", 32), ("xl", 28), ("lg", 24), ("md", 20), ("sm", 16)]
        let size = sizes.first { width(number, 0.66, $0.points) <= room } ?? sizes[sizes.count - 1]
        let beside = attached || width(number, 0.66, size.points) + 6 + width(unit, 0.6, 16) <= room
        let value = title(number, size: size.name), quiet = text(unit, ["color": "secondary"])
        let whole = attached ? value : beside ? row([value, quiet], gap: 1.5, ["align": "baseline"]) : col([value, quiet], gap: 0, ["align": align(p)])
        let label = caption(s.string("title") ?? "", ["size": "md"])
        return col(p.string("titlePosition") == "below" ? [whole, label] : [label, whole], gap: 1, ["align": align(p)])
    }

    func delta(_ input: JSONValue, _ p: JSONValue) -> Node {
        let current = input["current"] ?? .null, baseline = input["baseline"] ?? .null
        let c = current.double("value") ?? 0, b = baseline.double("value") ?? 0
        let difference = c - b
        let relative = p.string("deltaMode") == "relative" && b != 0
        var deltaText = relative ? numbers(p).format(difference / abs(b), .percent) : numbers(p).format(abs(difference), format(p), unit: current.string("unit"), currency: current.string("currency"))
        if !relative, difference < 0 { deltaText = "\u{2212}" + deltaText }
        if difference > 0, p.string("deltaSign") != "negativeOnly" { deltaText = "+" + deltaText }
        if difference == 0 { deltaText = relative ? numbers(p).format(0, .percent) : "\u{00B1}0" }
        let desirability = p.string("desirability") ?? "higher"
        let color: Attr = difference == 0 || desirability == "neutral" ? "secondary"
            : (difference > 0) == (desirability == "higher") ? "success" : "danger"
        let arrow = difference > 0 ? "arrow-up" : difference < 0 ? "arrow-down" : "minus"
        let label = caption(current.string("title") ?? "")
        let value = Node("Title", ["value": .text(scalarText(current, p)), "size": "lg"])
        let change = row([Node("Badge", ["label": .text(deltaText), "color": color, "iconStart": .text(arrow)]),
                          caption("vs " + (baseline.string("title") ?? "") + " " + scalarText(baseline, p))], gap: 2)
        let stack = p.string("titlePosition") == "below" ? [value, label, change] : [label, value, change]
        return col(stack, gap: 1, ["align": align(p)])
    }

    func progress(_ input: JSONValue, _ p: JSONValue) -> Node {
        let low = input.double("minimum") ?? 0, high = input.double("maximum") ?? 1, value = input.double("value") ?? 0
        let span = max(high - low, .leastNonzeroMagnitude)
        let done = min(max(value - low, 0), span)
        let unit = input.string("unit")
        var header: [Node] = [caption(input.string("title") ?? "")]
        if p.bool("showValue") ?? true {
            var label = numbers(p).format(value, .decimal, unit: unit)
            if p.bool("showFraction") ?? true { label = numbers(p).format(value, .decimal) + " / " + numbers(p).format(high, .decimal, unit: unit) }
            header.append(text(label, ["weight": "semibold"]))
        }
        let vertical = p.string("orientation") == "vertical"
        let bar = track([(done, "info"), (span - done, nil)], vertical: vertical)
        if vertical { return row([bar, col(header, gap: 1)], gap: 3, ["align": "end"]) }
        return col(header + [bar], gap: 2, ["align": align(p)])
    }

    mutating func range(_ input: JSONValue, _ p: JSONValue) -> Node {
        let low = input.double("domainMin") ?? 0, high = input.double("domainMax") ?? 1
        let lower = min(max(input.double("lower") ?? low, low), high), upper = min(max(input.double("upper") ?? high, lower), high)
        let f = format(p, default: .decimal), n = numbers(p), unit = input.string("unit")
        let vertical = p.string("orientation") == "vertical"
        var bars = [track([(lower - low, nil), (upper - lower, "info"), (high - upper, nil)], vertical: vertical)]
        var legend: [Node] = [text(n.format(lower, f) + " \u{2013} " + n.format(upper, f, unit: unit), ["weight": "semibold"])]
        if p.bool("showReference") ?? true, let reference = input.double("reference") {
            let r = min(max(reference, low), high)
            bars.append(track([(r - low, nil), (0, "danger"), (high - r, nil)], vertical: vertical, thickness: 4))
            legend.append(caption("Reference " + n.format(reference, f, unit: unit), ["color": "danger"]))
        }
        legend.append(caption("Domain " + n.format(low, f) + " \u{2013} " + n.format(high, f, unit: unit)))
        let header = caption(input.string("title") ?? "")
        if vertical { return col([header, row([row(bars, gap: 1), col(legend, gap: 1)], gap: 3, ["align": "end"])], gap: 2) }
        return col([header] + legend.prefix(1) + [col(bars, gap: 1)] + legend.dropFirst(), gap: 2)
    }

    func sparkline(_ observations: [JSONValue], _ p: JSONValue, domain: (Double, Double)? = nil, endpoints: Bool) -> Node {
        let data = JSONLiteral.array(observations.map { .object([("x", .string($0.string("label") ?? "")), ("y", .number($0.double("value") ?? 0))]) })
        var a: [String: Attr] = [
            "data": .literal(data), "height": 72, "showYAxis": false, "showLegend": false,
            "series": .literal(.array([.object([("type", .string("line")), ("dataKey", .string("y")), ("label", .string("Value")),
                                                 ("color", .string("blue")), ("curveType", .string(p.string("lineMode") == "step-after" ? "stepAfter" : "linear"))])])),
            "xAxis": .literal(.object([("dataKey", .string("x")), ("hide", .bool(!endpoints))])),
        ]
        if let domain { a["yAxisMin"] = .number(domain.0); a["yAxisMax"] = .number(domain.1) }
        return Node("Chart", a)
    }

    func trend(_ input: JSONValue, _ p: JSONValue, domain: (Double, Double)? = nil) -> Node {
        let observations = input.items("observations")
        var header: [Node] = [caption(input.string("title") ?? "")]
        if p.bool("showLast") ?? true, let last = observations.last?.double("value") {
            header.append(Node("Title", ["value": .text(numbers(p).format(last, .decimal, unit: input.string("unit"))), "size": "md"]))
        }
        return col(header + [sparkline(observations, p, domain: domain, endpoints: p.bool("showEndpoints") ?? false)], gap: 1)
    }

    func comparison(_ input: JSONValue, _ p: JSONValue) -> Node {
        let sides = [input["left"] ?? .null, input["right"] ?? .null].map { s in
            col([caption(s.string("title") ?? ""), Node("Title", ["value": .text(scalarText(s, p)), "size": "lg"])], gap: 1, ["flex": 1])
        }
        let vertical = p.string("orientation") == "vertical"
        var children = [vertical ? col(sides, gap: 3) : row(sides, gap: 4, ["align": "start"])]
        if p.bool("showDifference") ?? false {
            let l = input["left"]?.double("value") ?? 0, r = input["right"]?.double("value") ?? 0
            let s = input["left"] ?? .null
            children.append(caption("Difference " + numbers(p).format(abs(l - r), format(p), unit: s.string("unit"), currency: s.string("currency"))))
        }
        return col(children, gap: 2)
    }

    func keyValue(_ input: JSONValue, _ p: JSONValue) -> Node {
        var children: [Node] = []
        if let t = input.string("title") { children.append(title(t)) }
        children += fieldRows(input.items("fields"), p)
        return col(children, gap: 2)
    }

    func factSheet(_ input: JSONValue, _ p: JSONValue) -> Node {
        let groups = input.items("groups").map { g -> Node in
            var parts: [Node] = []
            if p.bool("showGroupHeadings") ?? true { parts.append(Node("Label", ["value": .text(g.string("heading") ?? "")])) }
            parts += fieldRows(g.items("fields"), p)
            return col(parts, gap: 2)
        }
        return col([title(input.string("title") ?? ""), grid(groups, columns: p.integer("columns") ?? 1, gap: 16)], gap: 3)
    }

    func status(_ input: JSONValue, _ p: JSONValue) -> Node {
        let label = input.string("statusLabel") ?? "", color = statusColor(input.string("status"))
        let indicator: Node = switch p.string("indicator") {
        case "dot"?: row([Node("Box", ["width": .points(8), "height": .points(8), "radius": "full", "background": color]), text(label, ["size": "sm"])], gap: 2)
        case "text"?: text(label, ["weight": "semibold", "color": color])
        default: Node("Badge", ["label": .text(label), "color": color])
        }
        var children = [row([title(input.string("title") ?? ""), Node("Spacer"), indicator], gap: 3, ["wrap": "wrap", "rowGap": 1])]
        if p.bool("showDetail") ?? true, let detail = input.string("detail") { children.append(caption(detail)) }
        return col(children, gap: 2)
    }

    func checklist(_ input: JSONValue, _ p: JSONValue) -> Node {
        let items = input.items("items")
        let states: [String: (icon: String, color: Attr, word: String)] = [
            "complete": ("circle-check", "success", "Complete"), "incomplete": ("circle", "tertiary", "Incomplete"),
            "blocked": ("x-circle", "danger", "Blocked"), "notApplicable": ("minus-circle", "tertiary", "Not applicable"),
        ]
        var children = [title(input.string("title") ?? "")]
        for item in items {
            let state = states[item.string("state") ?? ""] ?? ("circle", "tertiary", "")
            var parts: [Node] = []
            if p.string("indicator") != "text" { parts.append(Node("Icon", ["name": .text(state.icon), "color": state.color])) }
            parts.append(text(item.string("label") ?? "", ["size": "sm", "color": item.string("state") == "notApplicable" ? "tertiary" : "prose"]))
            parts.append(Node("Spacer"))
            if p.string("indicator") == "text" || item.string("state") != "complete" { parts.append(caption(state.word, ["color": state.color])) }
            children.append(row(parts, gap: 2))
        }
        if p.bool("showSummary") ?? false {
            let done = items.filter { $0.string("state") == "complete" }.count
            let counted = items.filter { $0.string("state") != "notApplicable" }.count
            children.append(caption("\(done) of \(counted) complete"))
        }
        return col(children, gap: 2)
    }

    func quotation(_ input: JSONValue, _ p: JSONValue) -> Node {
        var children = [text("\u{201C}" + (input.string("quote") ?? "") + "\u{201D}", ["size": "lg", "italic": true, "textAlign": align(p)])]
        if p.bool("showAttribution") ?? true, let a = input.string("attribution") { children.append(caption("\u{2014} " + a, ["weight": "medium"])) }
        if p.bool("showSource") ?? true, let s = input.string("source") { children.append(caption(s)) }
        return col(children, gap: 2, ["align": align(p)])
    }

    func definition(_ input: JSONValue, _ p: JSONValue) -> Node {
        var children = [title(input.string("term") ?? ""), text(input.string("definition") ?? "", ["size": "sm", "textAlign": align(p)])]
        if p.bool("showContext") ?? true, let c = input.string("context") { children.append(caption(c)) }
        return col(children, gap: 1, ["align": align(p)])
    }

    func callout(_ input: JSONValue, _ p: JSONValue) -> Node {
        let meanings: [String: (Attr, String, String)] = [
            "note": ("info", "Note", "info"), "tip": ("success", "Tip", "lightbulb"), "important": ("discovery", "Important", "star"),
            "warning": ("warning", "Warning", "alert-triangle"), "error": ("danger", "Error", "alert-circle"),
        ]
        let (color, word, icon) = meanings[input.string("meaning") ?? ""] ?? ("info", "Note", "info")
        var body: [Node] = []
        if p.bool("showTitle") ?? true, let t = input.string("title") { body.append(text(t, ["weight": "semibold"])) }
        body.append(text(input.string("message") ?? "", ["size": "sm"]))
        if p.string("indicator") == "bar" {
            return row([Node("Box", ["width": .points(4), "radius": "full", "background": color]), col(body, gap: 1, ["flex": 1])], gap: 3, ["align": "stretch"])
        }
        return col([Node("Badge", ["label": .text(word), "color": color, "iconStart": .text(icon)])] + body, gap: 2, ["align": "start"])
    }

    mutating func figure(_ input: JSONValue, _ p: JSONValue) -> Node {
        var children = [asset(input["asset"] ?? .null, height: 160)]
        if let c = input.string("caption") {
            let node = caption(c)
            if p.string("captionPosition") == "above" { children.insert(node, at: 0) } else { children.append(node) }
        }
        if p.bool("showCredit") ?? true, let credit = input.string("credit") { children.append(caption(credit, ["size": "sm", "color": "tertiary"])) }
        return col(children, gap: 2)
    }

    // MARK: Composites

    func metrics(_ profile: ProfileID, _ input: JSONValue, _ p: JSONValue) -> Node {
        let cards = input.items("metrics").map { panel(scalar($0, p)) }
        let gap = p.double("gap") ?? 12
        if profile == .metricGrid { return grid(cards, columns: p.integer("columns") ?? 2, gap: gap) }
        if p.string("orientation") == "vertical" { return Node("Col", ["gap": .points(gap)], cards) }
        return Node("Row", ["gap": .points(gap), "align": "stretch"], cards.map { var c = $0; c.attributes["flex"] = .number(1); return c })
    }

    mutating func pair(_ sides: [(String, JSONValue?)], vertical: Bool, gap: Double, equal: Bool) throws -> Node {
        let panels = try sides.map { label, slot in col([Node("Label", ["value": .text(label)]), try self.slot(slot ?? .null)], gap: 2) }
        // Grid tracks are equal; flex would share out only the space the contents leave.
        if equal, !vertical { return grid(panels, columns: 2, gap: gap) }
        return Node(vertical ? "Col" : "Row", ["gap": .points(gap), "align": "start"], panels)
    }

    func scorecard(_ input: JSONValue, _ p: JSONValue) -> Node {
        let showDelta = p.bool("showDelta") ?? true
        let f = format(p, default: .decimal), n = numbers(p)
        var header = ["Measure", "Actual", "Target"]
        if showDelta { header.append("Delta") }
        var rows = [Node("Table.Row", ["header": true], header.enumerated().map { i, h in Node("Table.Cell", ["align": i == 0 ? "start" : "end"], [text(h, ["size": "sm"])]) })]
        for s in input.items("scores") {
            let actual = s.double("actual") ?? 0, target = s.double("target") ?? 0, unit = s.string("unit")
            var cells = [Node("Table.Cell", [:], [text(s.string("title") ?? "", ["size": "sm"])]),
                         Node("Table.Cell", ["align": "end"], [text(n.format(actual, f, unit: unit), ["size": "sm", "weight": "semibold"])]),
                         Node("Table.Cell", ["align": "end"], [text(n.format(target, f, unit: unit), ["size": "sm", "color": "secondary"])])]
            if showDelta {
                let d = actual - target
                let good: Bool? = s.string("direction") == "neutral" || d == 0 ? nil : (d > 0) == (s.string("direction") == "higher")
                let label = (d > 0 ? "+" : d < 0 ? "\u{2212}" : "\u{00B1}") + n.format(abs(d), f, unit: unit)
                cells.append(Node("Table.Cell", ["align": "end"], [text(label, ["size": "sm", "color": good.map { $0 ? "success" : "danger" } ?? "secondary"])]))
            }
            rows.append(Node("Table.Row", [:], cells))
        }
        return col([title(input.string("title") ?? ""), Node("Table", [:], rows)], gap: 3)
    }

    mutating func summary(_ input: JSONValue, _ p: JSONValue) throws -> Node {
        let gap = p.double("gap") ?? 12
        var children = [title(input.string("title") ?? "", size: "md")]
        children.append(grid(input.items("metrics").map { panel(scalar($0, p)) }, columns: p.integer("metricColumns") ?? 3, gap: gap))
        let evidence = try input.items("evidence").map { try slot($0) }
        if !evidence.isEmpty { children.append(grid(evidence, columns: min(2, evidence.count), gap: gap)) }
        if p.bool("showConclusion") ?? true, let c = input.string("conclusion") {
            children.append(col([Node("Label", ["value": "Conclusion"]), text(c, ["size": "sm"])], gap: 1))
        }
        return Node("Col", ["gap": .points(gap)], children)
    }

    mutating func profileSheet(_ input: JSONValue, _ p: JSONValue) throws -> Node {
        let gap = p.double("gap") ?? 12
        var names = [title(input.string("name") ?? "", size: "md")]
        if let s = input.string("subtitle") { names.append(caption(s)) }
        var header: Node = col(names, gap: 0.5)
        if let portrait = input["portrait"] {
            let image = asset(portrait, height: 72, width: .points(72), fit: "cover")
            header = p.string("portraitPosition") == "above" ? col([image, header], gap: 2) : row([image, header], gap: 3)
        }
        var children = [header, panel(keyValue(input["identity"] ?? .null, p))]
        let panels = try input.items("panels").map { try slot($0) }
        if !panels.isEmpty { children.append(grid(panels, columns: p.integer("columns") ?? 2, gap: gap)) }
        return Node("Col", ["gap": .points(gap)], children)
    }

    mutating func explanatory(_ input: JSONValue, _ p: JSONValue) throws -> Node {
        let gap = p.double("gap") ?? 12
        let figure = try slot(input["figure"] ?? .null)
        let explanations = Node("Col", ["gap": .points(gap)], try input.items("explanations").map { try slot($0) })
        let body: Node
        switch p.string("explanationPosition") {
        case "leading"?: body = Node("Row", ["gap": .points(gap), "align": "start"], [explanations.flex(1), figure.flex(2)])
        case "trailing"?: body = Node("Row", ["gap": .points(gap), "align": "start"], [figure.flex(2), explanations.flex(1)])
        default: body = Node("Col", ["gap": .points(gap)], [figure, explanations])
        }
        var children = [title(input.string("title") ?? ""), body]
        if p.bool("showCaption") ?? true, let c = input.string("caption") { children.append(caption(c)) }
        return col(children, gap: 3)
    }

    func smallMultiples(_ input: JSONValue, _ p: JSONValue) -> Node {
        let domain = (input["domain"]?.double("minimum") ?? 0, input["domain"]?.double("maximum") ?? 1)
        var children: [Node] = []
        if let t = input.string("title") { children.append(title(t)) }
        let panels = input.items("panels").map { panel(trend($0["data"] ?? .null, p, domain: domain)) }
        children.append(grid(panels, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12))
        return col(children, gap: 3)
    }

    mutating func multiPanel(_ input: JSONValue, _ p: JSONValue) throws -> Node {
        var children: [Node] = []
        if let t = input.string("title") { children.append(title(t)) }
        let mode = p.string("panelLabels") ?? "alphabetic"
        let panels = try input.items("panels").enumerated().map { i, slot -> Node in
            let content = try self.slot(slot)
            let label: String? = switch mode {
            case "ids": slot.string("id")
            case "none": nil
            default: i < 26 ? String(UnicodeScalar(UInt8(65 + i))) : String(i + 1)
            }
            return label.map { col([text($0, ["weight": "bold", "size": "sm"]), content], gap: 1) } ?? content
        }
        children.append(grid(panels, columns: p.integer("columns") ?? 2, gap: p.double("gap") ?? 12))
        if let c = input.string("caption") { children.append(caption(c)) }
        return col(children, gap: 3)
    }

    // MARK: Freeform

    mutating func freeform(_ node: JSONValue, _ p: JSONValue) throws -> Node {
        func gap(_ n: JSONValue) -> Attr { .points(n.double("gap") ?? 12) }
        func alignment(_ n: JSONValue) -> Attr { n.string("align") == "center" ? "center" : n.string("align") == "trailing" ? "end" : "start" }
        func extent(_ key: String) -> Attr { Attr.number(node.double(key) ?? 0) }
        func pair(_ point: JSONValue?) -> String { Attr.number(point?.double("x") ?? 0) + "," + Attr.number(point?.double("y") ?? 0) }
        func shape(_ kind: String, _ attributes: [String: Attr]) -> Node { Node("Shape", attributes.merging(["kind": .text(kind)]) { $1 }) }
        let children = node.items("children")
        switch node.string("kind") {
        case "row"?: return Node("Row", ["gap": gap(node), "align": "start", "justify": alignment(node)], try children.map { try freeform($0, p) })
        case "column"?: return Node("Col", ["gap": gap(node), "align": alignment(node)], try children.map { try freeform($0, p) })
        case "grid"?: return Node("Grid", ["gap": gap(node), "columns": .number(node.double("columns") ?? 2)], try children.map { try freeform($0, p) })
        case "overlay"?:
            var attributes = ["width": extent("width"), "height": extent("height")]
            if p.string("overflow") == "clip" { attributes["clip"] = true }
            return Node("Overlay", attributes, try children.map { child in
                Node("OverlayItem", ["x": .number(child.double("x") ?? 0), "y": .number(child.double("y") ?? 0)], [try freeform(child["node"] ?? .null, p)])
            })
        case "text"?:
            let heading = node.string("role") == "heading"
            return Node(heading ? "Title" : "Text", ["value": .text(node.string("value") ?? ""), "size": "sm", "textAlign": alignment(node)])
        case "divider"?:
            // Drawn in the middle of its thickness, so that a one-point line stays sharp.
            let length: String = Attr.number(node.double("length") ?? 0), vertical = node.string("orientation") == "vertical"
            return shape("line", ["points": .text(vertical ? "0.5,0 0.5,\(length)" : "0,0.5 \(length),0.5"), "strokeWidth": 1, "color": "strong"])
        case "spacer"?: return Node("Spacer", ["minSize": .points(node.double("size") ?? 0), "flex": 0])
        case "rectangle"?: return shape("rectangle", ["width": extent("width"), "height": extent("height"), "cornerRadius": extent("cornerRadius")])
        case "ellipse"?: return shape("ellipse", ["width": extent("width"), "height": extent("height")])
        case "line"?: return shape("line", ["points": .text(pair(node["from"]) + " " + pair(node["to"]))])
        case "polygon"?, "polyline"?: return shape(node.string("kind")!, ["points": .text(node.items("points").map(pair).joined(separator: " "))])
        case "path"?:
            let commands = node.items("commands").map { c -> String in
                let points = [c["control"], c["control1"], c["control2"], c["to"]].compactMap { $0 }
                return ([c.string("op") ?? ""] + points.map(pair)).joined(separator: " ")
            }
            return shape("path", ["d": .text(commands.joined(separator: " "))])
        case "image"?, "graphic"?:
            return asset(node["asset"] ?? .null, height: node.double("height") ?? 120, width: .points(node.double("width") ?? 120), fit: node.string("fit") ?? "contain")
        case "component"?:
            var content = try instance(wire: node["request"] ?? .null)
            content.attributes["width"] = Attr.points(node.double("width") ?? 240).value
            content.attributes["height"] = Attr.points(node.double("height") ?? 120).value
            return content
        default: throw CompositionError(.registry, "unknownFreeformNode")
        }
    }
}

extension Node {
    func flex(_ n: Double) -> Node { var c = self; c.attributes["flex"] = .number(n); return c }
}
