// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import struct CompositionLayout.SceneText // DiagramKit 0.4 has one too.
import DiagramKit
import Foundation
import Testing
@testable import CompositionTemplates

/// What a drawing shows: its text, and its shapes by their alternative text.
private struct Shown {
    var texts: [SceneText] = []
    var shapes: [String: Rect] = [:]
    let size: Size, diagnostics: Int

    init(_ block: String, _ body: String, width: Int = 720, appearance: DiagramAppearance = .light) throws {
        var request = DiagramRequest(language: .composition, source: Self.document(block, body, width: width))
        request.appearance = appearance
        let drawing = try CompositionDiagramEngine.drawing(for: request)
        size = drawing.scene.size
        diagnostics = drawing.diagnostics.count
        collect(drawing.scene.items)
    }
    static func document(_ block: String, _ body: String, width: Int = 720) -> String {
        #"{"schemaVersion": 1, "\#(block)": {\#(body)}, "frame": {"width": \#(width), "height": 100, "unit": "pt"}}"#
    }
    private mutating func collect(_ items: [SceneItem]) {
        for item in items {
            switch item {
            case .text(let run): texts.append(run)
            case .group(let children, _, _): collect(children)
            case .labeled(let children, let label):
                if case .path(let path, _, _)? = children.first, let bounds = path.bounds { shapes[label.replacingOccurrences(of: "\u{A0}", with: " ")] = bounds }
                collect(children)
            default: break
            }
        }
    }
    var words: [String] { texts.map { $0.text.replacingOccurrences(of: "\u{A0}", with: " ") } }
    func shape(_ prefix: String) -> Rect? { shapes.first { $0.key.hasPrefix(prefix) }?.value }

    static func refusal(_ block: String, _ body: String) -> String {
        do { _ = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: document(block, body))); return "accepted" } catch { return "\(error)" }
    }
}

private func example(_ path: String) throws -> String {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appending(path: "Examples/" + path), encoding: .utf8)
}

@Suite struct CivilDayTests {
    @Test func daysAreCountedLikeTheGregorianCalendar() throws {
        #expect(CivilDay("1970-01-01")?.number == 0 && CivilDay("2000-03-01")?.number == 11_017 && CivilDay("1969-12-31")?.number == -1)
        #expect(CivilDay("2027-03-01")?.weekday == 0 && CivilDay("1969-12-28")?.weekday == 6)
        for text in ["2027-02-29", "1900-02-29", "2027-04-31", "2027-13-01", "2027-00-10", "2027-01-00", "2027-1-1", "2027-01-01T00", "+027-01-01"] {
            #expect(CivilDay(text) == nil, "\(text)")
        }
        #expect(CivilDay("2000-02-29") != nil && CivilDay("0000-01-01") != nil && CivilDay("9999-12-31") != nil)
        // Every day from 1599 to 2401 follows the one before it.
        var previous = CivilDay(year: 1599, month: 1).components
        for number in CivilDay(year: 1599, month: 1).number + 1..<CivilDay(year: 2401, month: 1).number {
            let day = CivilDay(number: number), now = day.components
            let follows = now.day == previous.day + 1 && now.month == previous.month && now.year == previous.year
                || now.day == 1 && previous.day >= 28 && (now.year * 12 + now.month == previous.year * 12 + previous.month + 1)
            guard follows, CivilDay(year: now.year, month: now.month, day: now.day) == day else { Issue.record("\(now) after \(previous)"); return }
            previous = now
        }
    }
}

