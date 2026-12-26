// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// A user journey: how good each step of something people do felt to them.
///
/// The steps stand from left to right below their phase. A face at one of five heights shows the stated
/// score, so that low points stand out. Steps that do not fit beside each other continue in a further band.
///
/// ```json
/// { "schemaVersion": 1,
///   "journey": {
///     "steps": [ { "section": "Arrive", "step": "Find the entrance", "score": 2, "actors": ["Visitor"] },
///                { "section": "Borrow", "step": "Pick two novels", "score": 5 } ] },
///   "frame": { "width": 640, "height": 320, "unit": "pt" } }
/// ```
public struct UserJourney: Sendable, Equatable {
    /// One step.
    public struct Step: Sendable, Equatable {
        /// The phase the step belongs to. The steps of a phase follow one another.
        public var section: String
        /// What people do. A phase has each step once.
        public var step: String
        /// How it felt, from 1 (bad) to 5 (good).
        public var score: Int
        /// Who takes part.
        public var actors: [String]

        /// A step of `section`.
        public init(section: String, step: String, score: Int, actors: [String] = []) {
            self.section = section; self.step = step; self.score = score; self.actors = actors
        }
    }

    /// The title above the journey.
    public var title: String?
    /// The BCP 47 tag that selects the words of the scale: English, German or French.
    public var locale: String?
    /// The steps from first to last.
    public let steps: [Step]

    /// The most steps a journey admits, and the most people in one step.
    public static let maximumSteps = 200, maximumActors = 12
    /// The narrowest a step gets, in points.
    public static let minimumStepWidth = 112.0

    // MARK: Decoding

    /// Reads the `journey` object of a document.
    /// - Throws: `CompositionError` with the JSON pointer of the offending value.
    public init(wire: JSONValue) throws {
        let at = "/journey", journey = try DataTable.object(wire, ["title", "locale", "steps"], at)
        title = try DataTable.optionalText(journey["title"], at + "/title")
        locale = try DataTable.optionalText(journey["locale"], at + "/locale")
        let rows = try DataTable.array(journey, "steps", at)
        guard (1...Self.maximumSteps).contains(rows.count) else { throw CompositionError(.schema, "journey.steps.count", pointer: at + "/steps") }
        steps = try rows.enumerated().map { try Self.step($1, at + "/steps/\($0)") }
        var finished: Set<String> = [], names: Set<String> = []
        for (index, step) in steps.enumerated() {
            let pointer = at + "/steps/\(index)"
            if index > 0, steps[index - 1].section != step.section {
                finished.insert(steps[index - 1].section)
                names = []
                guard !finished.contains(step.section) else { throw CompositionError(.semantic, "journey.section.split", pointer: pointer + "/section") }
            }
            guard names.insert(step.step).inserted else { throw CompositionError(.semantic, "journey.step.duplicate", pointer: pointer + "/step") }
        }
    }

    private static func step(_ wire: JSONValue, _ at: String) throws -> Step {
        let o = try DataTable.object(wire, ["section", "step", "score", "actors"], at)
        let section = try DataTable.text(o["section"], at + "/section"), name = try DataTable.text(o["step"], at + "/step")
        guard let value = o["score"] else { throw CompositionError(.schema, "required", pointer: at + "/score") }
        guard let score = value.number?.intValue, (1...5).contains(score) else { throw CompositionError(.schema, "journey.score", pointer: at + "/score") }
        var step = Step(section: section, step: name, score: score)
        if o["actors"] != nil {
            let actors = try DataTable.array(o, "actors", at)
            guard (1...maximumActors).contains(actors.count) else { throw CompositionError(.schema, "journey.actors.count", pointer: at + "/actors") }
            for (index, value) in actors.enumerated() {
                let pointer = at + "/actors/\(index)", actor = try DataTable.text(value, pointer)
                guard !step.actors.contains(actor) else { throw CompositionError(.semantic, "journey.actor.duplicate", pointer: pointer) }
                step.actors.append(actor)
            }
        }
        return step
    }

    // MARK: Lowering

    /// The column of the scale, the distance between two scores, the radius of a face and the gap between steps.
    static let scaleWidth = 56.0, rise = 24.0, radius = 11.0, gap = 8.0

    /// The narrowest a journey gets: the scale and one step.
    static var minimumWidth: Double { scaleWidth + minimumStepWidth }

    /// How many steps stand beside each other in `width` points. The bands are filled evenly, so that no step is left alone.
    func stepsInBand(width: Double, scaleWidth: Double = Self.scaleWidth, stepWidth: Double = Self.minimumStepWidth) -> Int {
        let room = max(1, Int((width - scaleWidth) / stepWidth))
        let bands = (steps.count + room - 1) / room
        return (steps.count + bands - 1) / bands
    }

    /// Lowers the journey to `width` points.
    func element(width: Double) -> Node {
        let language = NumberText(locale: locale).language, count = stepsInBand(width: width)
        let stepWidth = (width - Self.scaleWidth) / Double(count)
        var parts = stride(from: 0, to: steps.count, by: count).map { band($0..<min($0 + count, steps.count), stepWidth, language) }
        if let title { parts.insert(Node("Title", ["value": .text(DataTable.literal(title)), "size": "sm"]), at: 0) }
        return Node("Col", ["gap": 4], parts)
    }

