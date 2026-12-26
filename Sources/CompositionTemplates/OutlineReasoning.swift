// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// The forms that place, connect or decide: a portfolio, a chain, reasons, choices, trees from left to right and a process.
extension OutlineGraphic {
    /// The width between two statements of a chain: the longest word that says how they are linked, and an arrow.
    func linkWidth(_ size: Double) -> Double {
        let longest = items.compactMap(\.link).flatMap { $0.split(separator: " ") }.map(\.count).max() ?? 0
        return min(120, max(44, (Double(longest) * size * 0.6 + 16).rounded()))
    }
    func reasonsWidth(_ width: Double) -> Double { ((width - Measure.arrow - 16) * 0.58).rounded() }
    /// The options side by side: as many as the question with the most has.
    var optionColumns: Int { Dictionary(grouping: items) { $0.row ?? "" }.values.map(\.count).max() ?? 1 }
    /// The room between two levels of a tree, for its lines and the sign on them.
    var treeLink: Double { form == .drivers ? 52 : 32 }
    func treeColumn(_ width: Double) -> Double { columnWidth(roots.map(\.depth).max() ?? 1, width, gap: treeLink) }
}

extension OutlineGraphic.Drawing {
    private typealias Measure = OutlineGraphic.Measure
    private var language: String { NumberText(locale: graphic.locale).language }
    private func arrow(_ name: String) -> Node { Node("Icon", ["name": .text(name), "size": "md", "color": "secondary"]) }

    // MARK: Portfolio

    /// A place in the plot that is taken by a mark or by words.
    private struct Area {
        var x: Double, y: Double, width: Double, height: Double
        func meets(_ other: Area) -> Bool { x < other.x + other.width && other.x < x + width && y < other.y + other.height && other.y < y + height }
        func isInside(_ width: Double, _ height: Double) -> Bool { x >= 2 && y >= 2 && x + self.width <= width - 2 && y + self.height <= height - 2 }
    }

