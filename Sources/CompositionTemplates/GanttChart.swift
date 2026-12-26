// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// A Gantt chart: the tasks of a plan as bars from their first to their last day.
///
/// Every task has a row of its own, in the given order. A task without a last day is a milestone and drawn
/// as a diamond. The days run from left to right at one scale, which follows from the plan and the frame.
///
/// ```json
/// { "schemaVersion": 1,
///   "gantt": {
///     "tasks": [ { "section": "Build", "task": "Hall", "start": "2027-03-12", "end": "2027-03-24",
///                  "state": "active", "critical": true },
///                { "section": "Open", "task": "Opening", "start": "2027-03-27" } ] },
///   "frame": { "width": 720, "height": 320, "unit": "pt" } }
/// ```
public struct GanttChart: Sendable, Equatable {
    /// How far a task is.
    public enum State: String, Sendable, CaseIterable {
        /// Finished.
        case done
        /// Being worked on.
        case active
        /// Not begun.
        case open
    }

    /// One task or milestone.
    public struct Task: Sendable, Equatable {
        /// The part of the plan it belongs to.
        public var section: String?
        /// What is done. A section has each task once.
        public var task: String
        /// The first day, as `YYYY-MM-DD`.
        public var start: String
        /// The last day, which still belongs to the task. Without it, the task is a milestone.
        public var end: String?
        /// How far it is.
        public var state: State?
        /// Whether a delay would delay the whole plan.
        public var critical: Bool

        var first: CivilDay, last: CivilDay
        var isMilestone: Bool { end == nil }
    }

    /// The title above the chart.
    public var title: String?
    /// The BCP 47 tag that selects the words and the names of the months: English, German or French.
    public var locale: String?
    /// The tasks from top to bottom.
    public let tasks: [Task]

    /// The most tasks a chart admits.
    public static let maximumTasks = 300
    /// The narrowest a chart gets, in points. In a narrower frame it is wider than its frame.
    public static let minimumWidth = 360.0

    // MARK: Decoding

