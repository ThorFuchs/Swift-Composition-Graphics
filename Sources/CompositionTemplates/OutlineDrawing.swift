// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

extension OutlineGraphic {
    /// The widths and gaps of the drawings, in points.
    enum Measure {
        static let gap = 12.0, padding = 10.0, hub = 56.0, spoke = 34.0, card = 210.0, arrow = 40.0, link = 22.0, portrait = 40.0, icon = 32.0, level = 84.0, tip = 14.0, subject = (width: 172.0, height: 52.0)
    }

    /// The heights to try for cards or levels that share one; `[0]` where each follows its text, nil without room.
    func heights(_ arrangement: Arrangement, _ size: Double, _ width: Double) -> [Double]? {
        /// The fewest lines that `text` can take. The real number is only known once the text is laid out.
        func lines(_ text: String?, _ room: Double) -> Double { text.map { max(1, (Double($0.count) * size * 0.4 / max(room, 1)).rounded(.up)) } ?? 0 }
        func ladder(_ room: Double, extra: Double, atMost limit: Double, of items: [Item]? = nil) -> [Double]? {
            let items = items ?? self.items
            let least = items.map { (lines($0.title, room) + lines($0.text, room) + lines($0.role, room) + lines($0.value, room)) * size * 1.3 }.max() ?? 0
            let steps = Array(stride(from: ((least + extra) / 6).rounded(.down) * 6, through: limit, by: 6))
            return steps.isEmpty ? nil : steps
        }
        /// Columns whose texts are long and narrow are hard to read, so they count as having no room.
        func columns(_ room: Double, atLeast least: Double) -> [Double]? {
            room >= least && items.allSatisfy { lines($0.text, room) <= 9 } ? [0] : nil
        }
        switch (form, arrangement) {
        case (_, .rows): return [0]
        case (.pyramid, .inside): return ladder(width * 0.5, extra: 16, atMost: 96)
        case (.pyramid, _), (.rings, _):
            let room = width - figure(width) - 28
                        // A figure that is much higher than wide no longer looks like a pyramid or like rings.
            return room >= 130 ? ladder(room, extra: 16, atMost: min(260, figure(width) * 2 / Double(items.count))) : nil
        case (.hub, _), (.cycle, _):
            let card = radialCard(width)
            return card >= 116 ? ladder(card - 20, extra: hasBars ? 36 : hasIcons ? 26 + Measure.icon : 20, atMost: 200 + (hasIcons ? Measure.icon + 6 : 0)) : nil
        case (.organization, .hanging):
            let tops = hangingColumns.count
            return columns(columnWidth(tops, width - levelRoom), atLeast: 104)
        case (.organization, _):
            let card = columnWidth(roots.reduce(0) { $0 + $1.leaves }, width - levelRoom)
            return card >= 76 ? ladder(card - 16, extra: 16, atMost: 170) : nil
        case (.blocks, _):
            let card = columnWidth(roots.reduce(0) { $0 + $1.leaves }, width, gap: 4)
            return card >= 64 ? ladder(card - 16, extra: 16, atMost: 190) : nil
        case (.fields, _) where center != nil:
            // The subject lies on the corner where the fields meet, so all fields are equally high and keep that corner free.
            let room = (width - (rowNames.isEmpty ? 0 : 92) - Measure.gap) / 2 - 24
            guard let _ = columns(room, atLeast: 130) else { return nil }
            let least = groups.map { group in group.items.reduce(1.0) { $0 + lines($1.title, room - 13) + lines($1.text, room - 13) } * size * 1.3 + (headings == .bar ? 40 : 32) }.max() ?? 0
            return Array(stride(from: (least / 8).rounded(.down) * 8, through: max(least * 1.8, 320), by: 8))
        case (.fields, _): return columns((width - (rowNames.isEmpty ? 0 : 92) - Measure.gap) / 2 - 24, atLeast: 130)
        case (.sides, _): return columns((width - 2 * Measure.gap) / 2 - 24, atLeast: 130)
        case (.groups, _): return columns(columnWidth(groupColumns, width) - 24, atLeast: 96)
        case (.quotes, _): return columns(columnWidth(peopleColumns(width), width) - 28, atLeast: 150)
        case (.people, _): return columns(columnWidth(peopleColumns(width), width) - 24, atLeast: 96)
        case (.milestones, .alternating): return columns(2 * alternatingPitch(width) - Measure.gap - 14, atLeast: 104)
        case (.matrix, _):
            let count = things.count, room = columnWidth(count, width - matrixNames(width) - 4, gap: 4) - 20
            return columns(room, atLeast: 84)
        case (.shifts, _):
            let room = (width - Measure.arrow) / 2 - 24
            return room >= 130 && items.allSatisfy { max(lines($0.before, room), lines($0.after, room)) <= 9 } ? [0] : nil
        case (.roadmap, _):
            let slot = periodWidth(width)
            return items.allSatisfy { item in
                let room = Double(item.span?.count ?? 1) * slot - 24 - (item.isMilestone ? 20 : 0)
                return room >= 40 && lines(item.title, room) + lines(item.text, room) <= 6
            } ? [0] : nil
        case (.portfolio, .inside): return width >= 420 ? [0] : nil
        case (.portfolio, _): return width >= 560 ? [0] : nil
        case (.chain, _): return columns(columnWidth(items.count, width, gap: linkWidth(size)) - 24, atLeast: 96)
        case (.reasons, _): return columns(reasonsWidth(width) - 24, atLeast: 150)
        case (.choices, _):
            let room = columnWidth(optionColumns, width - matrixNames(width) - 4, gap: 4) - 20 - (items.contains(where: \.isChosen) ? 24 : 0)
            return columns(room, atLeast: 76)
        case (.drivers, _), (.questions, _):
            let room = treeColumn(width) - 20 - (items.contains { $0.answer != nil } ? 26 : 0)
            return room >= 90 ? ladder(room, extra: 16, atMost: 170) : nil
        case (.process, _):
            let steps = items.filter { !$0.isSupport }, room = columnWidth(steps.count, width, gap: 4) - 2 * Measure.tip - 8
            return room >= 74 ? ladder(room, extra: 16, atMost: 170, of: steps) : nil
        case (.milestones, _): return items.count <= 7 ? columns(columnWidth(items.count, width), atLeast: 92) : nil
        }
    }