@Suite struct GanttChartTests {
    @Test func barsCoverTheirFirstAndLastDayAtOneScale() throws {
        let shown = try Shown("gantt", #""tasks": [{"task": "A", "start": "2027-03-01", "end": "2027-03-04"}, {"task": "B", "start": "2027-03-05", "end": "2027-03-05"}, {"task": "C", "start": "2027-03-04", "end": "2027-03-08"}, {"task": "M", "start": "2027-03-05"}]"#)
        let a = try #require(shown.shape("A,")), b = try #require(shown.shape("B,")), c = try #require(shown.shape("C,")), m = try #require(shown.shape("M,"))
        let day = b.width
        #expect(abs(a.width - 4 * day) < 0.01 && abs(c.width - 5 * day) < 0.01)
        #expect(abs(a.maxX - b.x) < 0.01 && abs(c.x - (a.maxX - day)) < 0.01)
        #expect(abs(m.x + m.width / 2 - (b.x + day / 2)) < 0.01, "a milestone stands in the middle of its day")
        #expect(a.y < b.y && b.y < c.y && c.y < m.y)
        #expect(shown.words.contains("March 2027") && shown.words.contains("5 Mar"))
        #expect(!shown.words.contains("Milestone"), "a plan without states needs no legend")
        #expect(shown.size.width == 720 && shown.diagnostics == 0)
    }

    @Test func periodsFollowThePlanAndTheFrame() {
        func scale(_ end: String, _ width: Double = 500) -> GanttChart.Scale { .init(first: CivilDay("2026-11-18")!, last: CivilDay(end)!, width: width) }
        #expect(scale("2026-11-30").period == .day && scale("2027-01-10").period == .week && scale("2027-08-01").period == .month)
        #expect(scale("2029-01-01").period == .quarter && scale("2034-01-01").period == .years(1) && scale("2060-01-01").period == .years(5))
        #expect(scale("2027-01-10").ticks.allSatisfy { $0.weekday == 0 })
        #expect(scale("2027-03-01").ticks.map(\.components.month) == [11, 11, 12, 12, 12, 12, 1, 1, 1, 1, 2, 2, 2, 2, 3])
        #expect(scale("2029-01-01").ticks.map(\.components.month) == [1, 4, 7, 10, 1, 4, 7, 10, 1])
        #expect(scale("9999-12-31").ticks.count < 20)
    }

    @Test func everyRowIsAsWideAsTheScale() {
        // The lines of the periods are boxes in every row. Only then do they stand below each other.
        let first = CivilDay("2026-11-18")!
        for length in [0, 1, 6, 20, 45, 200, 900, 4000] {
            let scale = GanttChart.Scale(first: first, last: CivilDay(number: first.number + length), width: 400)
            for (x, width) in [(8.0, 3.0), (100, 200), (8, 384), (385, 14), (250.3, 0.7)] {
                let row = scale.row([.init(x: x, width: width, node: Node("Box"))])
                let total = row.reduce(0.0) { sum, node in
                    if case .string(let text)? = node.attributes["width"] { sum + (Double(text.dropLast(2)) ?? .nan) } else { .nan }
                }
                #expect(abs(total - 400) < 0.5, "\(length) days, mark at \(x)")
            }
        }
    }

    @Test func statesAndCriticalTasksAreExplainedInTheLanguageOfTheChart() throws {
        let tasks = #""tasks": [{"task": "A", "start": "2027-03-01", "end": "2027-03-04", "state": "done"}, {"task": "B", "start": "2027-05-05", "end": "2027-05-06", "state": "open", "critical": true}, {"task": "C", "start": "2027-05-05", "end": "2027-05-06"}, {"task": "D", "start": "2027-05-07"}]"#
        for (locale, words) in ["en": ["Done", "Open", "Not stated", "Critical", "Milestone"], "de-DE": ["Erledigt", "Offen", "Ohne Angabe", "Kritisch", "Meilenstein", "7. Mai"], "fr": ["Terminé", "À faire", "Non précisé", "Critique", "Jalon"]] {
            let shown = try Shown("gantt", #""locale": "\#(locale)", "# + tasks)
            for word in words { #expect(shown.words.contains(word), "\(locale) \(word)") }
            #expect(!shown.words.contains("Active") && !shown.words.contains("In Arbeit") && !shown.words.contains("En cours"))
        }
        #expect(try Shown("gantt", #""locale": "de", "# + tasks).shapes.keys.contains("B, 5. Mai 2027 – 6. Mai 2027, Offen, Kritisch"))
    }

    @Test func longPlansStayInsideTheDrawing() throws {
        let tasks = (0..<300).map { #"{"section": "S\#($0 / 30)", "task": "Datenschutzgrundverordnung \#($0)", "start": "20\#(10 + $0 / 4)-01-\#(10 + $0 % 4)"\#($0 % 3 == 0 ? "" : #", "end": "20\#(10 + $0 / 4)-12-31""#)}"# }.joined(separator: ", ")
        for width in [200, 720] {
            let shown = try Shown("gantt", "\"tasks\": [\(tasks)]", width: width)
            #expect(shown.size.width == Double(max(width, 360)) && shown.diagnostics == 0)
            #expect(shown.shapes.count == 300 && shown.shapes.values.allSatisfy { $0.x >= 0 && $0.maxX <= shown.size.width && $0.width >= 3 })
        }
    }

    @Test func wrongPlansAreRefusedWithTheirPlace() {
        func refusal(_ tasks: String) -> String { Shown.refusal("gantt", "\"tasks\": [\(tasks)]") }
        func task(_ name: String, _ more: String = "") -> String { #"{"task": "\#(name)", "start": "2027-03-05"\#(more)}"# }
        #expect(refusal("").contains("gantt.tasks.count at /gantt/tasks"))
        #expect(refusal(task("A", #", "end": "2027-03-04""#)).contains("gantt.end.beforeStart at /gantt/tasks/0/end"))
        #expect(refusal(#"{"task": "A", "start": "2027-02-29"}"#).contains("gantt.date at /gantt/tasks/0/start"))
        #expect(refusal(task("A") + "," + task("A")).contains("gantt.task.duplicate at /gantt/tasks/1/task"))
        #expect(refusal(task("A", #", "section": "S""#) + "," + task("B")).contains("gantt.section.missing at /gantt/tasks/1"))
        #expect(refusal(["S", "T", "S"].enumerated().map { task("\($0)", #", "section": "\#($1)""#) }.joined(separator: ",")).contains("gantt.section.split at /gantt/tasks/2/section"))
        #expect(refusal(task("A", #", "state": "late""#)).contains("gantt.state at /gantt/tasks/0/state"))
        #expect(refusal(task("A", #", "critical": "yes""#)).contains("type.boolean at /gantt/tasks/0/critical"))
        #expect(refusal(task("A", #", "after": "B""#)).contains("/gantt/tasks/0/after"))
    }
}

@Suite struct UserJourneyTests {
    private func steps(_ scores: [Int]) -> String {
        "\"steps\": [" + scores.enumerated().map { #"{"section": "P\#($0 / 3)", "step": "Step \#($0)", "score": \#($1), "actors": ["Ann", "Ben"]}"# }.joined(separator: ", ") + "]"
    }

    @Test func theHeightOfAFaceIsItsScore() throws {
        let shown = try Shown("journey", steps([1, 2, 3, 4, 5]))
        let faces = try (1...5).map { try #require(shown.shapes["Step \($0 - 1): \($0) of 5"]) }
        let rise = faces[0].y - faces[1].y
        #expect(rise > 0)
        for (low, high) in zip(faces, faces.dropFirst()) { #expect(abs(low.y - high.y - rise) < 0.01 && high.x > low.x) }
        for word in ["Good", "Bad", "P0", "P1", "Step 4", "Ann, Ben"] { #expect(shown.words.contains(word), "\(word)") }
        #expect(shown.size.width == 720 && shown.diagnostics == 0)
    }

    @Test func aLongJourneyContinuesInFurtherBands() throws {
        let shown = try Shown("journey", steps((0..<200).map { $0 % 5 + 1 }))
        #expect(shown.shapes.count == 200 && shown.diagnostics == 0 && shown.size.width == 720)
        #expect(shown.shapes.values.allSatisfy { $0.x >= 0 && $0.maxX <= 720 })
        let wire = try CompositionJSON.decode(Data("{\(steps([1, 2, 3, 4, 5, 1, 2]))}".utf8)), journey = try UserJourney(wire: wire)
        #expect(journey.stepsInBand(width: 2000) == 7 && journey.stepsInBand(width: 600) == 4 && journey.stepsInBand(width: 10) == 1)
        // A phase that is split has its heading in both bands.
        #expect(try Shown("journey", steps([1, 2, 3, 4, 5, 1, 2]), width: 600).words.filter { $0 == "P1" }.count == 2)
        #expect(try Shown("journey", steps([1]), width: 20).size.width == UserJourney.minimumWidth)
    }

    @Test func theScaleIsNamedInTheLanguageOfTheJourney() throws {
        for (locale, words) in ["en-GB": ["Good", "Bad"], "de": ["Gut", "Schlecht"], "fr-CA": ["Bien", "Mal"]] {
            let shown = try Shown("journey", #""locale": "\#(locale)", "# + steps([3]))
            for word in words { #expect(shown.words.contains(word), "\(locale) \(word)") }
        }
    }

    @Test func wrongJourneysAreRefusedWithTheirPlace() {
        func refusal(_ steps: String) -> String { Shown.refusal("journey", "\"steps\": [\(steps)]") }
        func step(_ name: String, _ section: String = "S", score: String = "3", more: String = "") -> String { #"{"section": "\#(section)", "step": "\#(name)", "score": \#(score)\#(more)}"# }
        #expect(refusal("").contains("journey.steps.count at /journey/steps"))
        for score in ["0", "6", "2.5", "\"3\""] { #expect(refusal(step("A", score: score)).contains("journey.score at /journey/steps/0/score"), "\(score)") }
        #expect(refusal(#"{"section": "S", "step": "A"}"#).contains("required at /journey/steps/0/score"))
        #expect(refusal(step("A") + "," + step("A")).contains("journey.step.duplicate at /journey/steps/1/step"))
        #expect(refusal(step("A") + "," + step("A", "T") + "," + step("B")).contains("journey.section.split at /journey/steps/2/section"))
        #expect(refusal(step("A", more: #", "actors": []"#)).contains("journey.actors.count at /journey/steps/0/actors"))
        #expect(refusal(step("A", more: #", "actors": ["X", "X"]"#)).contains("journey.actor.duplicate at /journey/steps/0/actors/1"))
        #expect(refusal(step("A", more: #", "mood": 1"#)).contains("/journey/steps/0/mood"))
    }
}

@Suite struct PlanAndJourneyExampleTests {
    @Test(arguments: ["Gantt/spring-exhibition", "Journey/library-visit"]) func exampleDraws(_ name: String) throws {
        let source = try example(name + ".composition.json")
        for appearance in [DiagramAppearance.light, .dark] {
            var request = DiagramRequest(language: .composition, source: source)
            request.appearance = appearance
            #expect(try CompositionDiagramEngine.drawing(for: request).diagnostics.isEmpty)
        }
    }
}
