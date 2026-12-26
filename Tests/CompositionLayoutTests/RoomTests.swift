// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import CompositionLayout
import CompositionTemplates
import DiagramKit
import Testing

/// What tables, boards, plans and lists do where a word has no room.
@Suite struct RoomTests {
    private func drawing(_ body: String, width: Int, _ finish: ProfileTemplates.Finish = .refined) throws -> CompositionDrawing {
        var options = CompositionDiagramOptions()
        options.finish = finish
        return try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: #"{"schemaVersion": 1, \#(body), "frame": {"width": \#(width), "height": 100, "unit": "pt", "padding": 10}}"#), options: options)
    }
    private func rightmost(_ items: [SceneItem]) -> Double {
        items.map { item in
            switch item {
            case .text(let text): text.origin.x + text.width
            case .group(let children, _, _), .labeled(let children, _): rightmost(children)
            default: 0
            }
        }.max() ?? 0
    }

    @Test(arguments: [ProfileTemplates.Finish.plain, .refined]) func aTableIsWiderThanItsFrameRatherThanLosingAColumn(_ finish: ProfileTemplates.Finish) throws {
        let columns = (1...6).map { #"{"key": "k\#($0)", "label": "Spalte\#($0)"}"# }.joined(separator: ", "), values = (1...6).map { #""k\#($0)": "Wartungsvereinbarung""# }.joined(separator: ", ")
        let table = #""table": {"columns": [\#(columns)], "rows": [{\#(values)}]}"#
        let narrow = try drawing(table, width: 300, finish), wide = try drawing(table, width: 1200, finish)
        #expect(narrow.diagnostics.isEmpty && narrow.scene.size.width > 700 && narrow.scene.size.width < 1200 && rightmost(narrow.scene.items) <= narrow.scene.size.width - 9)
        #expect(wide.scene.size.width == 1200)
        // The smallest width that holds everything, not just any.
        #expect(try drawing(table, width: Int(narrow.scene.size.width) - 4, finish).scene.size.width >= narrow.scene.size.width - 4)
    }

    @Test func aTableThatNoPageHoldsIsAnError() throws {
        let long = String(repeating: "W", count: 2000)
        let error = #expect(throws: DiagramError.self) { try drawing(#""table": {"columns": [{"key": "a", "label": "\#(long)"}], "rows": [{"a": null}]}"#, width: 300) }
        #expect("\(try #require(error))".contains("table.fit at /frame/width"))
    }

    @Test(arguments: [ProfileTemplates.Finish.plain, .refined]) func aBoardAndAPlanHoldTheirLongestName(_ finish: ProfileTemplates.Finish) throws {
        for body in [#""kanban": {"columns": ["Straßenbahnhaltestellen", "Wartungsvereinbarungen", "Offen"], "cards": [{"column": "Offen", "card": "Eins"}]}"#,
                     #""gantt": {"tasks": [{"task": "Straßenbahnhaltestellen", "start": "2027-03-01", "end": "2027-03-04", "critical": true}]}"#] {
            let result = try drawing(body, width: 320, finish)
            #expect(result.diagnostics.isEmpty && rightmost(result.scene.items) <= result.scene.size.width - 9, "\(result.diagnostics)")
        }
    }

    /// The names of the phases were cut at one line.
    @Test func aPhaseShowsItsWholeName() throws {
        let steps = ["Ankommen und den Eingang im Hinterhof finden", "Gehen"].map { #"{"section": "\#($0)", "step": "Schritt", "score": 3}"# }.joined(separator: ", ")
        let result = try drawing(#""journey": {"steps": [\#(steps)]}"#, width: 320)
        #expect(!result.svg.contains("…") && result.svg.contains("Hinterhof") && result.svg.contains("finden"))
    }

    /// A wider frame must never fail where a narrow one has room.
    @Test(arguments: [280, 320, 440, 480, 560, 680, 1000]) func groupsAndEventsHaveRoomAtEveryWidth(_ width: Int) throws {
        for (form, key) in [("groups", "group"), ("milestones", "period")] {
            for extra in form == "groups" ? ["", #""headings": "bar", "#] : [""] {
                let items = ["Straßenbahnhaltestellen", "Wartungsvereinbarungen", "Übergangsregelung"].map { #"{"\#(key)": "\#($0)", "text": "Ein kurzer Satz"}"# }.joined(separator: ", ")
                let result = try drawing(#""outline": {"form": "\#(form)", \#(extra)"layout": {"prefer": "rows"}, "items": [\#(items)]}"#, width: width)
                #expect(result.diagnostics.isEmpty && result.scene.size.width == Double(width))
            }
        }
    }
}