    /// Reads the `gantt` object of a document.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/gantt", chart = try DataTable.object(wire, ["title", "locale", "tasks"], at)
        title = try DataTable.optionalText(chart["title"], at + "/title")
        locale = try DataTable.optionalText(chart["locale"], at + "/locale")
        let rows = try DataTable.array(chart, "tasks", at)
        guard (1...Self.maximumTasks).contains(rows.count) else { throw CompositionError(.schema, "gantt.tasks.count", pointer: at + "/tasks") }
        tasks = try rows.enumerated().map { try Self.task($1, at + "/tasks/\($0)") }
        var finished: Set<String> = [], names: Set<String> = []
        for (index, task) in tasks.enumerated() {
            let pointer = at + "/tasks/\(index)"
            guard (task.section == nil) == (tasks[0].section == nil) else { throw CompositionError(.semantic, "gantt.section.missing", pointer: pointer) }
            if index > 0, let before = tasks[index - 1].section, before != task.section {
                finished.insert(before)
                names = []
                if let section = task.section, finished.contains(section) {
                    throw CompositionError(.semantic, "gantt.section.split", pointer: pointer + "/section")
                }
            }
            guard names.insert(task.task).inserted else { throw CompositionError(.semantic, "gantt.task.duplicate", pointer: pointer + "/task") }
        }
    }

    private static func task(_ wire: JSONValue, _ at: String) throws -> Task {
        let o = try DataTable.object(wire, ["section", "task", "start", "end", "state", "critical"], at)
        func day(_ key: String) throws -> (text: String, day: CivilDay) {
            let text = try DataTable.text(o[key], at + "/" + key)
            guard let day = CivilDay(text) else { throw CompositionError(.schema, "gantt.date", pointer: at + "/" + key) }
            return (text, day)
        }
        let name = try DataTable.text(o["task"], at + "/task"), start = try day("start"), end = try o["end"].map { _ in try day("end") }
        guard end.map({ $0.day >= start.day }) ?? true else { throw CompositionError(.semantic, "gantt.end.beforeStart", pointer: at + "/end") }
        var task = Task(section: try DataTable.optionalText(o["section"], at + "/section"), task: name, start: start.text, end: end?.text,
                        state: nil, critical: false, first: start.day, last: end?.day ?? start.day)
        if let value = o["state"] {
            guard let state = value.string.flatMap(State.init(rawValue:)) else { throw CompositionError(.schema, "gantt.state", pointer: at + "/state") }
            task.state = state
        }
        if let value = o["critical"] {
            guard let critical = value.bool else { throw CompositionError(.schema, "type.boolean", pointer: at + "/critical") }
            task.critical = critical
        }
        return task
    }

    // MARK: Lowering

    /// Lowers the chart to `width` points.
    func element(width: Double) -> Node {
        let language = NumberText(locale: locale).language
        // The names take what the longest one needs, about 8 points for each character, but leave most of the room to the days.
        let longest = tasks.map(\.task.count).max() ?? 0
        let names = min(max(Double(longest) * 8 + 12, 72), (width * 0.38).rounded())
        let scale = Scale(first: tasks.map(\.first).min()!, last: tasks.map(\.last).max()!, width: width - names)
        let stated = tasks.contains { $0.state != nil }

        var rows = scale.header(language).map { Node("Row", ["gap": 0, "align": "stretch"], [Self.box(names)] + $0) }
        for (index, task) in tasks.enumerated() {
            if let section = task.section, index == 0 || tasks[index - 1].section != section {
                rows.append(Node("Box", ["padding": .literal(.object([("x", .string("8px")), ("y", .string("3px"))])), "background": "surface-secondary", "radius": "xs"], [
                    Self.words(section, ["size": "xs", "weight": "semibold", "color": "secondary"]),
                ]))
            }
            let name = Node("Box", ["width": .points(names), "padding": .literal(.object([("right", .string("8px")), ("y", .string("5px"))]))], [
                Self.words(task.task, task.critical ? ["size": "sm", "weight": "semibold"] : ["size": "sm"]),
            ])
            rows.append(Node("Row", ["gap": 0, "align": "stretch"], [name] + scale.row(marks(task, scale, stated: stated, language))))
        }
        var parts = [Node("Col", ["gap": 0], rows)]
        if let title { parts.insert(Node("Title", ["value": .text(DataTable.literal(title)), "size": "sm"]), at: 0) }
        if let legend = legend(stated: stated, language) { parts.append(legend) }
        return Node("Col", ["gap": 3], parts)
    }

    static let barHeight = 14.0, diamond = 14.0

    /// The bar or diamond of a task, and the day beside a diamond where there is room for it.
    func marks(_ task: Task, _ scale: Scale, stated: Bool, _ language: String, refined: Bool = false) -> [Scale.Mark] {
        let days = task.isMilestone ? task.first.text(language) : task.first.text(language) + " \u{2013} " + task.last.text(language)
        var facts = [task.task, days]
        if let state = task.state { facts.append(Self.word(state, language)) }
        if task.critical { facts.append(Self.criticalWord(language)) }
        let alt = facts.joined(separator: ", ")
        guard task.isMilestone else {
            let x = scale.x(task.first), width = max(3, scale.x(CivilDay(number: task.last.number + 1)) - x)
            return [Scale.Mark(x: x, width: width, node: refined ? Self.softBar(task.state, critical: task.critical, stated: stated, width: width, alt: alt)
                : Self.bar(task.state, critical: task.critical, stated: stated, width: width, alt: alt))]
        }
        let x = scale.x(task.first) + scale.dayWidth / 2 - Self.diamond / 2
        var marks = [Scale.Mark(x: x, width: Self.diamond, node: refined ? Self.softDiamond(task.state, critical: task.critical, alt: alt) : Self.diamond(task.state, critical: task.critical, alt: alt))]
        let day = task.first.text(language, year: scale.period.isYears), room = Double(day.count) * 7 + 4
        let caption = { (align: Attr) in Node("Caption", ["value": .text(day), "size": "sm", "textAlign": align, "maxLines": 1]) }
        if x + Self.diamond + 4 + room <= scale.width {
            marks.append(Scale.Mark(x: x + Self.diamond + 4, width: room, node: caption("start")))
        } else if x - 4 - room >= 0 {
            marks.insert(Scale.Mark(x: x - 4 - room, width: room, node: caption("end")), at: 0)
        }
        return marks
    }

    /// Finished work is gray, current work is solid and open work a tint with an outline. A bar without a state is empty among bars with one. Without any state in the chart all bars are solid.
    private static func look(_ state: State?, critical: Bool, plain: Attr) -> [String: Attr] {
        var look: [String: Attr] = switch state {
        case .done?: ["fill": "strong", "strokeWidth": 0]
        case .active?: ["fill": "blue", "strokeWidth": 0]
        case .open?: ["fill": openFill, "color": "blue", "strokeWidth": 1.5]
        case nil: ["fill": plain, "color": "strong", "strokeWidth": plain.isSurface ? 1.5 : 0]
        }
        if critical { look["color"] = "danger"; look["strokeWidth"] = 2.5 }
        return look
    }
    private static let openFill = Attr.literal(.object([("light", .string("blue-100")), ("dark", .string("blue-800"))]))
    private static func bar(_ state: State?, critical: Bool, stated: Bool, width: Double, alt: String?) -> Node {
        var attributes = look(state, critical: critical, plain: stated ? "surface" : "blue")
        attributes.merge(["kind": "rectangle", "width": .points(width), "height": .points(barHeight), "cornerRadius": .points(min(4, width / 2))]) { $1 }
        if let alt { attributes["alt"] = .text(alt) }
        return Node("Shape", attributes)
    }
    private static func diamond(_ state: State?, critical: Bool, alt: String?) -> Node {
        var attributes = look(state, critical: critical, plain: "prose")
        let end = diamond, middle = diamond / 2
        attributes.merge(["kind": "polygon", "points": .text("\(middle),0 \(end),\(middle) \(middle),\(end) 0,\(middle)")]) { $1 }
        if let alt { attributes["alt"] = .text(alt) }
        return Node("Shape", attributes)
    }

    // MARK: Legend

    private func legend(stated: Bool, _ language: String) -> Node? {
        let critical = tasks.contains(where: \.critical)
        guard stated || critical else { return nil }
        var entries: [(Node, String)] = State.allCases.filter { state in tasks.contains { $0.state == state } }.map {
            (Self.bar($0, critical: false, stated: true, width: 22, alt: nil), Self.word($0, language))
        }
        if stated, tasks.contains(where: { !$0.isMilestone && $0.state == nil }) {
            entries.append((Self.bar(nil, critical: false, stated: true, width: 22, alt: nil),
                            DataTable.word(language, "Not stated", de: "Ohne Angabe", fr: "Non précisé")))
        }
        if critical {
            let sample = Node("Shape", ["kind": "rectangle", "width": .points(22), "height": .points(Self.barHeight), "cornerRadius": .points(4), "color": "danger", "strokeWidth": 2.5])
            entries.append((sample, Self.criticalWord(language)))
        }
        if tasks.contains(where: \.isMilestone) {
            entries.append((Self.diamond(nil, critical: false, alt: nil), DataTable.word(language, "Milestone", de: "Meilenstein", fr: "Jalon")))
        }
        return Node("Row", ["wrap": "wrap", "gap": 4, "rowGap": 1], entries.map { sample, word in
            Node("Row", ["gap": 1.5, "align": "center"], [sample, Node("Caption", ["value": .text(word)])])
        })
    }

    static func word(_ state: State, _ language: String) -> String {
        switch state {
        case .done: DataTable.word(language, "Done", de: "Erledigt", fr: "Terminé")
        case .active: DataTable.word(language, "Active", de: "In Arbeit", fr: "En cours")
        case .open: DataTable.word(language, "Open", de: "Offen", fr: "À faire")
        }
    }
    static func criticalWord(_ language: String) -> String { DataTable.word(language, "Critical", de: "Kritisch", fr: "Critique") }

    static func words(_ text: String, _ attributes: [String: Attr]) -> Node {
        Node("Text", attributes.merging(["value": .text(DataTable.literal(text))]) { $1 })
    }
    static func box(_ width: Double) -> Node { Node("Box", ["width": .points(width)]) }
}

