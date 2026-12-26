// SPDX-License-Identifier: Apache-2.0

extension LayoutEngine {
    struct TableCellPlacement { var widget: Widget; var column: Int; var span: Int; var rows = 1 }
    struct TableLayout {
        var columns: [Double]
        var gap: Double
        var rows: [(cells: [TableCellPlacement], height: Double, header: Bool)]
        /// Space between rows: half above the rule, half below.
        var rowSpacing: Double
        var width: Double { columns.reduce(0, +) + gap * Double(max(0, columns.count - 1)) }
        var height: Double {
            rows.map(\.height).reduce(0, +) + Double(max(0, rows.count - 1)) * (rowSpacing + 1)
        }
    }

    static let tableColumnGap = 12.0
    static let tableRowSpacing = 12.0

    /// The cells of every row in the first columns that no cell above still covers.
    func tableCells(_ w: Widget) -> [[TableCellPlacement]] {
        /// For each column the first row that is free again.
        var free: [Int] = []
        return w.children.enumerated().map { index, row in
            var column = 0
            return row.children.map { cell in
                let span = max(1, min(24, Int(cell["colSpan"]?.number ?? 1)))
                // As in HTML, a cell ends with the table's last row at the latest.
                let rows = max(1, min(w.children.count - index, Int(min(1000, cell["rowSpan"]?.number ?? 1))))
                if cell["colSize"] != nil { note(.notYetSupported, "colSize is not drawn yet; the column takes its natural width", cell) }
                while (column..<column + span).contains(where: { $0 < free.count && free[$0] > index }) { column += 1 }
                while free.count < column + span { free.append(0) }
                for c in column..<column + span { free[c] = index + rows }
                defer { column += span }
                return TableCellPlacement(widget: cell, column: column, span: span, rows: rows)
            }
        }
    }

    /// Column widths: natural widths when they fit, grown in proportion to fill the width; shrunk
    /// towards each column's minimum when they do not.
    func tableGap(_ w: Widget) -> Double {
        let s = style(w)
        return s.columnGap ?? (w["gap"] == nil ? Self.tableColumnGap : s.gap)
    }

    /// Natural and minimum width of each column.
    func tableColumns(_ w: Widget, _ cells: [[TableCellPlacement]]) -> (natural: [Double], minimum: [Double]) {
        let gap = tableGap(w)
        let count = cells.joined().map { $0.column + $0.span }.max() ?? 0
        var natural = [Double](repeating: 0, count: count)
        var minimum = [Double](repeating: 0, count: count)
        for row in cells {
            for cell in row where cell.span == 1 {
                natural[cell.column] = max(natural[cell.column], measure(cell.widget, nil).width)
                minimum[cell.column] = max(minimum[cell.column], minimumWidth(cell.widget))
            }
        }
        // Spanning cells widen their columns evenly where they need more room.
        for row in cells {
            for cell in row where cell.span > 1 {
                let range = cell.column..<(cell.column + cell.span)
                let inner = gap * Double(cell.span - 1)
                let need = measure(cell.widget, nil).width - (range.map { natural[$0] }.reduce(0, +) + inner)
                if need > 0 { for c in range { natural[c] += need / Double(cell.span) } }
                let needMin = minimumWidth(cell.widget) - (range.map { minimum[$0] }.reduce(0, +) + inner)
                if needMin > 0 { for c in range { minimum[c] += needMin / Double(cell.span) } }
            }
        }
        return (natural, minimum)
    }

    func tableLayout(_ w: Widget, _ available: Double?) -> TableLayout {
        let gap = tableGap(w)
        let rowSpacing = style(w).rowGap ?? Self.tableRowSpacing
        let cells = tableCells(w)
        let (natural, minimum) = tableColumns(w, cells)
        let count = natural.count
        var widths = natural
        if let available, count > 0 {
            let space = max(0, available - gap * Double(count - 1))
            let total = widths.reduce(0, +)
            if total > space + 0.001 {
                let give = zip(widths, minimum).map { max(0, $0 - $1) }
                let giveTotal = give.reduce(0, +)
                if giveTotal > 0 {
                    let ratio = min(1, (total - space) / giveTotal)
                    widths = zip(widths, give).map { $0 - $1 * ratio }
                }
                if widths.reduce(0, +) > space + 0.5 {
                    note(.overflow, "the table needs \(Int(widths.reduce(0, +) + gap * Double(count - 1))) pt but has \(Int(available)) pt", w)
                }
            } else if total > 0 {
                widths = widths.map { $0 + (space - total) * $0 / total }
            } else {
                widths = widths.map { _ in space / Double(count) }
            }
        }
        var rows: [(cells: [TableCellPlacement], height: Double, header: Bool)] = []
        for (row, placements) in zip(w.children, cells) {
            let height = placements.filter { $0.rows == 1 }.map { measure($0.widget, spanWidth(widths, $0, gap)).height }.max() ?? 0
            rows.append((placements, height, row.isTrue("header")))
        }
        // Cells over several rows make those rows higher evenly where they need more room.
        for (index, placements) in cells.enumerated() {
            for cell in placements where cell.rows > 1 {
                let range = index..<(index + cell.rows)
                let need = measure(cell.widget, spanWidth(widths, cell, gap)).height - range.map { rows[$0].height }.reduce(0, +)
                    - Double(cell.rows - 1) * (rowSpacing + 1)
                if need > 0 { for r in range { rows[r].height += need / Double(cell.rows) } }
            }
        }
        return TableLayout(columns: widths, gap: gap, rows: rows, rowSpacing: rowSpacing)
    }