    func figure(_ width: Double) -> Double { min(340, width * 0.42) }
    func radialCard(_ width: Double) -> Double {
        let most = form == .hub || center != nil ? (width - 2 * Measure.hub - 2 * Measure.spoke) / 2 : (width - 90) / 2
        return min(Measure.card, most, (width * lowestPair - radialGap) / (1 + lowestPair))
    }
    /// Whether the points of a hub stand in a column on each side. More than six on a ring would make it very high.
    var isTwoSided: Bool { form == .hub && items.count > 6 }
    /// The gap between two cards around a middle. A cycle has its arrows there.
    var radialGap: Double { form == .hub ? 14 : 34 }
    /// How far the two lowest of an odd number of cards stand apart, as a share of the figure's width. They are at the
    /// same height, so only the width can part them. 1 for an even number, which has one card at the bottom.
    var lowestPair: Double { items.count % 2 == 0 || isTwoSided ? 1 : sin(.pi / Double(items.count)) }
    func columnWidth(_ count: Int, _ width: Double, gap: Double = Measure.gap) -> Double { (width - Double(count - 1) * gap) / Double(count) }
    var groupColumns: Int { let count = groups.count; return count <= 4 ? count : count <= 6 ? 3 : 4 }
    /// The distance of two events that stand by turns above and below the line. The last text ends at the right edge.
    func alternatingPitch(_ width: Double) -> Double { (width + Measure.gap) / Double(items.count + 1) }
    /// Whether the cards around a middle have bars. Without a text below, a bar would be the whole card.
    var hasBars: Bool { headings == .bar && items.contains { $0.title != nil && $0.text != nil } }
    var hasIcons: Bool { items.contains { $0.icon != nil } }
    /// The things of a matrix in their given order, or as they come up.
    var things: [String] { form == .matrix && !columnNames.isEmpty ? columnNames : items.reduce(into: []) { if let name = $1.column, !$0.contains(name) { $0.append(name) } } }
    func aspects(of items: [Item]) -> [String] {
        let named: [String] = items.reduce(into: []) { if let name = $1.row, !$0.contains(name) { $0.append(name) } }
        return form == .matrix && !rowNames.isEmpty ? rowNames.filter(named.contains) : named
    }
    /// The width of the names beside the rows of a matrix or the lanes of a roadmap.
    func matrixNames(_ width: Double) -> Double { min(140, max(84, (width * 0.18).rounded())) }
    /// The width of a period with the gap behind it.
    func periodWidth(_ width: Double) -> Double { (width - matrixNames(width) - 8) / Double(max(1, periods.count)) }
    /// The width of the names of the levels, with the gap behind them.
    var levelRoom: Double { levelNames.isEmpty ? 0 : Measure.level + Measure.gap }
    func peopleColumns(_ width: Double) -> Int {
        let room = max(1, Int((width + Measure.gap) / ((form == .quotes ? 190 : 150) + Measure.gap)))
        guard items.count > room else { return items.count }
        // Six people stand better as three and three than as four and two.
        let rows = (items.count + room - 1) / room
        return (items.count + rows - 1) / rows
    }
    /// The items that stand side by side over their lists.
    var hangingColumns: [Branch] { let roots = roots; return roots.count == 1 ? roots[0].children : roots }

    /// One attempt while it is drawn.
    struct Drawing {
        let graphic: OutlineGraphic, attempt: Attempt, width: Double, artwork: AssetBindings

        var body: Node? {
            switch (graphic.form, attempt.arrangement) {
            case (.pyramid, .inside): pyramidInside
            case (.pyramid, .rows), (.rings, .rows): levelRows
            case (.pyramid, _): pyramidBeside
            case (.rings, _): rings
            case (.hub, .rows): hubRows
            case (.cycle, .rows): cycleRows
            case (.hub, _), (.cycle, _): radial
            case (.organization, .rows), (.blocks, .rows): outlineRows
            case (.organization, .hanging): hanging
            case (.organization, _): organization
            case (.blocks, _): blocks
            case (.fields, .rows): fieldRows
            case (.fields, _): graphic.center == nil ? fields : centeredFields
            case (.groups, .rows): groupRows
            case (.groups, _): Node("Grid", ["columns": .number(Double(graphic.groupColumns)), "gap": .points(Measure.gap)], graphic.groups.map { groupCard($0) })
            case (.sides, _): sides
            case (.people, .rows): stacked(graphic.items.map { person($0, beside: true) })
            case (.people, _): Node("Grid", ["columns": .number(Double(graphic.peopleColumns(width))), "gap": .points(Measure.gap)], graphic.items.map { person($0, beside: false) })
            case (.quotes, .rows): stacked(graphic.items.map { quote($0) })
            case (.quotes, _): Node("Grid", ["columns": .number(Double(graphic.peopleColumns(width))), "gap": .points(Measure.gap)], graphic.items.map { quote($0) })
            case (.matrix, .rows): matrixRows
            case (.matrix, _): matrix
            case (.shifts, .rows): shiftRows
            case (.shifts, _): shifts
            case (.roadmap, .rows): roadmapRows
            case (.roadmap, _): roadmap
            case (.portfolio, _): portfolio
            case (.chain, .rows): chainRows
            case (.chain, _): chain
            case (.reasons, .rows): reasonRows
            case (.reasons, _): reasons
            case (.choices, .rows): choiceRows
            case (.choices, _): choices
            case (.drivers, .rows), (.questions, .rows): treeRows
            case (.drivers, _), (.questions, _): tree
            case (.process, .rows): processRows
            case (.process, _): process
            case (.milestones, .rows): milestoneRows
            case (.milestones, .alternating): alternatingMilestones
            case (.milestones, _): milestones
            }
        }

        // MARK: Parts

        func words(_ text: String, bold: Bool = false, color: Attr? = nil, centered: Bool = false) -> Node {
            var attributes: [String: Attr] = ["value": .text(DataTable.literal(text)), "size": .text(attempt.sizeName), "weight": bold ? "semibold" : "regular",
                                              "textAlign": centered ? "center" : "start"]
            if let color { attributes["color"] = color }
            return Node("Text", attributes)
        }

        /// The words of an item. A grey role is only readable on a neutral ground, so on a tint it is not `quiet`.
        func statement(_ item: Item, centered: Bool = false, quiet: Bool = true) -> Node {
            Node("Col", ["gap": 0.5], [item.title.map { words($0, bold: true, centered: centered) }, item.role.map { words($0, color: quiet ? "secondary" : nil, centered: centered) },
                                       item.text.map { words($0, centered: centered) }].compactMap { $0 })
        }

        func stacked(_ nodes: [Node], gap: Double = 8) -> Node { Node("Col", ["gap": .points(gap)], nodes) }
        func card(_ content: [Node], background: Attr = "surface-secondary") -> Node {
            Node("Box", ["padding": .points(12), "radius": "lg", "background": background], content)
        }

        /// The tint of a level: the strongest at the first of `count`, and always light enough for the text on it.
        func tint(_ level: Int, of count: Int) -> Attr {
            .text("accent-\(Int((40 - 28 * Double(level) / Double(max(1, count - 1))).rounded()))")
        }

        func number(_ index: Int, background: Attr = "accent-22") -> Node {
            Node("Box", ["width": .points(24), "height": .points(24), "radius": "full", "background": background, "justify": "center", "align": "center"],
                 [Node("Text", ["value": .text("\(index + 1)"), "size": "xs", "weight": "semibold", "textAlign": "center"])])
        }

        /// The words of a point with its icon above or, in rows, before them.
        func point(_ item: Item, centered: Bool) -> Node {
            guard let name = item.icon else { return statement(item, centered: centered) }
            let icon = ProfileTemplates.iconMark(name)
            return centered ? stacked([Node("Row", ["justify": "center"], [icon]), statement(item, centered: true)], gap: 6)
                : Node("Row", ["gap": .points(10), "align": "center"], [icon, Node("Box", ["flex": 1], [statement(item)])])
        }

        func portrait(_ item: Item, _ side: Double) -> Node {
            let radius: Attr = graphic.crop == .round ? "full" : "md"
            if let id = item.picture, artwork.kind(for: id) != nil {
                return Node("Image", ["src": .text("asset:" + id), "alt": .text(item.title ?? id), "width": .points(side), "height": .points(side), "fit": "cover", "radius": radius])
            }
            let parts = (item.title ?? "").split(separator: " "), ends = parts.count > 1 ? [parts[0], parts[parts.count - 1]] : parts
            return Node("Box", ["width": .points(side), "height": .points(side), "radius": radius, "background": "accent-22", "justify": "center", "align": "center"], [
                Node("Text", ["value": .text(DataTable.literal(ends.compactMap { $0.first.map { String($0).uppercased() } }.joined())), "size": side < 48 ? "xs" : "md", "weight": "semibold", "textAlign": "center"]),
            ])
        }

        // MARK: Levels

        var pyramidInside: Node? {
            let count = Double(graphic.items.count), height = attempt.height, gap = 4.0, wide = min(width, 560), total = count * height + (count - 1) * gap
            var canvas = Canvas(width: width, height: total)
            // The tip is cut, so that the first level has room for a word.
            func half(_ y: Double) -> Double { wide / 2 * (0.24 + 0.76 * (graphic.direction == .up ? y : total - y) / total) }
            for (index, item) in ordered.enumerated() {
                let top = Double(index) * (height + gap), bottom = top + height, x = width / 2
                canvas.polygon([(x - half(top), top), (x + half(top), top), (x + half(bottom), bottom), (x - half(bottom), bottom)], fill: tint(item.level, of: graphic.items.count))
                let room = 2 * min(half(top), half(bottom)) - 12
                canvas.add(cell([statement(item.item, centered: true)], room, height), x - room / 2, top)
            }
            return canvas.node
        }

