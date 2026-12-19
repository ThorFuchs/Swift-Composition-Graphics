// SPDX-License-Identifier: Apache-2.0

extension LayoutEngine {
    struct TableCellPlacement { var widget: Widget; var column: Int; var span: Int }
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

    func tableCells(_ w: Widget) -> [[TableCellPlacement]] {
        w.children.map { row in
            var column = 0
            return row.children.map { cell in
                let span = max(1, min(24, Int(cell["colSpan"]?.number ?? 1)))
                if (cell["rowSpan"]?.number ?? 1) > 1 { note(.notYetSupported, "rowSpan is not drawn yet; the cell takes one row", cell) }
                if cell["colSize"] != nil { note(.notYetSupported, "colSize is not drawn yet; the column takes its natural width", cell) }
                defer { column += span }
                return TableCellPlacement(widget: cell, column: column, span: span)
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
        let count = cells.map { $0.last.map { $0.column + $0.span } ?? 0 }.max() ?? 0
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
            let height = placements.map { measure($0.widget, spanWidth(widths, $0, gap)).height }.max() ?? 0
            rows.append((placements, height, row.isTrue("header")))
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
        for (index, row) in layout.rows.enumerated() {
            if index > 0 {
                y += layout.rowSpacing / 2
                let color = layout.rows[index - 1].header && !row.header ? theme.border : theme.borderSubtle
                items.append(.path(.roundedRect(Rect(x: rect.x, y: y, width: rect.width, height: 1), radius: 0), fill: color, stroke: nil))
                y += 1 + layout.rowSpacing / 2
            }
            for cell in row.cells {
                let width = spanWidth(layout.columns, cell, layout.gap)
                let height = measure(cell.widget, width).height
                let dy: Double = switch cell.widget.string("vAlign") ?? w.children[index].string("vAlign") {
                case "center", "middle": (row.height - height) / 2
                case "end", "bottom": row.height - height
                default: 0
                }
                let x = rect.x + (cell.column < offsets.count ? offsets[cell.column] : 0)
                items += place(cell.widget, in: Rect(x: x, y: y + dy, width: width, height: height))
            }
            y += row.height
        }
        return items
    }
}