    func spanWidth(_ widths: [Double], _ cell: TableCellPlacement, _ gap: Double) -> Double {
        let end = min(widths.count, cell.column + cell.span)
        guard cell.column < end else { return 0 }
        return widths[cell.column..<end].reduce(0, +) + gap * Double(end - cell.column - 1)
    }

    func tableMinimumWidth(_ w: Widget) -> Double {
        let minimum = tableColumns(w, tableCells(w)).minimum
        return minimum.reduce(0, +) + tableGap(w) * Double(max(0, minimum.count - 1))
    }

    func placeTable(_ w: Widget, _ rect: Rect) -> [SceneItem] {
        let layout = tableLayout(w, rect.width)
        var items: [SceneItem] = []
        var y = rect.y
        let offsets = layout.columns.indices.map { i in layout.columns[..<i].reduce(0, +) + layout.gap * Double(i) }
        /// For each column the first row whose upper rule is drawn again.
        var covered = [Int](repeating: 0, count: layout.columns.count)
        for (index, row) in layout.rows.enumerated() {
            if index > 0, w.children[index]["divider"]?.bool == false {
                y += layout.rowSpacing + 1
            } else if index > 0 {
                y += layout.rowSpacing / 2
                let color = layout.rows[index - 1].header && !row.header ? theme.border : theme.borderSubtle
                for rule in tableRules(layout, offsets, index, covered.map { $0 > index }, rect) {
                    items.append(.path(.roundedRect(Rect(x: rule.lowerBound, y: y, width: rule.upperBound - rule.lowerBound, height: 1), radius: 0), fill: color, stroke: nil))
                }
                y += 1 + layout.rowSpacing / 2
            }
            for cell in row.cells {
                let width = spanWidth(layout.columns, cell, layout.gap)
                let height = measure(cell.widget, width).height
                let room = (index..<index + cell.rows).map { layout.rows[$0].height }.reduce(0, +) + Double(cell.rows - 1) * (layout.rowSpacing + 1)
                for c in cell.column..<min(covered.count, cell.column + cell.span) { covered[c] = index + cell.rows }
                let dy: Double = switch cell.widget.string("vAlign") ?? w.children[index].string("vAlign") {
                case "center", "middle": (room - height) / 2
                case "end", "bottom": room - height
                default: 0
                }
                let x = rect.x + (cell.column < offsets.count ? offsets[cell.column] : 0)
                items += place(cell.widget, in: Rect(x: x, y: y + dy, width: width, height: height))
            }
            y += row.height
        }
        return items
    }

    /// The pieces of the rule above row `index`. It leaves out the columns of cells that go on below
    /// it, and between two header rows it parts where a heading over several columns begins or ends.
    func tableRules(_ layout: TableLayout, _ offsets: [Double], _ index: Int, _ covered: [Bool], _ rect: Rect) -> [Range<Double>] {
        var parts: Set<Int> = []
        if layout.rows[index].header, layout.rows[index - 1].header {
            for cell in layout.rows[index - 1].cells where cell.span > 1 { parts.formUnion([cell.column, cell.column + cell.span]) }
        }
        var rules: [Range<Double>] = []
        var column = 0
        while column < covered.count {
            guard !covered[column] else { column += 1; continue }
            let first = column
            repeat { column += 1 } while column < covered.count && !covered[column] && !parts.contains(column)
            let end = column == covered.count ? rect.width : offsets[column - 1] + layout.columns[column - 1]
            if end > offsets[first] { rules.append((rect.x + offsets[first])..<(rect.x + end)) }
        }
        return rules.isEmpty && !covered.contains(true) ? [rect.x..<(rect.x + rect.width)] : rules
    }
}