        /// The items from top to bottom, each with its distance from the tip or the core, where the tint is strongest.
        var ordered: [(level: Int, item: Item)] {
            let last = graphic.items.count - 1, tipFirst = graphic.form == .rings || graphic.direction == .up
            return graphic.items.enumerated().map { (level: tipFirst ? $0.offset : last - $0.offset, item: $0.element) }
        }

        var pyramidBeside: Node? {
            let count = Double(graphic.items.count), height = attempt.height, total = count * height, wide = graphic.figure(width), text = wide + 28
            var canvas = Canvas(width: width, height: total)
            func half(_ y: Double) -> Double { wide / 2 * (graphic.direction == .up ? y : total - y) / total }
            for (index, item) in ordered.enumerated() {
                let top = Double(index) * height, bottom = top + height, x = wide / 2
                // The gap between two levels is the line that leads to the words.
                let upper = top + (index == 0 ? 0 : 1.5), lower = bottom - (index == graphic.items.count - 1 ? 0 : 1.5)
                canvas.polygon([(x - half(upper), upper), (x + half(upper), upper), (x + half(lower), lower), (x - half(lower), lower)], fill: tint(item.level, of: graphic.items.count))
                if index > 0 { canvas.line([(x + half(top) + 6, top), (width, top)], color: "border", 1) }
                canvas.add(cell([statement(item.item)], width - text, height, padding: .literal(.object([("y", .string("8px"))]))), text, top)
            }
            return canvas.node
        }

        var rings: Node? {
            let count = graphic.items.count, height = attempt.height, wide = graphic.figure(width), text = wide + 32
            let core = min(wide * 0.55, max(wide * 0.3, wide - Double(count - 1) * height)), step = (wide - core) / Double(max(1, count - 1))
            let total = max(wide, Double(count) * height), top = (total - wide) / 2
            // Where every ring is at least as wide as its words are high, the lines run straight.
            let isLevel = step >= height && core >= height, first = (total - Double(count) * height) / 2
            // The rings lie on each other, so their tints add up towards the core.
            let share = Int(((1 - pow(0.56, 1 / Double(count))) * 100).rounded())
            var canvas = Canvas(width: width, height: total)
            for index in (0..<count).reversed() {
                let side = core + Double(index) * step
                canvas.add(Node("Shape", ["kind": "ellipse", "width": .points(side), "height": .points(side), "fill": .text("accent-\(share)"), "strokeWidth": 0]), (wide - side) / 2, top)
            }
            for (index, item) in graphic.items.enumerated() {
                let from = index == 0 ? top + core / 2 : top + core + (Double(index) - 0.5) * step, to = isLevel ? from : first + (Double(index) + 0.5) * height
                canvas.line([(wide / 2, from), (wide + 4, from), (text - 12, to), (text - 8, to)], color: "secondary", 1)
                canvas.add(Node("Shape", ["kind": "ellipse", "width": .points(6), "height": .points(6), "fill": "secondary", "strokeWidth": 0]), wide / 2 - 3, from - 3)
                canvas.add(cell([statement(item)], width - text, height, padding: .literal(.object([("y", .string("8px"))]))), text, to - height / 2)
            }
            return canvas.node
        }

        var levelRows: Node {
            stacked(ordered.map { level in card([statement(level.item)], background: tint(level.level, of: graphic.items.count)) }, gap: 4)
        }

        /// A place of a fixed size with its content in the middle of the height.
        func cell(_ content: [Node], _ width: Double, _ height: Double, padding: Attr = 0, background: Attr? = nil, border: Bool = false, top: Bool = false) -> Node {
            var attributes: [String: Attr] = ["width": .points(width), "height": .points(height), "justify": top ? "start" : "center", "padding": padding]
            if border { attributes["border"] = Self.outline; attributes["radius"] = "lg" }
            if let background { attributes["background"] = background; attributes["radius"] = "lg" }
            return Node("Box", attributes, content)
        }

        // MARK: Around a middle

        var radial: Node? {
            let wide = graphic.radialCard(width), height = attempt.height, count = graphic.items.count, isHub = graphic.form == .hub
            let gap = graphic.radialGap, reach = graphic.center == nil ? 0 : Measure.hub + (graphic.arrows == .none ? 18 : 30)
            let rx = min((width - wide) / 2, max(wide / 2 + reach + 90, (wide + gap) / (2 * graphic.lowestPair)))
            func ring(_ ry: Double) -> [(x: Double, y: Double)] {
                (0..<count).map { let angle = 2 * Double.pi * Double($0) / Double(count) - .pi / 2; return (rx * cos(angle), ry * sin(angle)) }
            }
            /// Whether no card touches another or the middle.
            func isClear(_ ry: Double) -> Bool {
                let places = ring(ry)
                return places.indices.allSatisfy { i in
                    let place = places[i], dx = max(0, abs(place.x) - wide / 2), dy = max(0, abs(place.y) - height / 2)
                    return (reach == 0 || (dx * dx + dy * dy).squareRoot() >= reach) && places.indices.allSatisfy { j in
                        j <= i || abs(places[j].x - place.x) >= wide + gap - 1 || abs(places[j].y - place.y) >= height + gap
                    }
                }
            }
            let places: [(x: Double, y: Double)]
            var ry = 0.0
            if graphic.isTwoSided {
                // Clockwise like on a ring: down on the right side, then up on the left.
                let right = (count + 1) / 2, pitch = height + gap
                places = (0..<count).map { index in
                    index < right ? (rx, (Double(index) - Double(right - 1) / 2) * pitch) : (-rx, (Double(count - right - 1) / 2 - Double(index - right)) * pitch)
                }
            } else {
                guard let clear = stride(from: 40.0, through: 720, by: 4).first(where: isClear) else { return nil }
                ry = clear
                places = ring(ry)
            }
            let top = -(places.map(\.y).min()! - height / 2), bottom = places.map(\.y).max()! + height / 2
            var canvas = Canvas(width: width, height: top + bottom)
            func at(_ x: Double, _ y: Double) -> (Double, Double) { (x + width / 2, y + top) }
            for (index, place) in places.enumerated() {
                if isHub {
                    // From the edge of the middle to the edge of the card, towards its center or the middle of its side.
                    let aim = graphic.isTwoSided ? (x: place.x - (place.x < 0 ? -wide : wide) / 2, y: place.y) : place
                    let length = (aim.x * aim.x + aim.y * aim.y).squareRoot(), ux = aim.x / length, uy = aim.y / length
                    let inside = min(abs(ux) < 1e-9 ? .infinity : wide / 2 / abs(ux), abs(uy) < 1e-9 ? .infinity : height / 2 / abs(uy))
                    let from = Measure.hub + 4, to = length - (graphic.isTwoSided ? 0 : inside) - 4
                    guard to > from else { return nil }
                    canvas.line([at(ux * from, uy * from), at(ux * to, uy * to)], color: "border-strong", 1.5)
                    switch graphic.arrows {
                    case .none: break
                    case .in: canvas.head(at(ux * from, uy * from), (-ux, -uy))
                    case .out: canvas.head(at(ux * to, uy * to), (ux, uy))
                    }
                } else {
                    let next = places[(index + 1) % count], start = Double(index), points = (0...96).map { step -> (x: Double, y: Double) in
                        let angle = 2 * Double.pi * (start + Double(step) / 96) / Double(count) - .pi / 2
                        return (rx * cos(angle), ry * sin(angle))
                    }.filter { point in
                        [place, next].allSatisfy { abs(point.x - $0.x) > wide / 2 + 6 || abs(point.y - $0.y) > height / 2 + 6 }
                    }
                    guard points.count >= 2, let last = points.last else { return nil }
                    let before = points[max(0, points.count - 4)], dx = last.x - before.x, dy = last.y - before.y, length = (dx * dx + dy * dy).squareRoot()
                    canvas.line(points.map { at($0.x, $0.y) }, color: "border-strong", 2)
                    canvas.head(at(last.x, last.y), (dx / length, dy / length))
                }
            }
            for (index, item) in graphic.items.enumerated() {
                if graphic.hasBars {
                    let (x, y) = at(places[index].x - wide / 2, places[index].y - height / 2)
                    canvas.add(cell(barred(item, index, centered: isHub), wide, height, background: "surface-secondary", top: true), x, y)
                    continue
                }
                let content = isHub ? point(item, centered: true) : Node("Row", ["gap": .points(8), "align": "start"], [number(index), Node("Box", ["flex": 1, "padding": .literal(.object([("top", .string("2px"))]))], [statement(item)])])
                let (x, y) = at(places[index].x - wide / 2, places[index].y - height / 2)
                canvas.add(cell([content], wide, height, padding: .points(Measure.padding), background: "surface-secondary"), x, y)
            }
            if let center = graphic.center {
                let side = 2 * Measure.hub, (x, y) = at(-Measure.hub, -Measure.hub)
                canvas.add(Node("Shape", ["kind": "ellipse", "width": .points(side), "height": .points(side), "fill": "accent-30", "strokeWidth": 0]), x, y)
                canvas.add(cell([words(center, bold: true, centered: true)], side - 22, side - 22), x + 11, y + 11)
            }
            return canvas.node
        }