private extension Attr {
    /// Whether the value names a surface, on which only an outline shows.
    var isSurface: Bool { if case .value(.string(let name)) = self { name.hasPrefix("surface") } else { false } }
}

extension GanttChart {
    /// The days of a plan along a row, and the periods that its lines and headings mark.
    ///
    /// A row is a sequence of boxes from left to right. So it grows with a name of several lines, and the
    /// lines of the periods still run from the first row to the last.
    struct Scale {
        struct Mark { var x: Double, width: Double, node: Node }
        /// What stands between two lines.
        enum Period: Equatable {
            case day, week, month, quarter
            case years(Int)

            var isYears: Bool { if case .years = self { true } else { false } }
        }

        let first: CivilDay
        /// The day after the last.
        let end: CivilDay
        let width: Double
        /// Room beside the first and last day, so that a diamond on them stays inside.
        static let inset = 8.0
        let dayWidth: Double
        let period: Period
        /// The first days of the periods, as far as they lie in the plan.
        let ticks: [CivilDay]

        init(first: CivilDay, last: CivilDay, width: Double) {
            self.first = first; self.width = width
            let end = CivilDay(number: last.number + 1)
            self.end = end
            dayWidth = (width - 2 * Self.inset) / Double(end.number - first.number)
            let years = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000]
            let periods: [(Period, days: Double, room: Double)] = [(.day, 1, 24), (.week, 7, 28), (.month, 28, 38), (.quarter, 90, 38)] + years.map { (.years($0), 365 * Double($0), 40) }
            let dayWidth = dayWidth
            period = (periods.first { $0.days * dayWidth >= $0.room } ?? periods.last!).0
            ticks = Self.ticks(period, from: first, to: end)
        }