    private func band(_ range: Range<Int>, _ stepWidth: Double, _ language: String) -> Node {
        var phases: [(name: String, count: Int)] = []
        for step in steps[range] {
            if phases.last?.name == step.section { phases[phases.count - 1].count += 1 } else { phases.append((step.section, 1)) }
        }
        let headings = phases.flatMap { phase in
            [Node("Box", ["width": .points(Double(phase.count) * stepWidth - Self.gap), "padding": .literal(.object([("x", .string("8px")), ("y", .string("4px"))])),
                          "radius": "sm", "background": "surface-secondary"], [
                Self.words(phase.name, ["size": "xs", "weight": "semibold", "textAlign": "center"]),
            ]), GanttChart.box(Self.gap)]
        }
        let labels = steps[range].flatMap { step in
            [Node("Col", ["width": .points(stepWidth - Self.gap), "gap": 0.5], [Self.words(step.step, ["size": "sm", "textAlign": "center"])]
                  + (step.actors.isEmpty ? [] : [Node("Caption", ["value": .text(step.actors.map(DataTable.literal).joined(separator: ", ")), "size": "sm", "textAlign": "center"])])),
             GanttChart.box(Self.gap)]
        }
        return Node("Col", ["gap": 2], [
            Node("Row", ["gap": 0, "align": "stretch"], [GanttChart.box(Self.scaleWidth)] + headings),
            curve(range, stepWidth, language),
            Node("Row", ["gap": 0, "align": "start"], [GanttChart.box(Self.scaleWidth)] + labels),
        ])
    }

    /// The faces of a band at their heights, on the lines of the five scores.
    private func curve(_ range: Range<Int>, _ stepWidth: Double, _ language: String) -> Node {
        let width = Self.scaleWidth + Double(range.count) * stepWidth, top = Self.radius + 2
        func y(_ score: Int) -> Double { top + Double(5 - score) * Self.rise }
        func center(_ index: Int) -> (x: Double, y: Double) {
            (Self.scaleWidth + (Double(index - range.lowerBound) + 0.5) * stepWidth - Self.gap / 2, y(steps[index].score))
        }
        func at(_ x: Double, _ y: Double, _ node: Node) -> Node { Node("OverlayItem", ["x": .number(x), "y": .number(y)], [node]) }
        func line(_ points: [(x: Double, y: Double)], _ color: Attr, _ width: Double) -> Node {
            Node("Shape", ["kind": "polyline", "points": .text(points.map { "\($0.x),\($0.y)" }.joined(separator: " ")), "color": color, "strokeWidth": .number(width)])
        }
        var items = (1...5).map { at(0, 0, line([(Self.scaleWidth, y($0)), (width - Self.gap, y($0))], "subtle", 1)) }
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
        if points.count > 1 { items.append(at(0, 0, line(points, "strong", 2))) }
        for index in range {
            let point = center(index)
            items += Self.face(steps[index], language).map { at(point.x, point.y, $0) }
        }
        return Node("Overlay", ["width": .points(width), "height": .points(top * 2 + 4 * Self.rise)], items)
    }

    /// A face around the origin: its mouth, its height and its color say the same.
    private static func face(_ step: Step, _ language: String) -> [Node] {
        let color: Attr = switch step.score { case 1: "danger"; case 2: "warning"; case 3: "secondary"; default: "success" }
        // The mouth of a score of 3 is straight. Two points below the middle it opens downwards, two points above upwards.
        let bend = Double(step.score - 3) * 3, mouth = 4.0 - bend / 3
        let alt = "\(step.step): " + DataTable.word(language, "\(step.score) of 5", de: "\(step.score) von 5", fr: "\(step.score) sur 5")
        func circle(_ x: Double, _ y: Double, _ r: Double) -> String { "M\(x - r) \(y)A\(r) \(r) 0 1 1 \(x + r) \(y)A\(r) \(r) 0 1 1 \(x - r) \(y)Z" }
        return [
            Node("Shape", ["kind": "path", "d": .text(circle(0, 0, radius)), "fill": "surface", "color": color, "strokeWidth": 2, "alt": .text(alt)]),
            Node("Shape", ["kind": "path", "d": .text(circle(-3.6, -2.6, 1.4) + circle(3.6, -2.6, 1.4)), "fill": color, "strokeWidth": 0]),
            Node("Shape", ["kind": "path", "d": .text("M-5 \(mouth)Q0 \(mouth + bend) 5 \(mouth)"), "color": color, "strokeWidth": 1.8]),
        ]
    }

    static func words(_ text: String, _ attributes: [String: Attr]) -> Node {
        Node("Text", attributes.merging(["value": .text(DataTable.literal(text))]) { $1 })
    }
}

extension ProfileTemplates {
    /// Lowers a journey to a widget tree. It is as wide as the frame, or wider if the scale and one step need it.
    public func lower(_ journey: UserJourney, frame: CompositionFrame) -> Result {
        let padding = frame.padding?.doubleValue ?? 0
        let width = max((frame.width.doubleValue ?? 480) - 2 * padding, UserJourney.minimumWidth)
        let root = Node("Box", ["padding": .points(padding), "background": "surface"], [finish == .refined ? journey.refined(width: width) : journey.element(width: width)])
        return Result(element: root.element, markup: root.markup, width: width + 2 * padding, notes: [], limitations: [])
    }
}