        /// The title of a point or step in a tinted bar, with its icon or number, and its text below.
        func barred(_ item: Item, _ index: Int, centered: Bool) -> [Node] {
            var parts: [Node] = []
            // Icons stand at the start of the bar, and so do all words then.
            let centered = centered && !graphic.hasIcons
            if let title = item.title {
                let sign: Node? = graphic.form == .cycle ? number(index, background: "surface") : item.icon.map { Node("Icon", ["name": .text(DataTable.literal($0)), "size": "md"]) }
                let name = words(title, bold: true, centered: centered), content = sign.map { Node("Row", ["gap": .points(8), "align": "center"], [$0, Node("Box", ["flex": 1], [name])]) } ?? name
                parts.append(Node("Box", ["padding": .literal(.object([("x", .string("10px")), ("y", .string(graphic.form == .cycle ? "6px" : "8px"))])), "background": "accent-22"], [content]))
            }
            if let text = item.text { parts.append(Node("Box", ["padding": .points(Measure.padding), "flex": 1, "justify": centered ? "center" : "start"], [words(text, centered: centered)])) }
            return parts
        }
        func barredCard(_ item: Item, _ index: Int) -> Node { Node("Col", ["gap": 0, "radius": "lg", "background": "surface-secondary"], barred(item, index, centered: false)) }

        var hubRows: Node {
            let arrow: [Node] = graphic.arrows == .none ? [] : [Node("Box", ["padding": .literal(.object([("left", .string("3px"))]))], [
                Node("Icon", ["name": graphic.arrows == .in ? "arrow-up" : "arrow-down", "size": "sm", "color": "secondary"]),
            ])]
            return stacked([card([words(graphic.center ?? "", bold: true)], background: "accent-30")] + arrow + [guided(graphic.items.enumerated().map { graphic.hasBars ? barredCard($1, $0) : card([point($1, centered: false)]) })])
        }

        /// The parts below something, behind a line that shows where they belong.
        func guided(_ parts: [Node], gap: Double = 8) -> Node {
            Node("Row", ["gap": .points(12), "align": "stretch"], [
                Node("Box", ["width": .points(2), "background": "border", "margin": .literal(.object([("left", .string("10px"))]))]), Node("Box", ["flex": 1], [stacked(parts, gap: gap)]),
            ])
        }

        var cycleRows: Node {
            let language = NumberText(locale: graphic.locale).language
            let steps = graphic.items.enumerated().map { index, item in
                graphic.hasBars ? barredCard(item, index)
                    : card([Node("Row", ["gap": .points(10), "align": "start"], [number(index), Node("Box", ["flex": 1], [statement(item)])])])
            }
            let again = Node("Row", ["gap": 2, "align": "center", "padding": .literal(.object([("left", .string("14px"))]))], [
                Node("Icon", ["name": "refresh-cw", "size": "sm", "color": "secondary"]), words(DataTable.word(language, "Then again from 1", de: "Dann wieder bei 1", fr: "Puis de nouveau à 1"), color: "secondary"),
            ])
            return stacked([graphic.center.map { words($0, bold: true) }].compactMap { $0 } + steps + [again])
        }

        // MARK: Hierarchies

        func colleague(_ item: Item, centered: Bool = true, quiet: Bool = true) -> [Node] {
            guard item.picture != nil else { return [statement(item, centered: centered, quiet: quiet)] }
            let picture = portrait(item, Measure.portrait)
            return centered ? [stacked([Node("Row", ["justify": "center"], [picture]), statement(item, centered: true, quiet: quiet)], gap: 6)]
                : [Node("Row", ["gap": .points(10), "align": "center"], [picture, Node("Box", ["flex": 1], [statement(item, quiet: quiet)])])]
        }
        /// An assistant has an outline instead of a ground, so it differs from the levels in every arrangement.
        func assistant(_ item: Item) -> Node {
            Node("Box", ["padding": .points(10), "radius": "lg", "border": Self.outline], colleague(item, centered: false))
        }
        static let outline = Attr.literal(.object([("size", .number(1)), ("color", .string("strong"))]))

        var organization: Node? {
            let roots = graphic.roots, leaves = roots.reduce(0) { $0 + $1.leaves }, depth = roots.map(\.depth).max() ?? 1, left = graphic.levelRoom
            let slot = graphic.columnWidth(leaves, width - left) + Measure.gap, link = Measure.link * 1.3
            // An assistant at the edge needs a little room for its line.
            let wide = min(slot - (graphic.items.contains(where: \.isAssistant) ? 1.5 : 1) * Measure.gap, 200)
            func level(_ number: Int, of branches: [Branch]) -> [Branch] { number == 0 ? branches : level(number - 1, of: branches.flatMap(\.children)) }
            func high(_ items: [Item]) -> Double { attempt.height + (items.contains { $0.picture != nil } ? Measure.portrait + 6 : 0) }
            let levels = (0..<depth).map { level($0, of: roots) }
            // A level with a picture is higher than one without, and all cards of a level are alike.
            let heights = levels.map { high($0.map(\.item)) }, helpers = levels.map { high($0.flatMap(\.assistants)) }
            /// The room below each level: for the line, and for the assistants beside it in rows of two.
            let bands = levels.indices.map { index -> Double in
                let rows = Double(((levels[index].map(\.assistants.count).max() ?? 0) + 1) / 2), isLast = index == depth - 1
                return rows == 0 ? (isLast ? 0 : link) : link / 2 + rows * helpers[index] + (rows - 1) * Measure.gap + (isLast ? 0 : link)
            }
            let tops = heights.indices.map { heights[..<$0].reduce(0, +) + bands[..<$0].reduce(0, +) }
            var canvas = Canvas(width: width, height: heights.reduce(0, +) + bands.reduce(0, +))
            /// Draws a branch from the column `first` on and returns the middle of its card.
            func draw(_ branch: Branch, first: Int, level: Int) -> Double {
                // Children that need less room than the assistants stand in the middle of it.
                let room = Double(branch.leaves - branch.children.reduce(0) { $0 + $1.leaves }) / 2 * slot
                var next = first
                let below = branch.children.map { child -> Double in defer { next += child.leaves }; return draw(child, first: next, level: level + 1) + (branch.children.count == 1 ? room : 0) }
                let x = below.isEmpty ? left + (Double(first) + Double(branch.leaves) / 2) * slot - Measure.gap / 2 : (below[0] + below[below.count - 1]) / 2
                let y = tops[level], height = heights[level], bottom = y + height
                for (index, item) in branch.assistants.enumerated() {
                    let top = bottom + link / 2 + Double(index / 2) * (helpers[level] + Measure.gap), side = index % 2 == 0 ? -1.0 : 1, middle = top + helpers[level] / 2
                    if index % 2 == 0 { canvas.line([(x, index == 0 ? bottom : middle - helpers[level] - Measure.gap), (x, middle)], color: "border-strong", 1.5) }
                    canvas.line([(x, middle), (x + side * Measure.gap, middle)], color: "border-strong", 1.5)
                    canvas.add(cell(colleague(item), wide, helpers[level], padding: .points(8), border: true), side < 0 ? x - Measure.gap - wide : x + Measure.gap, top)
                }
                if !below.isEmpty {
                    let end = bottom + bands[level], bar = end - link / 2
                    canvas.line([(x, bottom), (x, bar)], color: "border-strong", 1.5)
                    if below.count > 1 { canvas.line([(below[0], bar), (below[below.count - 1], bar)], color: "border-strong", 1.5) }
                    for child in below { canvas.line([(child, bar), (child, end)], color: "border-strong", 1.5) }
                }
                canvas.add(cell(colleague(branch.item, quiet: level > 0), wide, height, padding: .points(8), background: level == 0 ? "accent-30" : "surface-secondary"), x - wide / 2, y)
                return x
            }
            var first = 0
            for root in roots { _ = draw(root, first: first, level: 0); first += root.leaves }
            for (index, name) in graphic.levelNames.enumerated() { canvas.add(cell([words(name, color: "secondary")], Measure.level, heights[index]), 0, tops[index]) }
            return canvas.node
        }