        func x(_ day: CivilDay) -> Double { Self.inset + Double(day.number - first.number) * dayWidth }

        /// The first days of the periods in `first..<end`.
        static func ticks(_ period: Period, from first: CivilDay, to end: CivilDay) -> [CivilDay] {
            let (year, month, _) = first.components
            var day: CivilDay, next: (CivilDay) -> CivilDay
            func months(_ step: Int, from month: Int) {
                day = CivilDay(year: year, month: month)
                next = { let (y, m, _) = $0.components; return CivilDay(year: y + (m - 1 + step) / 12, month: (m - 1 + step) % 12 + 1) }
            }
            day = first
            next = { CivilDay(number: $0.number + 1) }
            switch period {
            case .day: break
            case .week:
                day = CivilDay(number: first.number - first.weekday)
                next = { CivilDay(number: $0.number + 7) }
            case .month: months(1, from: month)
            case .quarter: months(3, from: (month - 1) / 3 * 3 + 1)
            case .years(let step):
                day = CivilDay(year: year / step * step, month: 1)
                next = { CivilDay(year: $0.components.year + step, month: 1) }
            }
            var out: [CivilDay] = []
            while day < end {
                if day >= first { out.append(day) }
                day = next(day)
            }
            return out
        }

        // MARK: Rows

        /// The marks of one row on the lines of the periods. The marks are given from left to right.
        func row(_ marks: [Mark]) -> [Node] {
            var out: [Node] = [], at = 0.0
            func space(to x: Double) { if x - at > 0.01 { out.append(GanttChart.box(x - at)); at = x } }
            func lines(to x: Double) {
                for tick in ticks.map(x(_:)) where tick >= at && tick + 1 <= x {
                    space(to: tick)
                    out.append(Node("Box", ["width": .points(1), "background": "subtle"]))
                    at = tick + 1
                }
                space(to: x)
            }
            for mark in marks {
                lines(to: mark.x)
                out.append(crossing(mark))
                at = mark.x + mark.width
            }
            lines(to: width)
            return out
        }

