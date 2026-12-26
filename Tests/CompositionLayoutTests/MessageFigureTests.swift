// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import CompositionSVG
import DiagramKit
import Foundation
import Testing
@testable import CompositionTemplates

@Suite struct MessageFigureTests {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Examples/Figure")
    static let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="400" height="200"><text>Words</text></svg>"#
    static func options(_ drawings: [String: String] = ["one": svg, "two": svg, "three": svg, "four": svg]) throws -> CompositionDiagramOptions {
        var options = CompositionDiagramOptions()
        for (id, svg) in drawings { try options.assets.addDrawing(id, svg: svg, png: AssetTests.png(), size: Size(width: 1200, height: 600)) }
        return options
    }
    private func diagram(_ id: String) -> String { #"{"kind": "diagram", "asset": "\#(id)", "alt": "Shows \#(id)", "title": "Title \#(id)"}"# }
    private static let words = [#"{"kind": "number", "value": "42", "text": "guests"}"#, #"{"kind": "point", "title": "Why", "text": "Because"}"#, #"{"kind": "quote", "text": "Good", "by": "Ada"}"#]
    private func document(_ items: [String], _ extra: String = "", width: Int = 680) -> String {
        #"{"schemaVersion": 1, "figure": {"message": "Message", \#(extra.isEmpty ? "" : extra + ", ")"items": [\#(items.joined(separator: ", "))]}, "frame": {"width": \#(width), "height": 100, "unit": "pt"}}"#
    }
    private func drawing(_ source: String, _ options: CompositionDiagramOptions? = nil) throws -> CompositionDrawing {
        try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source), options: options ?? Self.options())
    }
    private func message(_ source: String) -> String {
        do { _ = try drawing(source); return "accepted" } catch { return "\(error)" }
    }
    private func parts(_ items: [SceneItem]) -> (texts: [String: Point], drawings: [Rect]) {
        var texts: [String: Point] = [:], drawings: [Rect] = []
        func visit(_ items: [SceneItem]) {
            for item in items {
                switch item {
                case .text(let run): texts[run.text] = run.origin
                case .drawing(_, let rect): drawings.append(rect)
                case .group(let children, _, _), .labeled(let children, _): visit(children)
                default: break
                }
            }
        }
        visit(items)
        return (texts, drawings)
    }