        var hanging: Node? {
            let roots = graphic.roots, tops = graphic.hangingColumns, single = roots.count == 1, wide = width - graphic.levelRoom
            guard !tops.isEmpty else { return nil }
            /// A row of cards with the name of their level beside it.
            func row(_ level: Int, _ node: Node) -> Node {
                guard !graphic.levelNames.isEmpty else { return node }
                return Node("Row", ["gap": .points(Measure.gap), "align": "start"], [
                    Node("Box", ["width": .points(Measure.level), "padding": .literal(.object([("top", .string("12px"))]))], [words(graphic.levelNames[level], color: "secondary")]), Node("Box", ["width": .points(wide)], [node]),
                ])
            }
            let slot = graphic.columnWidth(tops.count, wide)
            let columns = tops.map { top in
                stacked([card(colleague(top.item, quiet: single), background: single ? "surface-secondary" : "accent-30")] + below(top, level: single ? 1 : 0))
            }
            let cards = row(single ? 1 : 0, Node("Row", ["gap": .points(Measure.gap), "align": "start"], columns.map { Node("Box", ["width": .points(slot)], [$0]) }))
            guard single else { return cards }
            var canvas = Canvas(width: width, height: Measure.link)
            let left = graphic.levelRoom, middle = left + wide / 2, middles = tops.indices.map { left + (Double($0) + 0.5) * slot + Double($0) * Measure.gap }, bar = Measure.link / 2
            canvas.line([(middle, 0), (middle, bar)], color: "border-strong", 1.5)
            if middles.count > 1 { canvas.line([(middles[0], bar), (middles[middles.count - 1], bar)], color: "border-strong", 1.5) }
            for middle in middles { canvas.line([(middle, bar), (middle, Measure.link)], color: "border-strong", 1.5) }
            let root = Node("Row", ["justify": "center"], [Node("Box", ["width": .points(min(wide, 240)), "padding": .points(12), "radius": "lg", "background": "accent-30"], colleague(roots[0].item, quiet: false))])
            let helpers = Node("Box", ["padding": .literal(.object([("left", .string("\(Int(left))px"))]))], [Node("Col", ["gap": 0], assistantRows(roots[0].assistants, wide))])
            return Node("Col", ["gap": 0], [row(0, root)] + (roots[0].assistants.isEmpty ? [] : [helpers]) + [canvas.node, cards])
        }

        /// Assistants on both sides of the line that runs down the middle.
        func assistantRows(_ items: [Item], _ width: Double) -> [Node] {
            stride(from: 0, to: items.count, by: 2).map { index in
                func line(_ width: Attr, _ height: Attr?) -> Node {
                    var attributes: [String: Attr] = ["width": width, "background": "border-strong"]
                    if let height { attributes["height"] = height }
                    return Node("Box", attributes)
                }
                func side(_ item: Item?, isLeft: Bool) -> Node {
                    let half = Attr.points((width - 1.5) / 2)
                    guard let item else { return Node("Box", ["width": half], [Node("Spacer")]) }
                    let parts = [Node("Box", ["width": .points(min(200, width / 2 - Measure.gap))], [assistant(item)]), line(.points(Measure.gap), .points(1.5))]
                    return Node("Box", ["width": half, "padding": .literal(.object([("top", .string("12px"))]))], [Node("Row", ["align": "center", "gap": 0, "justify": isLeft ? "end" : "start"], isLeft ? parts : parts.reversed())])
                }
                return Node("Row", ["align": "stretch", "gap": 0], [side(items[index], isLeft: true), line(.points(1.5), nil), side(index + 1 < items.count ? items[index + 1] : nil, isLeft: false)])
            }
        }

        /// The name of a level above its positions in a list.
        func heading(_ branches: [Branch], _ level: Int) -> [Node] {
            branches.isEmpty || graphic.levelNames.isEmpty ? [] : [words(graphic.levelNames[level], color: "secondary")]
        }

        /// Everything below a position as a list, the assistants first.
        func below(_ branch: Branch, level: Int) -> [Node] {
            guard !branch.children.isEmpty || !branch.assistants.isEmpty else { return [] }
            return [guided(branch.assistants.map(assistant) + heading(branch.children, level + 1) + branch.children.map { child in
                stacked([Node("Box", ["padding": .literal(.object([("y", .string("3px"))]))], colleague(child.item, centered: false))] + below(child, level: level + 1), gap: 4)
            }, gap: 6)]
        }

        var outlineRows: Node {
            func rows(_ branch: Branch, _ level: Int, _ depth: Int) -> Node {
                let own = card(colleague(branch.item, centered: false, quiet: level > 0), background: graphic.form == .blocks ? tint(level, of: depth) : level == 0 ? "accent-30" : "surface-secondary")
                let parts = branch.assistants.map(assistant) + heading(branch.children, level + 1) + branch.children.map { rows($0, level + 1, depth) }
                return parts.isEmpty ? own : stacked([own, guided(parts, gap: 6)], gap: 6)
            }
            let roots = graphic.roots, depth = roots.map(\.depth).max() ?? 1
            return stacked(heading(roots, 0) + roots.map { rows($0, 0, depth) })
        }

        var blocks: Node? {
            let roots = graphic.roots, leaves = roots.reduce(0) { $0 + $1.leaves }, depth = roots.map(\.depth).max() ?? 1, gap = 4.0
            let slot = graphic.columnWidth(leaves, width, gap: gap) + gap, pitch = attempt.height + gap, total = Double(depth) * pitch - gap
            var canvas = Canvas(width: width, height: total)
            func draw(_ branch: Branch, first: Int, level: Int) {
                let y = Double(level) * pitch
                canvas.add(cell([statement(branch.item, centered: true)], Double(branch.leaves) * slot - gap, attempt.height, padding: .points(8), background: tint(level, of: depth)),
                           Double(first) * slot, graphic.direction == .down ? y : total - attempt.height - y)
                var next = first
                for child in branch.children { draw(child, first: next, level: level + 1); next += child.leaves }
            }
            var first = 0
            for root in roots { draw(root, first: first, level: 0); first += root.leaves }
            return canvas.node
        }