    /// The marks in their field. `inside` has the names at the marks, the others have numbers there and a list.
    var portfolio: Node? {
        let isNamed = attempt.arrangement == .inside, isBelow = attempt.arrangement == .rows, names = isBelow ? 0 : 84.0
        let wide = (attempt.arrangement == .beside ? (width - names) * 0.6 : width - names).rounded(), high = min(420, max(220, wide * 0.6)).rounded()
        let items = graphic.items, largest = items.compactMap(\.size).max()
        let most = largest == nil ? (isNamed ? 7 : 11) : min(28, wide * 0.07)
        /// The area shows the size. A mark that would be too small to see gets a radius of 2.5 points.
        let radii = items.map { item in item.size.map { max(2.5, most * ($0 / (largest ?? 1)).squareRoot()) } ?? most }
        let inset = most + 4
        let centers = items.map { (x: inset + ($0.place?.x ?? 0) / 100 * (wide - 2 * inset), y: high - inset - ($0.place?.y ?? 0) / 100 * (high - 2 * inset)) }
        let marks = items.indices.map { Area(x: centers[$0].x - radii[$0], y: centers[$0].y - radii[$0], width: 2 * radii[$0], height: 2 * radii[$0]) }
        let line = attempt.size * 1.42
        /// More than any text of so many letters needs, because the real width is only known once the text is laid out.
        func room(_ text: String) -> Double { Double(text.count) * attempt.size * 0.62 + 6 }

        var canvas = Canvas(width: wide, height: high), taken: [Area] = []
        if graphic.zones.isEmpty {
            canvas.add(Node("Box", ["width": .points(wide), "height": .points(high), "radius": "md", "background": "surface-secondary"]), 0, 0)
        } else {
            let slot = ((wide - 4) / 2, (high - 4) / 2)
            for (index, zone) in graphic.zones.enumerated() {
                let isRight = index % 2 == 1, isLower = index > 1, stands = zone == graphic.highlight, x = isRight ? slot.0 + 4 : 0, y = isLower ? slot.1 + 4 : 0
                canvas.add(Node("Box", ["width": .points(slot.0), "height": .points(slot.1), "radius": "md", "background": stands ? "accent-22" : "surface-secondary"]), x, y)
                let within = slot.0 - 16, lines = (room(zone) / within).rounded(.up), tall = lines * line, top = isLower ? high - 6 - tall : 6
                let text = Node("Text", ["value": .text(DataTable.literal(zone)), "size": .text(attempt.sizeName), "weight": stands ? "semibold" : "regular", "textAlign": isRight ? "end" : "start"].merging(stands ? [:] : ["color": "secondary"]) { $1 })
                canvas.add(Node("Box", ["width": .points(within), "height": .points(tall), "justify": isLower ? "end" : "start"], [text]), x + 8, top)
                let used = min(within, room(zone))
                taken.append(Area(x: isRight ? wide - 8 - used : 8, y: top, width: used, height: tall))
            }
        }
        // Large marks lie below small ones, so that none disappears.
        let order = items.indices.sorted { (radii[$0], $1) > (radii[$1], $0) }
        for index in order {
            canvas.add(Node("Shape", ["kind": "ellipse", "width": .points(2 * radii[index]), "height": .points(2 * radii[index]), "fill": "accent-40", "color": "accent-100", "strokeWidth": 1.5]), marks[index].x, marks[index].y)
        }
        // The marks with the least room around them come first.
        func neighbours(_ index: Int) -> Int { centers.filter { abs($0.x - centers[index].x) < wide * 0.2 && abs($0.y - centers[index].y) < high * 0.15 }.count }
        for index in items.indices.sorted(by: { (neighbours($0), $1) > (neighbours($1), $0) }) {
            let text = isNamed ? items[index].title ?? "" : "\(index + 1)", w = isNamed ? room(text) : text.count > 1 ? 22.0 : 16, h = isNamed ? line : 18.0
            let c = centers[index], r = radii[index]
            var places = [Area(x: c.x + r + 4, y: c.y - h / 2, width: w, height: h), Area(x: c.x - r - 4 - w, y: c.y - h / 2, width: w, height: h),
                          Area(x: c.x - w / 2, y: c.y - r - 1 - h, width: w, height: h), Area(x: c.x - w / 2, y: c.y + r + 1, width: w, height: h)]
            let own = Area(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            if !isNamed, r >= 10 { places.insert(own, at: 0) }
            let others = items.indices.filter { $0 != index }.map { marks[$0] }
            func isFree(_ place: Area, _ against: [Area]) -> Bool { place.isInside(wide, high) && !against.contains(where: place.meets) }
            // A name at its own field is easier to read than one across the line between two.
            func isHome(_ place: Area) -> Bool { graphic.zones.isEmpty || (place.x + place.width / 2 < wide / 2) == (c.x < wide / 2) && (place.x < wide / 2) == (place.x + place.width < wide / 2) }
            let open = places.indices.filter { isFree(places[$0], taken + others) }, free = open.first { isHome(places[$0]) } ?? open.first
            // Names need a free place. A number may lie on another mark, but never on another number.
            guard let place = free.map({ places[$0] }) ?? (isNamed ? nil : places.first { isFree($0, taken) } ?? own) else { return nil }
            taken.append(place)
            let align: Attr = !isNamed || place.x == places[2].x ? "center" : place.x < c.x ? "end" : "start"
            canvas.add(Node("Box", ["width": .points(place.width), "height": .points(place.height), "justify": "center"], [
                Node("Text", ["value": .text(DataTable.literal(text)), "size": isNamed ? .text(attempt.sizeName) : "xs", "weight": isNamed ? "regular" : "semibold", "textAlign": align]),
            ]), place.x, place.y)
        }

        let x = graphic.axes[0], y = graphic.axes[1]
        func end(_ text: String, _ align: Attr, bold: Bool = false) -> Node {
            Node("Box", ["flex": 1], [Node("Text", ["value": .text(DataTable.literal(text)), "size": .text(attempt.sizeName), "weight": bold ? "semibold" : "regular", "textAlign": align].merging(bold ? [:] : ["color": "secondary"]) { $1 })])
        }
        let area = graphic.sizeName.map { name in
            words(DataTable.word(language, "Area of the circles: ", de: "Fläche der Kreise: ", fr: "Aire des cercles\u{A0}: ") + name, color: "secondary")
        }
        let list = items.enumerated().map { index, item in
            Node("Row", ["gap": .points(8), "align": "start"], [number(index), Node("Box", ["flex": 1, "padding": .literal(.object([("top", .string("2px"))]))], [statement(item)])])
        }
        guard !isBelow else {
            let up = DataTable.word(language, "\(y.title): \(y.high) at the top, \(y.low) at the bottom", de: "\(y.title): oben \(y.high), unten \(y.low)", fr: "\(y.title)\u{A0}: \(y.high) en haut, \(y.low) en bas")
            let along = DataTable.word(language, "\(x.title): \(x.low) on the left, \(x.high) on the right", de: "\(x.title): links \(x.low), rechts \(x.high)", fr: "\(x.title)\u{A0}: \(x.low) à gauche, \(x.high) à droite")
            return stacked([words(up, color: "secondary"), canvas.node, words(along, color: "secondary")] + [area].compactMap { $0 } + [stacked(list)])
        }
        let side = Node("Col", ["gap": 0, "width": .points(names), "height": .points(high), "justify": "between", "padding": .literal(.object([("right", .string("8px"))]))], [
            words(y.high, color: "secondary"), words(y.title, bold: true), words(y.low, color: "secondary"),
        ])
        let below = Node("Box", ["padding": .literal(.object([("left", .string("\(Int(names))px"))]))], [Node("Row", ["gap": .points(8), "align": "start"], [end(x.low, "start"), end(x.title, "center", bold: true), end(x.high, "end")])])
        let plot = stacked([Node("Row", ["gap": 0, "align": "start"], [side, canvas.node]), below] + [area.map { Node("Box", ["padding": .literal(.object([("left", .string("\(Int(names))px"))]))], [$0]) }].compactMap { $0 }, gap: 6)
        guard !isNamed else { return plot }
        return Node("Row", ["gap": .points(20), "align": "start"], [Node("Box", ["width": .points(names + wide)], [plot]), Node("Box", ["flex": 1], [stacked(list, gap: 10)])])
    }

    // MARK: Chain and reasons

    var chain: Node {
        let link = graphic.linkWidth(attempt.size), wide = graphic.columnWidth(graphic.items.count, width, gap: link), last = graphic.items.count - 1
        return Node("Row", ["gap": 0, "align": "stretch"], graphic.items.enumerated().flatMap { index, item -> [Node] in
            let card = box([statement(item)], width: wide, background: index == last ? "accent-30" : "surface-secondary", padding: 12)
            guard index > 0 else { return [card] }
            return [Node("Box", ["width": .points(link), "justify": "center", "align": "center", "padding": .literal(.object([("x", .string("4px"))]))],
                         [item.link.map { words($0, centered: true) }, arrow("arrow-right")].compactMap { $0 }), card]
        })
    }

    var chainRows: Node {
        let last = graphic.items.count - 1
        return stacked(graphic.items.enumerated().flatMap { index, item -> [Node] in
            let own = card([statement(item)], background: index == last ? "accent-30" : "surface-secondary")
            guard index > 0 else { return [own] }
            return [Node("Row", ["gap": .points(8), "align": "center", "padding": .literal(.object([("left", .string("12px"))]))], [arrow("arrow-down")] + (item.link.map { [Node("Box", ["flex": 1], [words($0)])] } ?? [])), own]
        }, gap: 6)
    }

    var reasons: Node {
        let left = graphic.reasonsWidth(width), right = width - left - Measure.arrow - 16
        return Node("Row", ["gap": 0, "align": "stretch"], [
            Node("Box", ["width": .points(left)], [stacked(graphic.items.map { card([statement($0)]) })]),
            // A line along all reasons, and one arrow: they carry the conclusion together.
            Node("Box", ["width": .points(16), "padding": .literal(.object([("left", .string("8px"))]))], [Node("Box", ["width": .points(2), "flex": 1, "background": "border-strong"])]),
            Node("Box", ["width": .points(Measure.arrow), "justify": "center", "align": "center"], [arrow("arrow-right")]),
            Node("Box", ["width": .points(right), "justify": "center"], [box([words(graphic.conclusion ?? "", bold: true)], width: right, background: "accent-30", padding: 16)]),
        ])
    }

    var reasonRows: Node {
        stacked(graphic.items.map { card([statement($0)]) } + [
            Node("Box", ["padding": .literal(.object([("left", .string("12px"))]))], [arrow("arrow-down")]), card([words(graphic.conclusion ?? "", bold: true)], background: "accent-30"),
        ])
    }

    // MARK: Choices

    /// The words of an option; a chosen one has a sign as well, so that it doesn't depend on its color.
    private func option(_ item: OutlineGraphic.Item) -> Node {
        guard item.isChosen else { return words(item.text ?? "") }
        return Node("Row", ["gap": .points(8), "align": "center"], [Node("Icon", ["name": "check", "size": "sm"]), Node("Box", ["flex": 1], [words(item.text ?? "", bold: true)])])
    }

    var choices: Node {
        let names = graphic.matrixNames(width), slot = graphic.columnWidth(graphic.optionColumns, width - names - 4, gap: 4)
        return stacked(graphic.aspects(of: graphic.items).map { row in
            Node("Row", ["gap": .points(4), "align": "stretch"], [Node("Box", ["width": .points(names), "padding": .literal(.object([("y", .string("10px")), ("right", .string("8px"))])), "justify": "center"], [words(row, bold: true)])]
                + graphic.items.filter { $0.row == row }.map { box([option($0)], width: slot, background: $0.isChosen ? "accent-40" : "surface-secondary") })
        }, gap: 4)
    }

    var choiceRows: Node {
        stacked(graphic.aspects(of: graphic.items).map { row in
            stacked([words(row, bold: true)] + graphic.items.filter { $0.row == row }.map {
                Node("Box", ["padding": .points(10), "radius": "md", "background": $0.isChosen ? "accent-40" : "surface-secondary"], [option($0)])
            }, gap: 4)
        }, gap: 14)
    }

    // MARK: Trees from left to right

    private func answer(_ item: OutlineGraphic.Item) -> Node? {
        item.answer.map { answer in
            switch answer {
            case .yes: Node("Icon", ["name": "circle-check", "size": "md", "color": "success"])
            case .no: Node("Icon", ["name": "circle-x", "size": "md", "color": "danger"])
            case .open: Node("Icon", ["name": "circle", "size": "md", "color": "secondary"])
            }
        }
    }

    /// A driver with its value, or a question with its answer.
    private func branchWords(_ item: OutlineGraphic.Item) -> Node {
        var shown = item
        if graphic.form == .drivers { shown.text = item.value }
        guard let sign = answer(item) else { return statement(shown) }
        return Node("Row", ["gap": .points(8), "align": "center"], [Node("Box", ["flex": 1], [statement(shown)]), sign])
    }

    private func sign(_ combine: OutlineGraphic.Combine) -> Node {
        Node("Box", ["width": .points(24), "height": .points(24), "radius": "full", "background": "surface", "border": Self.outline, "justify": "center", "align": "center"],
             [Node("Text", ["value": .text(combine.sign), "size": "sm", "weight": "semibold", "textAlign": "center"])])
    }

    private func ground(_ level: Int) -> Attr { level == 0 ? "accent-30" : level == 1 && (graphic.roots.map(\.depth).max() ?? 1) > 2 ? "accent-14" : "surface-secondary" }

    var tree: Node? {
        let roots = graphic.roots, link = graphic.treeLink, wide = graphic.treeColumn(width), height = attempt.height, pitch = height + 10
        let leaves = roots.reduce(0) { $0 + $1.leaves }
        var canvas = Canvas(width: width, height: Double(leaves) * pitch - 10)
        /// Draws a branch from the row `first` on and returns the middle of its card.
        func draw(_ branch: OutlineGraphic.Branch, first: Int, level: Int) -> Double {
            var next = first
            let beside = branch.children.map { child -> Double in defer { next += child.leaves }; return draw(child, first: next, level: level + 1) }
            let y = beside.isEmpty ? Double(first) * pitch + height / 2 : (beside[0] + beside[beside.count - 1]) / 2, x = Double(level) * (wide + link)
            if !beside.isEmpty {
                let bar = x + wide + link / 2
                canvas.line([(x + wide, y), (bar, y)], color: "border-strong", 1.5)
                if beside.count > 1 { canvas.line([(bar, beside[0]), (bar, beside[beside.count - 1])], color: "border-strong", 1.5) }
                for child in beside { canvas.line([(bar, child), (x + wide + link, child)], color: "border-strong", 1.5) }
                if let combine = branch.item.combine { canvas.add(sign(combine), bar - 12, y - 12) }
            }
            canvas.add(cell([branchWords(branch.item)], wide, height, padding: .points(Measure.padding), background: ground(level)), x, y - height / 2)
            return y
        }
        var first = 0
        for root in roots { _ = draw(root, first: first, level: 0); first += root.leaves }
        return canvas.node
    }

    var treeRows: Node {
        func rows(_ branch: OutlineGraphic.Branch, _ level: Int) -> Node {
            let own = card([branchWords(branch.item)], background: ground(level))
            guard !branch.children.isEmpty else { return own }
            return stacked([own, guided(branch.children.enumerated().flatMap { index, child in
                (index > 0 ? [branch.item.combine.map(sign)] : []).compactMap { $0 } + [rows(child, level + 1)]
            }, gap: 6)], gap: 6)
        }
        return stacked(graphic.roots.map { rows($0, 0) })
    }

    // MARK: Process

    var process: Node? {
        let steps = graphic.items.filter { !$0.isSupport }, gap = 4.0, tip = Measure.tip, wide = graphic.columnWidth(steps.count, width, gap: gap), height = attempt.height
        var canvas = Canvas(width: width, height: height)
        for (index, item) in steps.enumerated() {
            let x = Double(index) * (wide + gap), notch = index == 0 ? [] : [(x + tip, height / 2)]
            canvas.polygon([(x, 0), (x + wide - tip, 0), (x + wide, height / 2), (x + wide - tip, height), (x, height)] + notch, fill: "accent-22")
            canvas.add(cell([statement(item)], wide - 2 * tip - 8, height, padding: .literal(.object([("y", .string("8px"))]))), x + (index == 0 ? 12 : tip + 8), 0)
        }
        return stacked([canvas.node] + graphic.items.filter(\.isSupport).map { card([statement($0, centered: true)]) }, gap: 6)
    }

    var processRows: Node {
        let steps = graphic.items.filter { !$0.isSupport }.enumerated().map { index, item in
            card([Node("Row", ["gap": .points(10), "align": "start"], [number(index, background: "surface"), Node("Box", ["flex": 1], [statement(item)])])], background: "accent-22")
        }
        let carries = words(DataTable.word(language, "Carries all steps", de: "Trägt alle Schritte", fr: "Porte toutes les étapes"), color: "secondary")
        return stacked(steps + [Node("Box", ["padding": .literal(.object([("top", .string("4px"))]))], [carries])] + graphic.items.filter(\.isSupport).map { card([statement($0)]) })
    }
}
