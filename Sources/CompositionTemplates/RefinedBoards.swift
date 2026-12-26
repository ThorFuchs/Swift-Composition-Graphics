// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

// Boards, plans, journeys and tables in ``ProfileTemplates/Finish/refined``: soft areas in place of
// frames, and color only where it says something.

extension KanbanBoard {
    var refined: Node {
        let language = NumberText(locale: locale).language
        let trays = columns.map { name in
            let cards = cards.filter { $0.column == name }
            let heading = Node("Row", ["gap": 2, "align": "start", "padding": .literal(.object([("x", .string("6px")), ("top", .string("4px"))]))], [
                Self.words(name, ["size": "sm", "weight": "semibold", "flex": 1]),
                Node("Text", ["value": .text(String(cards.count)), "size": "sm", "color": "tertiary"]),
            ])
            return Node("Col", ["gap": 2, "padding": .points(8), "radius": "xl", "background": "surface-secondary"],
                        [heading] + cards.map { Self.softCard($0, language) })
        }
        let board = Node("Grid", ["columns": .number(Double(columns.count)), "gap": .points(Self.gap)], trays)
        guard let title else { return board }
        return Node("Col", ["gap": 4], [Self.words(title, ["weight": "semibold"]), board])
    }

    private static func softCard(_ card: Card, _ language: String) -> Node {
        var parts = [words(card.card, ["size": "sm"])]
        if let priority = card.priority {
            let color: Attr = switch priority { case .veryHigh: "danger"; case .high: "warning"; case .low, .veryLow: "secondary" }
            parts.append(Node("Badge", ["label": .text(word(priority, language)), "color": color]))
        }
        // Side by side while both fit, one below the other in a narrow column.
        let facts = [card.ticket, card.assignee].compactMap { $0 }
        if !facts.isEmpty {
            parts.append(Node("Row", ["wrap": "wrap", "gap": 2, "rowGap": 0, "justify": "between"],
                              facts.map { Node("Caption", ["value": .text(DataTable.literal($0)), "size": "sm"]) }))
        }
        // A light card on the gray tray, and a lighter gray one in the dark.
        let area = Attr.literal(.object([("light", .string("surface")), ("dark", .string("surface-tertiary"))]))
        return Node("Col", ["gap": 1.5, "align": "stretch", "padding": .points(10), "radius": "lg", "background": area], parts)
    }
}

extension GanttChart {
    func refined(width: Double) -> Node {
        let language = NumberText(locale: locale).language
        let longest = tasks.map(\.task.count).max() ?? 0
        let names = min(max(Double(longest) * 7.5 + (tasks.contains(where: \.critical) ? 32 : 20), 72), (width * 0.38).rounded())
        let scale = Scale(first: tasks.map(\.first).min()!, last: tasks.map(\.last).max()!, width: width - names)
        let stated = tasks.contains { $0.state != nil }

        var rows = scale.header(language).map { Node("Row", ["gap": 0, "align": "stretch"], [Self.box(names)] + $0) }
        for (index, task) in tasks.enumerated() {
            if let section = task.section, index == 0 || tasks[index - 1].section != section {
                let heading = Node("Box", ["width": .points(names), "padding": .literal(.object([("top", .string("14px")), ("bottom", .string("3px")), ("right", .string("8px"))]))], [
                    Self.words(section, ["size": "sm", "weight": "semibold"]),
                ])
                rows.append(Node("Row", ["gap": 0, "align": "stretch"], [heading] + scale.row([])))
            }
            var name = Self.words(task.task, ["size": "sm", "color": task.section == nil ? "prose" : "secondary"])
            if task.critical {
                // The dot stays where the bar is gray. A long name goes on below its first line, beside the dot.
                let dot = Node("Box", ["size": .points(6), "radius": "full", "background": "red-500", "margin": Context.space(top: 7)])
                // A word that is wider than the column is broken, and the dot keeps its place beside it.
                if Double(task.task.split(separator: " ").map(\.count).max() ?? 0) * 7.5 > names - 24 { name = Node("Box", ["width": .points(names - 24)], [name]) }
                name = Node("Row", ["gap": 1.5, "align": "start"], [name, dot])
            }
            name = Node("Box", ["width": .points(names), "padding": .literal(.object([("right", .string("12px")), ("y", .string("5px"))]))], [name])
            rows.append(Node("Row", ["gap": 0, "align": "stretch"], [name] + scale.row(marks(task, scale, stated: stated, language, refined: true))))
        }
        var parts = [Node("Col", ["gap": 0], rows)]
        if let title { parts.insert(Self.words(title, ["weight": "semibold"]), at: 0) }
        if let key = key(stated: stated, language) { parts.append(key) }
        return Node("Col", ["gap": 4], parts)
    }

