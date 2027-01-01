// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import struct CompositionLayout.SceneText // DiagramKit 0.4 has one too.
import CompositionMarkup
import DiagramKit
import Foundation
import Testing
@testable import CompositionTemplates

@Suite struct ArgumentGraphicTests {
    private static let pillars = #"{"id": "p", "group": "peers", "items": [{"id": "a", "title": "Menu", "text": "Soup"}, {"id": "b", "title": "Place", "text": "Seats"}, {"id": "c", "title": "People", "text": "Faces"}]}"#
    private static let steps = #"{"id": "s", "group": "steps", "items": [{"id": "a", "text": "One"}, {"id": "b", "text": "Two"}, {"id": "c", "text": "Three"}]}"#
    private static let goal = #"{"id": "goal", "text": "Goal"}"#, base = #"{"id": "base", "text": "Base"}"#
    private static let supports = #"{"kind": "supports", "from": "p", "to": "goal"}"#, enables = #"{"kind": "enables", "from": "base", "to": "p"}"#

    private func document(_ units: [String], relations: [String] = [], prefer: String? = nil, fontSize: String? = nil, extra: String = "", width: Int = 640, height: Int = 400) -> String {
        let layout = [prefer.map { #""prefer": "\#($0)""# }, fontSize.map { #""fontSize": \#($0)"# }].compactMap { $0 }.joined(separator: ", ")
        return #"{"schemaVersion": 1, "argument": {\#(extra)"units": [\#(units.joined(separator: ", "))], "relations": [\#(relations.joined(separator: ", "))], "layout": {\#(layout)}}, "frame": {"width": \#(width), "height": \#(height), "unit": "pt"}}"#
    }
    private func drawing(_ source: String) throws -> CompositionDrawing {
        try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source))
    }
    private func message(_ source: String) -> String {
        do { _ = try drawing(source); return "accepted" } catch { return "\(error)" }
    }
    private func runs(_ drawing: CompositionDrawing) -> [SceneText] {
        func texts(_ items: [SceneItem]) -> [SceneText] {
            items.flatMap { item -> [SceneText] in
                switch item {
                case .text(let run): [run]
                case .group(let children, _, _), .labeled(let children, _): texts(children)
                default: []
                }
            }
        }
        return texts(drawing.scene.items)
    }
    private func places(_ drawing: CompositionDrawing) -> [String: Point] {
        Dictionary(runs(drawing).map { ($0.text, $0.origin) }) { first, _ in first }
    }

    @Test func aHouseHasItsGoalAboveThePillarsAndTheBaseBelow() throws {
        let drawing = try drawing(document([Self.goal, Self.pillars, Self.base], relations: [Self.supports, Self.enables], prefer: "house"))
        let at = places(drawing)
        let goal = try #require(at["Goal"]), menu = try #require(at["Menu"]), place = try #require(at["Place"]), people = try #require(at["People"]), base = try #require(at["Base"])
        #expect(goal.y < menu.y && menu.y == place.y && place.y == people.y && people.y < base.y)
        #expect(menu.x < place.x && place.x < people.x)
        #expect(drawing.diagnostics.isEmpty && drawing.limitations.isEmpty && drawing.scene.size.width == 640)
    }

    @Test func aHouseNeedsTheRelationsThatItShows() {
        let wrong = "argument.layout.house at /argument/layout/prefer"
        #expect(message(document([Self.goal, Self.pillars], prefer: "house")).contains(wrong))
        #expect(message(document([Self.goal, Self.pillars, Self.base], relations: [Self.supports], prefer: "house")).contains(wrong))
        #expect(message(document([Self.goal, Self.pillars], relations: [#"{"kind": "enables", "from": "p", "to": "goal"}"#], prefer: "house")).contains(wrong))
        #expect(message(document([Self.goal, Self.pillars], relations: [#"{"kind": "supports", "from": "goal", "to": "p"}"#], prefer: "house")).contains(wrong))
        #expect(message(document([Self.goal, Self.pillars], relations: [Self.supports], prefer: "house")) == "accepted")
    }

