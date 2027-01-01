// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import struct CompositionLayout.SceneText // DiagramKit 0.4 has one too.
import DiagramKit
import Foundation
import Testing
@testable import CompositionTemplates

@Suite struct DataTableTests {
    private func texts(_ items: [SceneItem]) -> [SceneText] {
        items.flatMap { item -> [SceneText] in
            switch item {
            case .text(let run): [run]
            case .group(let children, _, _), .labeled(let children, _): texts(children)
            default: []
            }
        }
    }
    /// The rules of a table: paths one point high.
    private func rules(_ items: [SceneItem]) -> [Rect] {
        items.flatMap { item -> [Rect] in
            switch item {
            case .path(let path, _, _): path.bounds.map { abs($0.height - 1) < 1e-9 ? [$0] : [] } ?? []
            case .group(let children, _, _), .labeled(let children, _): rules(children)
            default: []
            }
        }
    }
    private func document(_ columns: String, _ rows: String, locale: String = "en") -> String {
        #"{"schemaVersion": 1, "table": {"locale": "\#(locale)", "columns": [\#(columns)], "rows": [\#(rows)]}, "frame": {"width": 600, "height": 100, "unit": "pt"}}"#
    }
    private func drawing(_ source: String) throws -> CompositionDrawing {
        try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source))
    }
    private func message(_ source: String) -> String {
        do { _ = try drawing(source); return "accepted" } catch { return "\(error)" }
    }

    // MARK: Spans

    @Test func rowSpanCoversTheRowsBelow() throws {
        let markup = #"""
        <Table>
          <Table.Row><Table.Cell rowSpan={2}><Text value="A"/></Table.Cell><Table.Cell><Text value="B"/></Table.Cell><Table.Cell><Text value="C"/></Table.Cell></Table.Row>
          <Table.Row><Table.Cell><Text value="D"/></Table.Cell><Table.Cell><Text value="E"/></Table.Cell></Table.Row>
          <Table.Row><Table.Cell><Text value="F"/></Table.Cell><Table.Cell><Text value="G"/></Table.Cell><Table.Cell rowSpan={9}><Text value="H"/></Table.Cell></Table.Row>
        </Table>
        """#
        let result = try CompositionRenderer(theme: .light, width: 400).layout(markup: markup)
        let at = Dictionary(uniqueKeysWithValues: texts(result.scene.items).map { ($0.text, $0.origin) })
        #expect(at["B"]?.x == at["D"]?.x && at["C"]?.x == at["E"]?.x)
        #expect(at["A"]?.x == at["F"]?.x && at["A"]?.y == at["B"]?.y)
        let lines = rules(result.scene.items)
        #expect(lines.count == 2)
        // The first rule begins beside the cell that goes on, the second takes the whole width.
        #expect(abs(lines[0].x - (at["D"]?.x ?? 0)) < 0.01 && abs(lines[0].x + lines[0].width - 400) < 0.01)
        #expect(abs(lines[1].x) < 0.01 && abs(lines[1].width - 400) < 0.01)
        #expect(result.diagnostics.isEmpty)
    }

    @Test func tallSpanningCellMakesItsRowsHigher() throws {
        func height(_ text: String) throws -> Double {
            try CompositionRenderer(theme: .light, width: 200).layout(markup: """
            <Table><Table.Row><Table.Cell rowSpan={2}><Text value="\(text)"/></Table.Cell><Table.Cell><Text value="B"/></Table.Cell></Table.Row>
            <Table.Row><Table.Cell><Text value="C"/></Table.Cell></Table.Row></Table>
            """).scene.size.height
        }
        #expect(try height(String(repeating: "word ", count: 60)) > 2 * height("word"))
    }

    // MARK: Values

    @Test func valuesAreWrittenByTheirType() throws {
        let columns = #"""
        {"key": "t", "label": "T"}, {"key": "n", "label": "N", "type": "number", "decimals": 1, "unit": "km"}, {"key": "i", "label": "I", "type": "integer"},
        {"key": "p", "label": "P", "type": "percent"}, {"key": "c", "label": "C", "type": "currency", "currency": "EUR"},
        {"key": "d", "label": "D", "type": "date"}, {"key": "h", "label": "H", "type": "time"}, {"key": "b", "label": "B", "type": "boolean"}
        """#
        func cells(_ locale: String) throws -> [String?] {
            let row = #"{"t": "*a* & [b](c)", "n": 1234.56, "i": 1280, "p": 0.385, "c": 14.5, "d": "2028-02-29", "h": "08:15", "b": true}"#
            let wire = try CompositionJSON.decode(Data(document(columns, row, locale: locale).utf8))
            let table = try #require(wire["table"])
            return try DataTable(wire: table).cells[0]
        }
        #expect(try cells("en") == ["*a* & [b](c)", "1,234.6\u{A0}km", "1,280", "38.5%", "€14.50", "2028-02-29", "08:15", "Yes"])
        #expect(try cells("de-DE") == ["*a* & [b](c)", "1.234,6\u{A0}km", "1.280", "38,5\u{A0}%", "14,50\u{A0}€", "29.02.2028", "08:15", "Ja"])
    }

    @Test func textIsShownAsSupplied() throws {
        for text in ["*a* & [b](c)", "- item", "# 5", "a_b_c", "&amp;", "`x` ~~y~~", #"C:\*"#] {
            let encoded = String(decoding: try JSONEncoder().encode([text]), as: UTF8.self).dropFirst().dropLast()
            let runs = texts(try drawing(document(#"{"key": "a", "label": "Label"}"#, #"{"a": \#(encoded)}"#)).scene.items)
            #expect(runs.dropFirst().map(\.text).joined().replacingOccurrences(of: "\u{A0}", with: " ") == text)
        }
    }

    @Test func wrongValuesAreRefusedWithTheirPlace() {
        func refusal(_ column: String, _ value: String) -> String { message(document(#"{"key": "a", "label": "A", \#(column)}"#, #"{"a": \#(value)}"#)) }
        #expect(refusal(#""type": "number""#, #""12""#).contains("type.number at /table/rows/0/a"))
        #expect(refusal(#""type": "integer""#, "1.5").contains("type.integer"))
        #expect(refusal(#""type": "date""#, #""2027-02-29""#).contains("table.date"))
        #expect(refusal(#""type": "time""#, #""24:00""#).contains("table.time"))
        #expect(refusal(#""type": "currency""#, "1").contains("required at /table/columns/0/currency"))
        #expect(refusal(#""index": true"#, "null").contains("table.index.null"))
        #expect(refusal(#""typ": "date""#, "1").contains("/table/columns/0/typ"))
        let two = #"{"key": "a", "label": "A"}, {"key": "b", "label": "B"}"#
        #expect(message(document(two, #"{"a": "x"}"#)).contains("required at /table/rows/0/b"))
        #expect(message(document(two, #"{"a": "x", "b": "y", "c": "z"}"#)).contains("/table/rows/0/c"))
        #expect(message(document(#"{"key": "a", "label": "A"}, {"key": "b", "label": "B", "index": true}"#, #"{"a": "x", "b": "y"}"#)).contains("table.index.first"))
    }

    // MARK: Headings

    @Test func headingsNestOnBothSides() throws {
        let columns = #"""
        {"key": "a", "label": "Land", "index": true}, {"key": "b", "label": "City", "index": true},
        {"key": "x", "label": "X", "group": ["2026"], "type": "integer"}, {"key": "y", "label": "Y", "group": ["2026"], "type": "integer"}, {"key": "z", "label": "Z", "type": "integer"}
        """#
        let rows = #"{"a": "One", "b": "P", "x": 1, "y": 2, "z": 3}, {"a": "One", "b": "Q", "x": 4, "y": 5, "z": null}, {"a": "Two", "b": "Q", "x": 7, "y": 8, "z": 9}"#
        let drawing = try drawing(document(columns, rows))
        let runs = texts(drawing.scene.items), names = runs.map(\.text)
        #expect(names.filter { $0 == "One" }.count == 1 && names.filter { $0 == "2026" }.count == 1)
        // The last index level never merges.
        #expect(names.filter { $0 == "Q" }.count == 2)
        #expect(names.contains("\u{2013}"))
        func y(_ text: String) -> Double? { runs.first { $0.text == text }?.origin.y }
        #expect(y("Land") == y("X") && y("Z") == y("X"))
        #expect((y("2026") ?? 0) < (y("X") ?? 0))
        // Numbers end at the same place as their heading.
        let z = runs.filter { ["Z", "3", "9"].contains($0.text) }.map { $0.origin.x + $0.width }
        #expect(z.count == 3 && z.allSatisfy { abs($0 - 600) < 0.01 })
        #expect(drawing.diagnostics.isEmpty)
    }

    // MARK: Filled circles

    /// The alternative texts, one for each circle.
    private func labels(_ items: [SceneItem]) -> [String] {
        items.flatMap { item -> [String] in
            switch item {
            case .labeled(let children, let label): [label] + labels(children)
            case .group(let children, _, _): labels(children)
            default: []
            }
        }
    }

    @Test func circlesFillInSteps() throws {
        func steps(_ column: String, _ values: [String]) throws -> [Int?] {
            let source = document(#"{"key": "a", "label": "A", "display": "filledCircle", \#(column)}"#, values.map { #"{"a": \#($0)}"# }.joined(separator: ", "))
            let wire = try CompositionJSON.decode(Data(source.utf8))
            return try DataTable(wire: #require(wire["table"])).steps.map { $0[0] }
        }
        #expect(try steps(#""type": "integer""#, ["0", "1", "2", "3", "4", "null"]) == [0, 1, 2, 3, 4, nil])
        #expect(try steps(#""type": "number", "maximum": 5"#, ["0.1", "2.4", "2.6", "4.9", "5"]) == [1, 2, 3, 4, 5])
        // Almost nothing is not nothing, and almost done is not done.
        #expect(try steps(#""type": "percent""#, ["0", "0.01", "0.5", "0.97", "1"]) == [0, 1, 2, 3, 4])
    }

    @Test func circlesStandAloneOrBesideTheirValue() throws {
        let columns = #"{"key": "n", "label": "Name"}, {"key": "a", "label": "Speed", "type": "integer", "display": "filledCircle"}, {"key": "b", "label": "Done", "type": "percent", "display": "filledCircleWithValue"}"#
        let drawing = try drawing(document(columns, #"{"n": "One", "a": 3, "b": 0.25}, {"n": "Two", "a": null, "b": 1}"#))
        let words = texts(drawing.scene.items).map(\.text)
        #expect(words == ["Name", "Speed", "Done", "One", "25%", "Two", "\u{2013}", "100%"])
        #expect(labels(drawing.scene.items) == ["3 of 4", "25%", "100%"])
        #expect(drawing.diagnostics.isEmpty)
        #expect(try labels(self.drawing(document(columns, #"{"n": "Eins", "a": 0, "b": 0}"#, locale: "de")).scene.items) == ["0 von 4", "0\u{A0}%"])
    }

    @Test func circlesNeedARange() {
        func refusal(_ column: String, _ value: String) -> String { message(document(#"{"key": "a", "label": "A", \#(column)}"#, #"{"a": \#(value)}"#)) }
        #expect(refusal(#""type": "integer", "display": "filledCircle""#, "5").contains("table.display.range at /table/rows/0/a"))
        #expect(refusal(#""type": "percent", "display": "filledCircle""#, "-0.1").contains("table.display.range"))
        #expect(refusal(#""display": "filledCircle""#, #""x""#).contains("table.display.type at /table/columns/0/display"))
        #expect(refusal(#""type": "number", "display": "pie""#, "1").contains("table.display at"))
        #expect(refusal(#""type": "number", "maximum": 4"#, "1").contains("table.maximum"))
        #expect(refusal(#""type": "number", "display": "filledCircle", "maximum": 1"#, "1").contains("table.maximum"))
    }

    @Test func examplesDraw() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Examples/Tables")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        #expect(files.count == 3)
        for file in files { #expect(try drawing(String(contentsOf: file, encoding: .utf8)).diagnostics.isEmpty) }
    }
}