        // MARK: Groups

        /// The points of a group: as a list with dots, or as they are if they have a title and a text.
        func points(_ items: [Item], sign: String? = nil, color: Attr = "secondary") -> Node {
            // Numbers of two digits need more room, and all points of the graphic start at the same place.
            let wide = attempt.size * (graphic.items.count > 9 ? 1.45 : 0.9)
            let hasStress = graphic.items.contains(where: \.isStressed)
            /// Where some points stand on a ground, the others are set in as far as those.
            func inset(_ node: Node) -> Node { hasStress ? Node("Box", ["padding": .literal(.object([("x", .string("6px"))]))], [node]) : node }
            return stacked(items.map { item in
                if item.number != nil || item.isStressed {
                    let mark = item.number.map { Node("Box", ["width": .points(wide)], [words("\($0)", bold: true, color: item.isStressed ? nil : "secondary")]) }
                    let content = item.isStressed && item.text == nil ? words(item.title ?? "", bold: true) : item.isStressed && item.title == nil ? words(item.text ?? "", bold: true) : statement(item)
                    let line = Node("Row", ["gap": .points(8), "align": "start"], [mark, Node("Box", ["flex": 1], [content])].compactMap { $0 })
                    return item.isStressed ? Node("Box", ["padding": .points(6), "radius": "md", "background": "accent-30"], [line]) : inset(line)
                }
                let mark = sign.map { Node("Icon", ["name": .text($0), "size": "sm", "color": color]) }
                    ?? Node("Box", ["width": .points(5), "height": .points(5), "radius": "full", "background": "secondary"])
                let height = attempt.size * 1.42, side = sign == nil ? 5.0 : 16.0
                return inset(Node("Row", ["gap": .points(8), "align": "start"], [
                    Node("Box", ["padding": .literal(.object([("top", .string("\(Int(max(0, (height - side) / 2).rounded()))px"))]))], [mark]),
                    Node("Box", ["flex": 1], [item.text == nil ? words(item.title ?? "") : statement(item)]),
                ]))
            }, gap: 6)
        }

        func groupCard(_ group: (name: String, items: [Item]), of names: [String] = []) -> Node {
            let place = names.isEmpty ? [] : [words(names.joined(separator: ", "), color: "secondary")]
            guard graphic.headings == .bar else { return card([stacked([Node("Col", ["gap": 0.5], [words(group.name, bold: true)] + place), points(group.items)])]) }
            return titled(group.name, [stacked(place + [points(group.items)])])
        }

        /// A card whose name stands in a tinted bar. `above` keeps room free at the top of the bar.
        func titled(_ name: String, _ content: [Node], above: Double = 0) -> Node {
            Node("Box", ["radius": "lg", "background": "surface-secondary"], [
                Node("Box", ["padding": .literal(.object([("x", .string("12px")), ("top", .string("\(Int(above) + 8)px")), ("bottom", .string("8px"))])), "background": "accent-22"], [words(name, bold: true)]),
                Node("Box", ["padding": .points(12)], content),
            ])
        }

        /// Four fields of the same size around their subject.
        var centeredFields: Node? {
            let groups = graphic.groups, names = graphic.rowNames.isEmpty ? 0 : 80.0 + Measure.gap, slot = (width - names - Measure.gap) / 2, height = attempt.height
            let subject = Measure.subject, free = subject.height / 2 + 4, total = 2 * height + 2 * free + Measure.gap
            var canvas = Canvas(width: width, height: total)
            for (index, group) in groups.enumerated() {
                let isLower = index > 1, x = names + Double(index % 2) * (slot + Measure.gap), y = isLower ? height + free + Measure.gap : 0
                let padding = Attr.literal(.object([("x", .string("12px")), ("top", .string(isLower ? "\(Int(free) + 6)px" : "12px")), ("bottom", .string(isLower ? "12px" : "\(Int(free) + 6)px"))]))
                if graphic.headings == .bar {
                    canvas.add(cell([titled(group.name, [points(group.items)], above: isLower ? free : 0)], slot, height + free, padding: isLower ? 0 : .literal(.object([("bottom", .string("\(Int(free))px"))])), background: "surface-secondary", top: true), x, y)
                    continue
                }
                canvas.add(cell([stacked([words(group.name, bold: true), points(group.items)])], slot, height + free, padding: padding, background: "surface-secondary", top: true), x, y)
            }
            for (index, name) in graphic.rowNames.enumerated() {
                canvas.add(cell([words(name, color: "secondary")], names - Measure.gap, height + free), 0, Double(index) * (height + free + Measure.gap))
            }
            // A rim in the color of the ground parts the subject from the fields.
            let x = names + slot + Measure.gap / 2 - subject.width / 2, y = total / 2 - subject.height / 2
            canvas.add(Node("Box", ["width": .points(subject.width + 8), "height": .points(subject.height + 8), "radius": "full", "background": "surface"]), x - 4, y - 4)
            canvas.add(Node("Box", ["width": .points(subject.width), "height": .points(subject.height), "radius": "full", "background": "accent-30"]), x, y)
            canvas.add(cell([words(graphic.center ?? "", bold: true, centered: true)], subject.width - 32, subject.height), x + 16, y)
            guard !graphic.columnNames.isEmpty else { return canvas.node }
            let heads = graphic.columnNames.map { Node("Box", ["width": .points(slot)], [words($0, color: "secondary", centered: true)]) }
            return stacked([Node("Row", ["gap": .points(Measure.gap), "align": "end"], (names > 0 ? [Node("Box", ["width": .points(names - Measure.gap)], [Node("Spacer")])] : []) + heads), canvas.node], gap: Measure.gap)
        }

        /// The four fields below each other. Each says in words which row and column it was in.
        var fieldRows: Node {
            stacked([graphic.center.map { card([words($0, bold: true)], background: "accent-30") }].compactMap { $0 } + graphic.groups.enumerated().map { index, group in
                let row = graphic.rowNames.isEmpty ? [] : [graphic.rowNames[index / 2]], column = graphic.columnNames.isEmpty ? [] : [graphic.columnNames[index % 2]]
                return groupCard(group, of: row + column)
            })
        }

        var fields: Node? {
            let groups = graphic.groups, names = graphic.rowNames.isEmpty ? 0 : 80.0, slot = (width - names - (names > 0 ? 2 : 1) * Measure.gap) / 2
            func quiet(_ text: String, centered: Bool = false) -> Node { words(text, color: "secondary", centered: centered) }
            func side(_ node: Node, _ wide: Double) -> Node { Node("Box", ["width": .points(wide)], [node]) }
            var rows: [Node] = []
            if !graphic.columnNames.isEmpty {
                rows.append(Node("Row", ["gap": .points(Measure.gap), "align": "end"], (names > 0 ? [side(Node("Spacer"), names)] : []) + graphic.columnNames.map { side(quiet($0, centered: true), slot) }))
            }
            for row in 0..<2 {
                let cards = (0..<2).map { column in var node = groupCard(groups[2 * row + column]); node.attributes["width"] = Attr.points(slot).value; return node }
                rows.append(Node("Row", ["gap": .points(Measure.gap), "align": "stretch"], (names > 0 ? [Node("Box", ["width": .points(names), "justify": "center"], [quiet(graphic.rowNames[row])])] : []) + cards))
            }
            return stacked(rows, gap: Measure.gap)
        }

        /// More than the longest word of `texts` needs in bold, because the real width is only known once the text is laid out.
        private func longestWord(_ texts: [String]) -> Double {
            Double(texts.flatMap { $0.split(separator: " ") }.map(\.count).max() ?? 0) * attempt.size * 0.6
        }