    @Test func relationsAreWrittenOnlyWhereTheDocumentStatesThem() throws {
        let units = [Self.goal, Self.pillars, Self.base]
        for (locale, words) in ["en": ["support", "enables"], "de-CH": ["stützen", "ermöglicht"], "fr": ["soutiennent", "permet"]] {
            let texts = runs(try drawing(document(units, relations: [Self.supports, Self.enables], extra: #""locale": "\#(locale)", "#))).map(\.text)
            #expect(words.allSatisfy(texts.contains), "\(locale): \(texts)")
        }
        let without = runs(try drawing(document(units))).map(\.text)
        #expect(Set(without) == ["Goal", "Menu", "Soup", "Place", "Seats", "People", "Faces", "Base"])
    }

    @Test func stepsStandInTheirOrderInEveryArrangement() throws {
        let phases = places(try drawing(document([Self.steps], prefer: "phases"))), stairs = places(try drawing(document([Self.steps], prefer: "stairs")))
        let pyramid = places(try drawing(document([Self.steps], prefer: "pyramid"))), rows = places(try drawing(document([Self.steps], prefer: "rows")))
        func order(_ at: [String: Point], _ axis: KeyPath<Point, Double>) throws -> [Double] { try ["One", "Two", "Three"].map { try #require(at[$0])[keyPath: axis] } }
        let across = try order(phases, \.x), level = try order(phases, \.y)
        #expect(across == across.sorted() && Set(level).count == 1)
        let climbing = try order(stairs, \.y)
        #expect(climbing[0] > climbing[1] && climbing[1] > climbing[2])
        let up = try order(pyramid, \.y), down = try order(rows, \.y)
        #expect(up[0] > up[1] && up[1] > up[2] && down[0] < down[1] && down[1] < down[2])
        for at in [phases, stairs, pyramid, rows] { #expect(["1", "2", "3"].allSatisfy { at[$0] != nil }) }
    }

    // MARK: Room

    private static let long = #"{"id": "p", "group": "peers", "items": [{"id": "a", "text": "A new soup every day, with bread from the bakery next door and butter from the farm", "short": "New soup daily"}, {"id": "b", "text": "Warm seats", "short": "Seats"}, {"id": "c", "text": "The same faces"}]}"#

    private func sizes(_ drawing: CompositionDrawing) -> Set<Double> { Set(runs(drawing).map(\.font.size)) }

    @Test func textGetsSmallerThenShortAndIsNeverCut() throws {
        func fitted(_ height: Int) throws -> CompositionDrawing { try drawing(document([Self.long], width: 420, height: height)) }
        let roomy = try fitted(300)
        #expect(sizes(roomy) == [14] && roomy.limitations.isEmpty)
        let full = Int(roomy.scene.size.height)
        let smaller = try fitted(full - 1)
        #expect(sizes(smaller) == [12] && smaller.limitations.isEmpty)
        let short = try fitted(Int(smaller.scene.size.height) - 1)
        #expect(short.limitations == [.shortWording] && sizes(short) == [14])
        let words = runs(short).map(\.text).joined(separator: " ").replacingOccurrences(of: "\u{A0}", with: " ")
        // Every point that has a short wording shows it, also the one whose whole text had room.
        #expect(words.contains("New soup") && words.contains("Seats") && !words.contains("Warm") && words.contains("The same"))
        for drawing in [roomy, smaller, short] { #expect(!runs(drawing).contains { $0.text.contains("…") } && drawing.diagnostics.isEmpty) }
        #expect(message(document([Self.long], width: 420, height: 20)).contains("argument.fit at /frame"))
    }

    @Test func rowsReplaceAnArrangementWhoseWordsWouldBreak() throws {
        let items = (1...5).map { #"{"id": "\#($0)", "title": "Kundenzufriedenheit \#($0)"}"# }.joined(separator: ", ")
        let units = [#"{"id": "p", "group": "peers", "items": [\#(items)]}"#]
        let narrow = try drawing(document(units, prefer: "columns", width: 400))
        #expect(narrow.limitations == [.otherArrangement] && narrow.templateNotes.count == 1)
        #expect(runs(narrow).filter { $0.text.contains("Kundenzufriedenheit") }.count == 5)
        #expect(try drawing(document(units, prefer: "columns", width: 1000)).limitations.isEmpty)
    }

    @Test func theFontSizeStaysInItsLimits() throws {
        #expect(sizes(try drawing(document([Self.long], fontSize: #"{"minimum": 10, "preferred": 18}"#, width: 600))) == [18])
        #expect(message(document([Self.long], fontSize: #"{"minimum": 18}"#, width: 420, height: 60)).contains("argument.fit"))
        #expect(message(document([Self.long], fontSize: #"{"preferred": 13}"#)).contains("argument.fontSize at /argument/layout/fontSize/preferred"))
        #expect(message(document([Self.long], fontSize: #"{"minimum": 16, "preferred": 12}"#)).contains("argument.fontSize.order"))
    }

    // MARK: Errors

    @Test func wrongArgumentsAreRefusedWithTheirPlace() {
        func relation(_ from: String, _ to: String, _ kind: String = "supports") -> String { #"{"kind": "\#(kind)", "from": "\#(from)", "to": "\#(to)"}"# }
        let units = [Self.goal, Self.pillars, Self.base]
        #expect(message(document([])).contains("argument.units.count at /argument/units"))
        #expect(message(document([Self.goal])).contains("argument.group.count at /argument/units"))
        #expect(message(document([Self.pillars, Self.steps])).contains("argument.id.duplicate at /argument/units/1/items/0/id"))
        #expect(message(document([#"{"id": "p", "group": "peers", "items": [{"id": "a", "text": "One"}]}"#])).contains("argument.items.count at /argument/units/0/items"))
        #expect(message(document([#"{"id": "p", "group": "causes", "items": []}"#])).contains("argument.group at /argument/units/0/group"))
        #expect(message(document([Self.pillars, #"{"id": "x"}"#])).contains("required at /argument/units/1/text"))
        #expect(message(document([Self.pillars, #"{"id": "x", "title": "X", "short": "Y"}"#])).contains("argument.short at /argument/units/1/short"))
        #expect(message(document(units, relations: [relation("p", "nobody")])).contains("argument.relation.unknown at /argument/relations/0/to"))
        #expect(message(document(units, relations: [relation("base", "goal")])).contains("argument.relation.notAdjacent at /argument/relations/0"))
        #expect(message(document(units, relations: [relation("p", "goal"), relation("goal", "p")])).contains("argument.relation.duplicate at /argument/relations/1"))
        #expect(message(document(units, relations: [relation("p", "goal", "causes")])).contains("argument.relation.kind at /argument/relations/0/kind"))
        #expect(message(document([Self.steps], prefer: "columns")).contains("argument.layout.group at /argument/layout/prefer"))
        #expect(message(document([Self.steps], prefer: "circle")).contains("argument.layout.prefer at /argument/layout/prefer"))
        #expect(message(document([Self.steps], extra: #""legend": true, "#)).contains("unknownField at /argument/legend"))
    }

    @Test func theExamplesAreDrawnAsAsked() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Examples/Argument")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        #expect(files.count == 8)
        for file in files {
            let drawing = try drawing(String(contentsOf: file, encoding: .utf8))
            #expect(drawing.limitations.isEmpty && drawing.diagnostics.isEmpty, "\(file.lastPathComponent)")
        }
    }

    @Test func anIconStandsAboveTheWordsAndInRowsBesideThem() throws {
        for (prefer, group) in [("columns", "peers"), ("phases", "steps"), ("rows", "peers")] {
            func result(_ icon: String) throws -> CompositionDrawing {
                let items = (1...3).map { #"{"id": "p\#($0)", "title": "Point \#($0)"\#(icon)}"# }.joined(separator: ", ")
                let source = #"{"schemaVersion": 1, "argument": {"units": [{"id": "g", "group": "\#(group)", "items": [\#(items)]}], "layout": {"prefer": "\#(prefer)"}}, "frame": {"width": 600, "height": 400, "unit": "pt"}}"#
                return try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source))
            }
            let plain = try result(""), marked = try result(#", "icon": "star""#)
            let added = marked.scene.size.height - plain.scene.size.height
            #expect(marked.diagnostics.isEmpty && marked.limitations.isEmpty && (prefer == "rows" ? added < 60 : added == 38), "\(prefer): \(added)")
        }
    }

    private func steps(_ marks: String, _ prefer: String, group: String = "steps") -> String {
        let items = (1...5).map { #"{"id": "s\#($0)", "title": "T\#($0)", "figure": "\#($0)0 %", "points": ["p\#($0)"]}"# }.joined(separator: ", ")
        return #"{"schemaVersion": 1, "argument": {"units": [{"id": "g", "group": "\#(group)"\#(marks), "items": [\#(items)]}], "layout": {"prefer": "\#(prefer)"}}, "frame": {"width": 680, "height": 500, "unit": "pt"}}"#
    }

    @Test func stepsSayWhichIsReachedAndWhichIsTheGoal() throws {
        for prefer in ["phases", "stairs", "pyramid", "rows"] {
            let words = runs(try drawing(steps(#", "current": "s2", "target": "s4""#, prefer))).map(\.text)
            #expect(words.contains("2 · now") && words.contains("4 · goal") && words.contains("3"), "\(prefer): \(words)")
            #expect((1...5).allSatisfy { words.contains("p\($0)") && words.contains("\($0)0 %") })
        }
        #expect(message(steps(#", "current": "s9""#, "phases")).contains("argument.step.unknown at /argument/units/0/current"))
        #expect(message(steps(#", "current": "s1""#, "columns", group: "peers")).contains("argument.step.unknown at /argument/units/0/current"))
    }

    @Test func aValleyIsLowestWhereItTurns() throws {
        let at = Dictionary(runs(try drawing(steps(#", "turn": "s3""#, "valley"))).map { ($0.text, $0.origin.y) }) { first, _ in first }
        let y = try (1...5).map { try #require(at["\($0)"]) }
        #expect(y[0] < y[1] && y[1] < y[2] && y[2] > y[3] && y[3] > y[4])
        #expect(message(steps("", "valley")).contains("required at /argument/units/0/turn"))
        #expect(message(steps(#", "turn": "s1""#, "valley")).contains("argument.turn.end at /argument/units/0/turn"))
    }

    @Test func aRankingHasNumbersAndPeersHaveNone() throws {
        let ranking = runs(try drawing(steps("", "grid", group: "ranking"))).map(\.text), peers = runs(try drawing(steps("", "grid", group: "peers"))).map(\.text)
        #expect((1...5).allSatisfy { ranking.contains("\($0)") && !peers.contains("\($0)") })
    }
}
