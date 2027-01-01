// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import struct CompositionLayout.SceneText // DiagramKit 0.4 has one too.
import DiagramKit
import Foundation
import Testing
@testable import CompositionTemplates

@Suite struct KanbanBoardTests {
    private func texts(_ items: [SceneItem]) -> [SceneText] {
        items.flatMap { item -> [SceneText] in
            switch item {
            case .text(let run): [run]
            case .group(let children, _, _), .labeled(let children, _): texts(children)
            default: []
            }
        }
    }
    private func document(_ cards: String, columns: String? = nil, locale: String = "en", width: Int = 640) -> String {
        let columns = columns.map { #""columns": [\#($0)], "# } ?? ""
        return #"{"schemaVersion": 1, "kanban": {"locale": "\#(locale)", \#(columns)"cards": [\#(cards)]}, "frame": {"width": \#(width), "height": 100, "unit": "pt"}}"#
    }
    private func drawing(_ source: String) throws -> CompositionDrawing {
        try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source))
    }
    private func message(_ source: String) -> String {
        do { _ = try drawing(source); return "accepted" } catch { return "\(error)" }
    }

    @Test func cardsStandInTheirColumnInTheGivenOrder() throws {
        let cards = #"{"column": "Done", "card": "One"}, {"column": "Open", "card": "Two"}, {"column": "Done", "card": "Three"}"#
        let drawing = try drawing(document(cards, columns: #""Open", "Empty", "Done""#))
        let runs = texts(drawing.scene.items)
        let at = Dictionary(uniqueKeysWithValues: runs.filter { Int($0.text) == nil }.map { ($0.text, $0.origin) })
        let open = try #require(at["Open"]), empty = try #require(at["Empty"]), done = try #require(at["Done"])
        let one = try #require(at["One"]), two = try #require(at["Two"]), three = try #require(at["Three"])
        #expect(open.x < empty.x && empty.x < done.x && open.y == done.y)
        #expect(two.x > open.x && two.x < empty.x && one.x > done.x && one.x == three.x)
        #expect(one.y < three.y && one.y == two.y)
        #expect(runs.compactMap { Int($0.text) } == [1, 0, 2])
        #expect(drawing.scene.size.width == 640 && drawing.diagnostics.isEmpty)
    }

    @Test func columnsWithoutAListFollowTheCards() throws {
        let wire = try CompositionJSON.decode(Data(document(#"{"column": "B", "card": "1"}, {"column": "A", "card": "2"}, {"column": "B", "card": "3"}"#).utf8))
        #expect(try KanbanBoard(wire: #require(wire["kanban"])).columns == ["B", "A"])
    }

    @Test func aBoardWithManyColumnsIsWiderThanItsFrame() throws {
        let columns = (1...6).map { "\"Column \($0)\"" }.joined(separator: ", ")
        let drawing = try drawing(document(#"{"column": "Column 1", "card": "Datenschutzgrundverordnung", "priority": "veryLow", "assignee": "Alexandra Lüdenscheidt", "ticket": "OPS-1204"}"#, columns: columns, width: 300))
        #expect(drawing.scene.size.width == 6 * KanbanBoard.minimumColumnWidth + 5 * KanbanBoard.gap)
        #expect(drawing.diagnostics.isEmpty)
    }

    @Test func priorityIsWrittenInTheLanguageOfTheBoard() throws {
        let cards = KanbanBoard.Priority.allCases.map { #"{"column": "A", "card": "\#($0.rawValue)", "priority": "\#($0.rawValue)"}"# }.joined(separator: ", ")
        for (locale, words) in ["en": ["Very high", "High", "Low", "Very low"], "de-DE": ["Sehr hoch", "Hoch", "Niedrig", "Sehr niedrig"], "fr": ["Très haute", "Haute", "Basse", "Très basse"]] {
            let runs = texts(try drawing(document(cards, locale: locale)).scene.items).map { $0.text.replacingOccurrences(of: "\u{A0}", with: " ") }
            for word in words { #expect(runs.contains(word), "\(locale) \(word)") }
        }
    }

    @Test func textIsShownAsSupplied() throws {
        let runs = texts(try drawing(document(##"{"column": "# a_b_", "card": "*x* & [y](z)", "ticket": "`#1`"}"##)).scene.items).map { $0.text.replacingOccurrences(of: "\u{A0}", with: " ") }
        for text in ["# a_b_", "*x* & [y](z)", "`#1`"] { #expect(runs.contains(text)) }
    }

    @Test func wrongBoardsAreRefusedWithTheirPlace() {
        let card = #"{"column": "A", "card": "1"}"#
        #expect(message(document("")).contains("kanban.cards.count at /kanban/cards"))
        #expect(message(document(card + ", " + card)).contains("kanban.card.duplicate at /kanban/cards/1/card"))
        #expect(message(document(card, columns: #""B""#)).contains("kanban.column.unknown at /kanban/cards/0/column"))
        #expect(message(document(card, columns: #""A", "A""#)).contains("kanban.column.duplicate at /kanban/columns/1"))
        #expect(message(document(#"{"column": "A"}"#)).contains("required at /kanban/cards/0/card"))
        #expect(message(document(#"{"column": "A", "card": "1", "priority": "urgent"}"#)).contains("kanban.priority at /kanban/cards/0/priority"))
        #expect(message(document(#"{"column": "A", "card": "1", "due": "2027-01-01"}"#)).contains("/kanban/cards/0/due"))
        let many = (1...25).map { #"{"column": "\#($0)", "card": "\#($0)"}"# }.joined(separator: ", ")
        #expect(message(document(many)).contains("kanban.columns.count"))
    }

    @Test func exampleDraws() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Examples/Kanban/editorial-board.composition.json")
        let source = try String(contentsOf: file, encoding: .utf8)
        for appearance in [DiagramAppearance.light, .dark] {
            var request = DiagramRequest(language: .composition, source: source)
            request.appearance = appearance
            #expect(try CompositionDiagramEngine.drawing(for: request).diagnostics.isEmpty)
        }
    }
}