        var groupRows: Node {
            stacked(graphic.groups.map { group in
                // The name stands above the points where its longest word has no room beside them.
                guard width >= 440, longestWord(graphic.groups.map(\.name)) <= width * 0.26 - 4 else { return groupCard(group) }
                if graphic.headings == .bar {
                    return Node("Row", ["gap": 0, "align": "stretch", "radius": "lg", "background": "surface-secondary"], [
                        Node("Box", ["width": .points(width * 0.26 + 20), "padding": .points(12), "background": "accent-22"], [words(group.name, bold: true)]), Node("Box", ["flex": 1, "padding": .points(12)], [points(group.items)]),
                    ])
                }
                return card([Node("Row", ["gap": .points(16), "align": "start"], [Node("Box", ["width": .points(width * 0.26)], [words(group.name, bold: true)]), Node("Box", ["flex": 1], [points(group.items)])])])
            })
        }

        var sides: Node {
            let cards = graphic.groups.enumerated().map { index, group in
                guard graphic.marks == .plusMinus else { return groupCard(group) }
                let list = points(group.items, sign: index == 0 ? "plus" : "minus", color: index == 0 ? "success" : "danger")
                return graphic.headings == .bar ? titled(group.name, [list]) : card([stacked([words(group.name, bold: true), list])])
            }
            return attempt.arrangement == .rows ? stacked(cards) : Node("Grid", ["columns": 2, "gap": .points(Measure.gap)], cards)
        }

        // MARK: Tables of words

        func box(_ content: [Node], width: Double, background: Attr? = nil, padding: Double = 10) -> Node {
            var attributes: [String: Attr] = ["width": .points(width), "padding": .points(padding), "justify": "center"]
            if let background { attributes["background"] = background; attributes["radius"] = "md" }
            return Node("Box", attributes, content)
        }

        /// The statements of one place: a single one as it is, several as a list.
        func cellWords(_ items: [Item]) -> [Node] {
            items.count == 1 ? [words(items[0].text ?? "")] : items.isEmpty ? [] : [points(items)]
        }

        var matrix: Node {
            let columns = graphic.things, names = graphic.matrixNames(width), slot = graphic.columnWidth(columns.count, width - names - 4, gap: 4)
            let head = Node("Row", ["gap": .points(4), "align": "stretch"], [Node("Box", ["width": .points(names)], [Node("Spacer")])] + columns.map { column in
                box([words(column, bold: true, centered: true)], width: slot, background: column == graphic.highlight ? "accent-40" : "accent-22")
            })
            return stacked([head] + graphic.aspects(of: graphic.items).map { row in
                Node("Row", ["gap": .points(4), "align": "stretch"], [Node("Box", ["width": .points(names), "padding": .literal(.object([("y", .string("10px")), ("right", .string("8px"))])), "justify": "center"], [words(row, bold: true)])] + columns.map { column in
                    // An empty place stays visible: nothing is said about it.
                    box(cellWords(graphic.items.filter { $0.row == row && $0.column == column }), width: slot, background: column == graphic.highlight ? "accent-14" : "surface-secondary")
                })
            }, gap: 4)
        }

        /// One card for each thing, with its aspects below each other.
        var matrixRows: Node {
            stacked(graphic.things.map { column in
                let items = graphic.items.filter { $0.column == column }
                return card([stacked([words(column, bold: true)] + graphic.aspects(of: items).map { row in
                    Node("Col", ["gap": 0.5], [words(row, color: column == graphic.highlight ? nil : "secondary")] + cellWords(items.filter { $0.row == row }))
                }, gap: 8)], background: column == graphic.highlight ? "accent-14" : "surface-secondary")
            })
        }

        var shiftNames: [String] {
            let language = NumberText(locale: graphic.locale).language
            return graphic.columnNames.isEmpty ? [DataTable.word(language, "From", de: "Von", fr: "De"), DataTable.word(language, "To", de: "Zu", fr: "À")] : graphic.columnNames
        }

        var shifts: Node {
            let slot = (width - Measure.arrow) / 2
            let head = Node("Row", ["gap": .points(Measure.arrow), "align": "end"], shiftNames.map { Node("Box", ["width": .points(slot), "padding": .literal(.object([("x", .string("12px"))]))], [words($0, bold: true, color: "secondary")]) })
            return stacked([head] + graphic.items.map { item in
                let change = Node("Row", ["gap": 0, "align": "stretch"], [
                    box([words(item.before ?? "")], width: slot, background: "surface-secondary", padding: 12),
                    Node("Box", ["width": .points(Measure.arrow), "justify": "center", "align": "center"], [Node("Icon", ["name": "arrow-right", "size": "md", "color": "secondary"])]),
                    box([words(item.after ?? "")], width: slot, background: "accent-22", padding: 12),
                ])
                guard let title = item.title else { return change }
                return stacked([Node("Box", ["padding": .literal(.object([("left", .string("12px")), ("top", .string("4px"))]))], [words(title, bold: true)]), change], gap: 4)
            })
        }

        var shiftRows: Node {
            stacked(graphic.items.map { item in
                func side(_ index: Int, _ text: String?) -> Node { Node("Col", ["gap": 0.5], [words(shiftNames[index], color: index == 0 ? "secondary" : nil), words(text ?? "")]) }
                let title = item.title.map { [Node("Box", ["padding": .literal(.object([("top", .string("4px"))]))], [words($0, bold: true)])] } ?? []
                return stacked(title + [Node("Col", ["gap": 0], [
                    Node("Box", ["padding": .points(12), "background": "surface-secondary"], [side(0, item.before)]), Node("Box", ["padding": .points(12), "background": "accent-22"], [side(1, item.after)]),
                ])], gap: 4)
            }, gap: 12)
        }

        // MARK: Roadmap

        var diamond: Node {
            Node("Overlay", ["width": .points(12), "height": .points(12)], [Node("OverlayItem", ["x": 0, "y": 0], [Node("Shape", ["kind": "polygon", "points": "6,0 12,6 6,12 0,6", "fill": "accent-100", "strokeWidth": 0])])])
        }
        /// The words of a plan; an event has its sign before them.
        func plan(_ item: Item) -> Node {
            guard item.isMilestone else { return statement(item) }
            let top = Int(max(0, (attempt.size * 1.42 - 12) / 2).rounded())
            return Node("Row", ["gap": .points(8), "align": "start"], [Node("Box", ["padding": .literal(.object([("top", .string("\(top)px"))]))], [diamond]), Node("Box", ["flex": 1], [statement(item)])])
        }

        /// The plans of a lane in as few lines as they need, so that no two lie on each other.
        func lines(of items: [Item]) -> [[Item]] {
            var lines: [[Item]] = []
            for item in items.enumerated().sorted(by: { ($0.element.span?.lowerBound ?? 0, $0.offset) < ($1.element.span?.lowerBound ?? 0, $1.offset) }).map(\.element) {
                if let free = lines.firstIndex(where: { ($0.last?.span?.upperBound ?? -1) < (item.span?.lowerBound ?? 0) }) { lines[free].append(item) } else { lines.append([item]) }
            }
            return lines
        }

        var roadmap: Node {
            let names = graphic.matrixNames(width), slot = graphic.periodWidth(width), gap = 4.0
            func blank(_ wide: Double) -> Node { Node("Box", ["width": .points(wide)], [Node("Spacer")]) }
            let head = Node("Row", ["gap": 0, "align": "stretch"], [blank(names + 8)] + graphic.periods.map { period in
                Node("Box", ["width": .points(slot), "padding": .literal(.object([("right", .string("4px"))]))], [Node("Box", ["flex": 1, "padding": .points(8), "radius": "md", "background": "surface-secondary", "justify": "center"], [words(period, bold: true, centered: true)])])
            })
            let lanes = graphic.groups.map { lane -> Node in
                let rows = lines(of: lane.items).map { line -> Node in
                    var parts: [Node] = [], next = 0
                    for item in line {
                        let span = item.span ?? 0...0
                        if span.lowerBound > next { parts.append(blank(Double(span.lowerBound - next) * slot)) }
                        var attributes: [String: Attr] = ["flex": 1, "padding": .points(8), "radius": "md", "justify": "center"]
                        if !item.isMilestone { attributes["background"] = "accent-22" }
                        parts.append(Node("Box", ["width": .points(Double(span.count) * slot), "padding": .literal(.object([("right", .string("\(Int(gap))px"))]))], [Node("Box", attributes, [plan(item)])]))
                        next = span.upperBound + 1
                    }
                    return Node("Row", ["gap": 0, "align": "stretch"], parts)
                }
                return Node("Row", ["gap": .points(8), "align": "stretch"], [
                    Node("Box", ["width": .points(names), "padding": .literal(.object([("y", .string("8px"))]))], [words(lane.name, bold: true)]), Node("Box", ["flex": 1], [stacked(rows, gap: gap)]),
                ])
            }
            let rule = Node("Box", ["height": .points(1), "background": "border"])
            return stacked([head] + lanes.flatMap { [rule, $0] }, gap: 6)
        }

