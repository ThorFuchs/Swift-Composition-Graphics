// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation
import Testing
@testable import CompositionTemplates

@Suite struct RefinedBoardTests {
    private func markup(_ source: String, _ finish: ProfileTemplates.Finish = .refined) throws -> String {
        try ProfileTemplates.bundled(finish: finish).lower(json: Data(source.utf8), bindings: AssetBindings()).markup
    }
    private func count(_ part: String, in text: String) -> Int { text.components(separatedBy: part).count - 1 }

    @Test func bothFinishesDrawTheirOwnBoard() throws {
        let board = #"{"schemaVersion": 1, "kanban": {"cards": [{"column": "A", "card": "One", "priority": "high"}]}, "frame": {"width": 300, "height": 200, "unit": "pt"}}"#
        #expect(try markup(board, .plain).contains("border=") && !markup(board).contains("border="))
        #expect(try markup(board).contains("<Badge"))
    }

    @Test func aCriticalTaskKeepsItsMarkWhenItIsFinished() throws {
        let plan = #"{"schemaVersion": 1, "gantt": {"tasks": [{"task": "A", "start": "2027-03-01", "end": "2027-03-04", "state": "done", "critical": true}, {"task": "B", "start": "2027-03-05", "end": "2027-03-09", "state": "done"}]}, "frame": {"width": 500, "height": 200, "unit": "pt"}}"#
        // One dot beside the name, one sample in the key.
        #expect(try count("red-500", in: markup(plan)) == 2)
    }

    @Test func stepsMakeRoomForLongWords() throws {
        func bands(_ word: String) throws -> Int {
            let steps = (0..<5).map { #"{"section": "S", "step": "\#($0) \#(word)", "score": 3}"# }.joined(separator: ", ")
            return try count("Good", in: markup(#"{"schemaVersion": 1, "journey": {"steps": [\#(steps)]}, "frame": {"width": 640, "height": 300, "unit": "pt"}}"#))
        }
        #expect(try bands("Pay") == 1 && bands("Krankenversicherung") == 2)
    }

    @Test func linesStandOnlyBetweenTheOutermostGroups() throws {
        let rows = [("N", "a"), ("N", "b"), ("S", "a"), ("S", "b")].map { #"{"r": "\#($0)", "c": "\#($1)"}"# }.joined(separator: ", ")
        func table(_ index: Bool) -> String {
            #"{"schemaVersion": 1, "table": {"columns": [{"key": "r", "label": "R", "index": true}, {"key": "c", "label": "C", "index": \#(index)}], "rows": [\#(rows)]}, "frame": {"width": 300, "height": 200, "unit": "pt"}}"#
        }
        #expect(try count("divider={false}", in: markup(table(true))) == 2)
        #expect(try count("divider={false}", in: markup(table(false))) == 0)
    }
}