        /// A mark in the middle of its row, with the lines it crosses above and below it.
        private func crossing(_ mark: Mark) -> Node {
            var lines: [Node] = [], at = 0.0
            for tick in ticks.map({ x($0) - mark.x }) where tick >= at && tick + 1 <= mark.width {
                if tick > at { lines.append(GanttChart.box(tick - at)) }
                lines.append(Node("Box", ["width": .points(1), "background": "subtle"]))
                at = tick + 1
            }
            let attributes: [String: Attr] = ["width": .points(mark.width), "gap": 0, "justify": "center", "align": "stretch"]
            guard !lines.isEmpty else { return Node("Col", attributes, [mark.node]) }
            let rest = Node("Row", ["gap": 0, "align": "stretch", "flex": 1], lines)
            return Node("Col", attributes, [rest, mark.node, rest])
        }

        /// The rows of headings: the months or years, and below them the periods between the lines.
        func header(_ language: String) -> [[Node]] {
            // A heading stands over its period and is left out where it does not fit. The first period may have begun before the plan.
            func labels(_ days: [CivilDay], _ candidates: (CivilDay) -> [String], _ attributes: [String: Attr], digit: Double) -> [Node] {
                var out: [Node] = [], at = 0.0
                for (index, day) in days.enumerated() {
                    let start = max(Self.inset, x(day)), stop = index + 1 < days.count ? x(days[index + 1]) : width
                    if start > at { out.append(GanttChart.box(start - at)) }
                    let text = candidates(day).first { Double($0.count) * digit + 4 <= stop - start }
                    out.append(text.map { Node("Text", attributes.merging(["value": .text($0), "width": .points(stop - start), "maxLines": 1]) { $1 }) } ?? GanttChart.box(stop - start))
                    at = stop
                }
                return out
            }
            func covering(_ period: Period) -> [CivilDay] {
                let ticks = Self.ticks(period, from: first, to: end)
                return ticks.first == first ? ticks : [first] + ticks
            }
            let upper: [Node]? = switch period {
            case .day, .week:
                labels(covering(.month), { day in
                    let (year, month, _) = day.components
                    return [false, true].map { CivilDay.month(month, language, short: $0) + "\u{00A0}\(year)" }
                }, ["size": "xs", "weight": "semibold"], digit: 7.5)
            case .month, .quarter: labels(covering(.years(1)), { ["\($0.components.year)"] }, ["size": "xs", "weight": "semibold"], digit: 7.5)
            case .years: nil
            }
            let lower = labels([.month, .quarter, .years(1)].contains(period) ? covering(period) : ticks, { day in
                let (year, month, number) = day.components
                return switch period {
                case .day, .week: ["\(number)"]
                case .month: [CivilDay.month(month, language, short: true)]
                case .quarter: [(language == "fr" ? "T" : "Q") + "\((month - 1) / 3 + 1)"]
                case .years: ["\(year)"]
                }
            }, ["size": "xs", "color": "secondary"], digit: 7)
            return [upper, lower].compactMap { $0 }
        }
    }
}

extension ProfileTemplates {
    /// Lowers a Gantt chart to a widget tree. It is as wide as the frame, but at least ``GanttChart/minimumWidth``.
    public func lower(_ chart: GanttChart, frame: CompositionFrame) -> Result {
        let padding = frame.padding?.doubleValue ?? 0
        let width = max((frame.width.doubleValue ?? 480) - 2 * padding, GanttChart.minimumWidth)
        let root = Node("Box", ["padding": .points(padding), "background": "surface"], [finish == .refined ? chart.refined(width: width) : chart.element(width: width)])
        return Result(element: root.element, markup: root.markup, width: width + 2 * padding, notes: [], limitations: [])
    }
}