    /// Finished work is gray, current work strong and open work pale. What is critical is red until it is finished. Only a bar without a state among bars with one is empty.
    private static func paint(_ state: State?, critical: Bool, plain: Bool) -> [String: Attr] {
        func shades(_ hue: String) -> Attr { .literal(.object([("light", .string(hue + "-200")), ("dark", .string(hue + "-800"))])) }
        return switch state {
        case .done?: ["fill": "strong", "strokeWidth": 0]
        case .active?: ["fill": critical ? "red-500" : "blue", "strokeWidth": 0]
        case .open?: ["fill": shades(critical ? "red" : "blue"), "strokeWidth": 0]
        case nil where plain: ["fill": critical ? "red-500" : "blue", "strokeWidth": 0]
        case nil: ["fill": "surface", "color": critical ? "red-500" : "strong", "strokeWidth": 1.5]
        }
    }

    static func softBar(_ state: State?, critical: Bool, stated: Bool, width: Double, alt: String?) -> Node {
        var attributes = paint(state, critical: critical, plain: !stated)
        attributes.merge(["kind": "rectangle", "width": .points(width), "height": .points(barHeight), "cornerRadius": .points(min(5, width / 2))]) { $1 }
        if let alt { attributes["alt"] = .text(alt) }
        return Node("Shape", attributes)
    }

    /// A diamond with round corners.
    static func softDiamond(_ state: State?, critical: Bool, alt: String?) -> Node {
        var attributes = state == nil ? ["fill": critical ? "red-500" : "prose", "strokeWidth": 0] : paint(state, critical: critical, plain: true)
        attributes.merge(["kind": "path", "d": "M5.6 1.4Q7 0 8.4 1.4L12.6 5.6Q14 7 12.6 8.4L8.4 12.6Q7 14 5.6 12.6L1.4 8.4Q0 7 1.4 5.6Z"]) { $1 }
        if let alt { attributes["alt"] = .text(alt) }
        return Node("Shape", attributes)
    }

    private func key(stated: Bool, _ language: String) -> Node? {
        let critical = tasks.contains(where: \.critical)
        guard stated || critical else { return nil }
        func swatch(_ state: State?, critical: Bool = false, stated: Bool = true) -> Node { Self.softBar(state, critical: critical, stated: stated, width: 14, alt: nil) }
        var entries: [(Node, String)] = State.allCases.filter { state in tasks.contains { $0.state == state } }.map { (swatch($0), Self.word($0, language)) }
        if stated, tasks.contains(where: { !$0.isMilestone && $0.state == nil }) {
            entries.append((swatch(nil), DataTable.word(language, "Not stated", de: "Ohne Angabe", fr: "Non précisé")))
        }
        if critical { entries.append((swatch(nil, critical: true, stated: false), Self.criticalWord(language))) }
        if tasks.contains(where: \.isMilestone) {
            entries.append((Self.softDiamond(nil, critical: false, alt: nil), DataTable.word(language, "Milestone", de: "Meilenstein", fr: "Jalon")))
        }
        return Node("Row", ["wrap": "wrap", "gap": 4, "rowGap": 1], entries.map { sample, word in
            Node("Row", ["gap": 1.5, "align": "center"], [sample, Node("Caption", ["value": .text(word)])])
        })
    }
}

extension UserJourney {
    private static let headingHeight = 30.0, headingLine = 18.0, step = 22.0, face = 12.0