    @Test func wordsStandBesideOneDiagramAndBelowItWhereItIsNarrow() throws {
        let source = document([diagram("one")] + Self.words, #""source": "Own count", "locale": "de""#), wide = try drawing(source), (texts, drawings) = parts(wide.scene.items)
        let place = try #require(drawings.first)
        #expect(try drawings.count == 1 && #require(texts["guests"]).x > place.maxX && #require(texts["Because"]).y > #require(texts["guests"]).y)
        #expect(texts["„Good“"] != nil && texts.keys.contains { $0.hasPrefix("Quelle:") } && wide.limitations.isEmpty && wide.diagnostics.map(\.code) == [.reduced])
        let narrow = try drawing(document([diagram("one")] + Self.words, width: 300)), below = parts(narrow.scene.items)
        #expect(try narrow.limitations == [.otherArrangement] && #require(below.texts["guests"]).y > #require(below.drawings.first).maxY)
    }

    @Test func severalDiagramsStandSideBySideOrBesideALargerFirst() throws {
        let alike = parts(try drawing(document([diagram("one"), diagram("two")])).scene.items).drawings
        #expect(alike.count == 2 && alike[0].y == alike[1].y && alike[0].width == alike[1].width && alike[0].maxX < alike[1].x)
        let first = parts(try drawing(document(["one", "two", "three"].map(diagram), #""layout": {"emphasis": "first"}"#)).scene.items).drawings
        #expect(first.count == 3 && first[0].width > first[1].width && first[1].x == first[2].x && first[1].maxY < first[2].y)
        let four = parts(try drawing(document(["one", "two", "three", "four"].map(diagram))).scene.items).drawings
        #expect(four.count == 4 && four[0].y == four[1].y && four[2].y == four[3].y && four[0].maxY < four[2].y)
    }

    @Test func theWidthsAreTheOnesInTheDrawing() throws {
        for (items, extra) in [([diagram("one")] + Self.words, ""), ([diagram("one"), diagram("two")], ""), (["one", "two", "three"].map(diagram), #""layout": {"emphasis": "first"}"#)] {
            for width in [300, 520, 680, 1000] {
                let source = document(items, extra, width: width)
                let (wire, frame) = try #require(try ProfileTemplates.block("figure", of: CompositionJSON.decode(Data(source.utf8))))
                let widths = try MessageFigure(wire: wire).diagramWidths(in: frame), shown = parts(try drawing(source).scene.items).drawings
                #expect(zip(widths, shown).allSatisfy { abs($0 - $1.width) < 0.01 } && widths.count == shown.count, "\(width): \(widths)")
            }
        }
    }

    @Test func aSmallDrawingIsNotEnlarged() throws {
        var options = CompositionDiagramOptions()
        try options.assets.addDrawing("one", png: AssetTests.png(), size: Size(width: 120, height: 90))
        try options.assets.addDrawing("two", png: AssetTests.png(), size: Size(width: 900, height: 450))
        let places = parts(try drawing(document([diagram("one"), diagram("two")]), options).scene.items).drawings
        #expect(places.count == 2 && places[0].width == 120 && places[0].height == 90 && places[1].width == 2 * places[1].height && places[1].width < 340)
    }

    @Test func aDrawingIsAnImageOfItsOwn() throws {
        let result = try drawing(document([diagram("one")]))
        #expect(result.svg.contains("data:image/svg+xml;base64,") && result.svg.contains(#"aria-label="Shows one""#))
        #expect(result.svg.contains(Data(Self.svg.utf8).base64EncodedString()))
        var options = CompositionDiagramOptions()
        try options.assets.addDrawing("one", pdf: MiniPDF.page(width: 100, height: 100), png: AssetTests.png(), size: Size(width: 100, height: 100))
        #expect(try drawing(document([diagram("one")]), options).svg.contains("data:image/png;base64,"))
    }

    @Test func aDrawingWithoutAFileForEveryOutputIsRefused() {
        var assets = LocalAssets()
        let size = Size(width: 10, height: 10), pdf = MiniPDF.page(width: 10, height: 10)
        #expect(throws: LocalAssets.Failure.self) { try assets.addDrawing("a", pdf: pdf, size: size) }
        #expect(throws: LocalAssets.Failure.self) { try assets.addDrawing("a", svg: Self.svg, size: size) }
        #expect(throws: LocalAssets.Failure.self) { try assets.addDrawing("a", pdf: Data("no".utf8), svg: Self.svg, size: size) }
        #expect(throws: LocalAssets.Failure.self) { try assets.addDrawing("a", pdf: pdf, svg: "no", size: size) }
        #expect(throws: LocalAssets.Failure.self) { try assets.addDrawing("a", pdf: pdf, svg: Self.svg, size: Size(width: 0, height: 1)) }
        #expect(assets.isEmpty)
        #expect(throws: Never.self) { try assets.addDrawing("a", pdf: pdf, svg: Self.svg, size: size) }
        #expect(assets.kind(of: "a") == .graphic)
        let before = assets.fingerprint
        assets.remove("a")
        #expect(throws: Never.self) { try assets.addDrawing("a", pdf: pdf, svg: Self.svg + " ", size: size) }
        #expect(assets.fingerprint != before)
    }

    @Test func wrongFiguresAreRefusedWithTheirPlace() throws {
        #expect(message(document(Self.words)).contains("figure.items.count at /figure/items"))
        #expect(message(document(Array(repeating: diagram("one"), count: 5))).contains("figure.items.count at /figure/items"))
        #expect(message(document([diagram("one"), #"{"kind": "star"}"#])).contains("figure.item.kind at /figure/items/1/kind"))
        #expect(message(document([#"{"kind": "diagram", "asset": "one"}"#])).contains("required at /figure/items/0/alt"))
        #expect(message(document([diagram("one"), #"{"kind": "number", "text": "a"}"#])).contains("required at /figure/items/1/value"))
        #expect(message(document([diagram("one")], #""layout": {"prefer": "above"}"#)).contains("figure.layout.prefer at /figure/layout/prefer"))
        #expect(try drawing(document([diagram("missing")])).limitations == [.assetPlaceholder])
    }

    @Test func theExamplesAreDrawnAsAsked() throws {
        var drawings: [String: String] = [:], options = CompositionDiagramOptions()
        for (id, width, height) in [("loans", 414.0, 240.0), ("hours", 314, 182)] {
            drawings[id] = try String(contentsOf: Self.folder.appendingPathComponent(id + ".svg"), encoding: .utf8)
            try options.assets.addDrawing(id, svg: drawings[id], png: AssetTests.png(), size: Size(width: width, height: height))
        }
        for name in ["library-saturday", "library-two-days"] {
            let result = try drawing(String(contentsOf: Self.folder.appendingPathComponent(name + ".composition.json"), encoding: .utf8), options)
            // The drawing of the loans was made for the width that it has in the first example.
            #expect(result.limitations.isEmpty && result.diagnostics.map(\.code) == (name == "library-two-days" ? [.reduced] : []), "\(name): \(result.diagnostics)")
            if let out = ProcessInfo.processInfo.environment["PREVIEW"] { try result.svg.write(toFile: out + "/" + name + ".svg", atomically: true, encoding: .utf8) }
        }
    }
}