        var roadmapRows: Node {
            stacked(graphic.groups.map { lane in
                let plans = lines(of: lane.items).flatMap { $0 }.sorted { ($0.span?.lowerBound ?? 0) < ($1.span?.lowerBound ?? 0) }
                return card([stacked([words(lane.name, bold: true)] + plans.map { item in
                    let span = item.span ?? 0...0, first = graphic.periods[span.lowerBound]
                    return Node("Col", ["gap": 0.5], [words(span.count == 1 ? first : first + " – " + graphic.periods[span.upperBound], color: "secondary"), plan(item)])
                }, gap: 8)])
            })
        }

        // MARK: People and events

        func person(_ item: Item, beside: Bool) -> Node {
            beside ? card([Node("Row", ["gap": .points(14), "align": "start"], [portrait(item, 56), Node("Box", ["flex": 1], [statement(item)])])])
                : card([stacked([portrait(item, 64), statement(item)], gap: 10)])
        }

        /// What somebody says, in the quotation marks of the language, and below it who says it.
        func quote(_ item: Item) -> Node {
            let marks = DataTable.quotationMarks(NumberText(locale: graphic.locale).language)
            var speaker = item
            speaker.text = nil
            let who = item.picture == nil ? statement(speaker) : Node("Row", ["gap": .points(10), "align": "center"], [portrait(item, Measure.portrait), Node("Box", ["flex": 1], [statement(speaker)])])
            return Node("Col", ["padding": .points(14), "radius": "lg", "background": "surface-secondary", "gap": .points(12)], [words(marks.0 + (item.text ?? "") + marks.1), Node("Spacer"), who])
        }

        /// Events by turns above and below the line. A stem leads from each to its dot.
        var alternatingMilestones: Node {
            let pitch = graphic.alternatingPitch(width), wide = 2 * pitch - Measure.gap, items = graphic.items
            func side(_ first: Int) -> Node {
                let events = stride(from: first, to: items.count, by: 2).map { index -> Node in
                    let item = items[index]
                    let text = stacked([words(item.period ?? "", bold: true, color: "secondary"), statement(item)], gap: 2)
                    return Node("Row", ["width": .points(wide), "gap": 0, "align": "stretch", "padding": .literal(.object([("left", .string("4px"))]))], [
                        Node("Box", ["width": .points(2), "background": "border-strong"]),
                        Node("Box", ["flex": 1, "padding": .literal(.object([("left", .string("8px")), (first == 0 ? "bottom" : "top", .string("10px"))]))], [text]),
                    ])
                }
                return Node("Row", ["gap": .points(Measure.gap), "align": first == 0 ? "end" : "start"], (first == 0 ? [] : [Node("Box", ["width": .points(pitch - Measure.gap)])]) + events)
            }
            var line = Canvas(width: width, height: 10)
            line.line([(0, 5), (width, 5)], color: "border-strong", 1.5)
            for index in items.indices { line.add(dot, Double(index) * pitch, 0) }
            return Node("Col", ["gap": 0], [side(0), line.node, side(1)])
        }

        var dot: Node { Node("Box", ["width": .points(10), "height": .points(10), "radius": "full", "background": "accent-100"]) }

        var milestones: Node? {
            let count = graphic.items.count, slot = graphic.columnWidth(count, width)
            let times = Node("Row", ["gap": .points(Measure.gap), "align": "end"], graphic.items.map { item in
                Node("Box", ["width": .points(slot)], [words(item.period ?? "", bold: true, color: "secondary")])
            })
            var line = Canvas(width: width, height: 10)
            line.line([(0, 5), (width, 5)], color: "border-strong", 1.5)
            for index in 0..<count { line.add(dot, Double(index) * (slot + Measure.gap), 0) }
            let events = Node("Row", ["gap": .points(Measure.gap), "align": "start"], graphic.items.map { item in Node("Box", ["width": .points(slot)], [statement(item)]) })
            return stacked([times, line.node, events])
        }

        var milestoneRows: Node {
            let names = min(120, width * 0.26), count = graphic.items.count
            // The time stands above the words where its longest word has no room beside them.
            let isAbove = longestWord(graphic.items.compactMap(\.period)) > names
            return Node("Col", ["gap": 0], graphic.items.enumerated().map { index, item in
                let last = index == count - 1, half = attempt.size * 0.71
                func rail(_ height: Double?) -> Node {
                    var attributes: [String: Attr] = ["width": .points(2), "background": "border"]
                    if let height { attributes["height"] = .points(height) } else { attributes["flex"] = 1 }
                    return Node("Box", attributes)
                }
                let above = index == 0 ? Node("Box", ["height": .points(half - 5), "width": .points(2)]) : rail(half - 5)
                let period = words(item.period ?? "", bold: true, color: "secondary")
                return Node("Row", ["gap": .points(12), "align": "stretch"], (isAbove ? [] : [Node("Box", ["width": .points(names)], [period])]) + [
                    Node("Col", ["gap": 0, "align": "center", "width": .points(10)], [above, dot] + (last ? [] : [rail(nil)])),
                    Node("Box", ["flex": 1, "padding": .literal(.object([("bottom", .string(last ? "0px" : "16px"))]))], (isAbove ? [period] : []) + [statement(item)]),
                ])
            })
        }
    }
}

/// Shapes and widgets at points of a drawing, in the order they are added.
struct Canvas {
    let width: Double, height: Double
    private var items: [Node] = []

    init(width: Double, height: Double) { (self.width, self.height) = (width, height) }

    mutating func add(_ node: Node, _ x: Double, _ y: Double) { items.append(Node("OverlayItem", ["x": .number(Self.rounded(x)), "y": .number(Self.rounded(y))], [node])) }
    mutating func line(_ points: [(Double, Double)], color: Attr, _ width: Double) {
        add(Node("Shape", ["kind": "polyline", "points": .text(Self.source(points)), "color": color, "strokeWidth": .number(width)]), 0, 0)
    }
    mutating func polygon(_ points: [(Double, Double)], fill: Attr) {
        add(Node("Shape", ["kind": "polygon", "points": .text(Self.source(points)), "fill": fill, "strokeWidth": 0]), 0, 0)
    }
    /// An arrow head with its tip at `tip`, along the unit vector `along`.
    mutating func head(_ tip: (Double, Double), _ along: (Double, Double)) {
        let base = (tip.0 - along.0 * 9, tip.1 - along.1 * 9)
        polygon([(tip.0 + along.0, tip.1 + along.1), (base.0 - along.1 * 5, base.1 + along.0 * 5), (base.0 + along.1 * 5, base.1 - along.0 * 5)], fill: "border-strong")
    }
    var node: Node { Node("Overlay", ["width": .points(width), "height": .points(height)], items) }

    /// Two decimals are enough for any screen and keep the markup readable.
    private static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
    private static func source(_ points: [(Double, Double)]) -> String { points.map { "\(Attr.number(rounded($0.0))),\(Attr.number(rounded($0.1)))" }.joined(separator: " ") }
}