    func refined(width: Double) -> Node {
        let language = NumberText(locale: locale).language
        // A step is wide enough for the longest word of its texts, as far as that is not very long.
        let texts: [String] = steps.flatMap { (step: Step) -> [String] in [step.step] + step.actors }
        let longest = texts.flatMap { (text: String) -> [Int] in text.split(separator: " ").map(\.count) }.max() ?? 0
        let narrowest = min(max(Self.minimumStepWidth, Double(longest) * 7.6 + Self.gap), max(160, Self.minimumStepWidth), width - Self.scaleWidth)
        let count = stepsInBand(width: width, stepWidth: narrowest)
        let stepWidth = (width - Self.scaleWidth) / Double(count)
        var parts = stride(from: 0, to: steps.count, by: count).map { softBand($0..<min($0 + count, steps.count), stepWidth, language) }
        if let title { parts.insert(Self.words(title, ["weight": "semibold"]), at: 0) }
        return Node("Col", ["gap": 5], parts)
    }

    private func softBand(_ range: Range<Int>, _ stepWidth: Double, _ language: String) -> Node {
        let labels = steps[range].flatMap { step in
            [Node("Col", ["width": .points(stepWidth - Self.gap), "gap": 0.5], [Self.words(step.step, ["size": "sm", "textAlign": "center"])]
                  + (step.actors.isEmpty ? [] : [Node("Caption", ["value": .text(step.actors.map(DataTable.literal).joined(separator: ", ")), "size": "sm", "textAlign": "center"])])),
             GanttChart.box(Self.gap)]
        }
        return Node("Col", ["gap": 2], [
            softCurve(range, stepWidth, language),
            Node("Row", ["gap": 0, "align": "start"], [GanttChart.box(Self.scaleWidth)] + labels),
        ])
    }

    /// The lines that `text` takes in `room` points, rather one too many than one too few.
    private static func lines(_ text: String, _ room: Double) -> Int {
        var lines = 1, used = 0.0
        for word in text.split(separator: " ") {
            let wide = Double(word.count) * 7.6
            if used > 0, used + 4 + wide > room { lines += 1; used = 0 }
            used += (used > 0 ? 4 : 0) + wide
            // A word that is wider than its place is broken.
            while used > room { lines += 1; used -= room }
        }
        return lines
    }

    /// The phases as soft areas, and the faces at their heights on them.
    private func softCurve(_ range: Range<Int>, _ stepWidth: Double, _ language: String) -> Node {
        // The names of the phases wrap, so the curve starts below the one with the most lines.
        var lines = 1, start = range.lowerBound
        while start < range.upperBound {
            let end = steps[start..<range.upperBound].firstIndex { $0.section != steps[start].section } ?? range.upperBound
            lines = max(lines, Self.lines(steps[start].section, Double(end - start) * stepWidth - Self.gap - 24))
            start = end
        }
        let width = Self.scaleWidth + Double(range.count) * stepWidth, top = Self.headingHeight + Double(lines - 1) * Self.headingLine + Self.face + 4
        let height = top + 4 * Self.step + Self.face + 12
        func y(_ score: Int) -> Double { top + Double(5 - score) * Self.step }
        func center(_ index: Int) -> (x: Double, y: Double) {
            (Self.scaleWidth + (Double(index - range.lowerBound) + 0.5) * stepWidth - Self.gap / 2, y(steps[index].score))
        }
        func at(_ x: Double, _ y: Double, _ node: Node) -> Node { Node("OverlayItem", ["x": .number(x), "y": .number(y)], [node]) }

        var items: [Node] = [], first = range.lowerBound
        while first < range.upperBound {
            var end = first + 1
            while end < range.upperBound, steps[end].section == steps[first].section { end += 1 }
            let x = Self.scaleWidth + Double(first - range.lowerBound) * stepWidth, length = Double(end - first) * stepWidth - Self.gap
            items.append(at(x, 0, Node("Box", ["width": .points(length), "height": .points(height), "radius": "xl", "background": Context.soft])))
            items.append(at(x, 0, Node("Box", ["width": .points(length), "padding": .literal(.object([("x", .string("12px")), ("top", .string("9px"))]))], [
                Self.words(steps[first].section, ["size": "sm", "weight": "semibold"]),
            ])))
            first = end
        }
        for (score, word) in [(5, DataTable.word(language, "Good", de: "Gut", fr: "Bien")), (1, DataTable.word(language, "Bad", de: "Schlecht", fr: "Mal"))] {
            items.append(at(0, y(score) - 8, Node("Caption", ["value": .text(word), "size": "sm", "maxLines": 1])))
        }
        // The curve runs on to the edge where the journey continues in another band.
        var points = range.map(center)
        if range.lowerBound > 0 {
            points.insert((points[0].x - (stepWidth - Self.gap) / 2, (y(steps[range.lowerBound - 1].score) + points[0].y) / 2), at: 0)
        }
        if range.upperBound < steps.count, let last = points.last {
            points.append((last.x + (stepWidth - Self.gap) / 2, (y(steps[range.upperBound].score) + last.y) / 2))
        }
        if points.count > 1 {
            // Level at every face, so that the curve never rises above a better or falls below a worse one.
            var path = "M\(points[0].x) \(points[0].y)"
            for (a, b) in zip(points, points.dropFirst()) {
                let middle = (a.x + b.x) / 2
                path += "C\(middle) \(a.y) \(middle) \(b.y) \(b.x) \(b.y)"
            }
            items.append(at(0, 0, Node("Shape", ["kind": "path", "d": .text(path), "color": "strong", "strokeWidth": 2])))
        }
        for index in range {
            let point = center(index)
            items += Self.fullFace(steps[index], language).map { at(point.x, point.y, $0) }
        }
        return Node("Overlay", ["width": .points(width), "height": .points(height)], items)
    }

    /// A colored face around the origin. Its mouth, its height and its color say the same.
    private static func fullFace(_ step: Step, _ language: String) -> [Node] {
        let color: Attr = switch step.score { case 1: "red-500"; case 2: "orange-500"; case 3: "gray-500"; default: "green-500" }
        let bend = Double(step.score - 3) * 3, mouth = 4.4 - bend / 3
        let alt = "\(step.step): " + DataTable.word(language, "\(step.score) of 5", de: "\(step.score) von 5", fr: "\(step.score) sur 5")
        func circle(_ x: Double, _ y: Double, _ r: Double) -> String { "M\(x - r) \(y)A\(r) \(r) 0 1 1 \(x + r) \(y)A\(r) \(r) 0 1 1 \(x - r) \(y)Z" }
        return [
            Node("Shape", ["kind": "path", "d": .text(circle(0, 0, face)), "fill": color, "strokeWidth": 0, "alt": .text(alt)]),
            Node("Shape", ["kind": "path", "d": .text(circle(-3.9, -2.8, 1.5) + circle(3.9, -2.8, 1.5)), "fill": "white", "strokeWidth": 0]),
            Node("Shape", ["kind": "path", "d": .text("M-5 \(mouth)Q0 \(mouth + bend) 5 \(mouth)"), "color": "white", "strokeWidth": 1.8]),
        ]
    }
}

extension DataTable {
    /// Quiet headings, and lines only where a new group of rows begins. A table without groups has a line below every row.
    var refined: Node {
        let indices = columns.prefix(while: \.isIndex).count
        var rows = body(indices)
        if indices > 1 {
            for row in rows.indices.dropFirst() where cells[row][0] == cells[row - 1][0] { rows[row].attributes["divider"] = Attr.literal(.bool(false)).value }
        }
        var children: [Node] = []
        if let title { children.append(Node("Text", ["value": .text(Self.literal(title)), "weight": "semibold"])) }
        children.append(Node("Table", ["rowGap": .points(14), "columnGap": .points(16)], headings + rows))
        if let note { children.append(Node("Caption", ["value": .text(Self.literal(note)), "size": "sm", "color": "tertiary"])) }
        return Node("Col", ["gap": 4, "width": "100%"], children)
    }
}
