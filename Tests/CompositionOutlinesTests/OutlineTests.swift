// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import CompositionLayout
import struct CompositionLayout.SceneText // DiagramKit 0.4 has one too.
import CompositionOutlines
import CompositionSVG
import CompositionTokens
import DiagramKit
import Foundation
import Testing

@MainActor @Suite struct OutlineTests {
    static let cases = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("TextFit")

    func scene(_ markup: String, width: Double = 480, dark: Bool = false) throws -> Scene {
        try CompositionRenderer(theme: dark ? .dark : .light, width: width, drawsBackground: true).layout(markup: markup).scene
    }

    /// The outer bounds of every path in a labelled run.
    func runs(_ items: [SceneItem]) -> [(label: String, box: (minX: Double, maxX: Double, minY: Double, maxY: Double))] {
        items.flatMap { item -> [(label: String, box: (minX: Double, maxX: Double, minY: Double, maxY: Double))] in
            switch item {
            case .path, .shaded, .filled, .text, .image, .drawing: return []
            case .group(let children, _, _): return runs(children)
            case .labeled(let children, let label):
                var points: [Point] = []
                for case .path(let path, _, _) in children {
                    for command in path.commands {
                        switch command {
                        case .move(let p), .line(let p): points.append(p)
                        case .curve(let a, let b, let c): points += [a, b, c]
                        case .close: break
                        }
                    }
                }
                guard !points.isEmpty else { return [] }
                return [(label, (points.map(\.x).min()!, points.map(\.x).max()!, points.map(\.y).min()!, points.map(\.y).max()!))]
            }
        }
    }

    func texts(_ items: [SceneItem]) -> [SceneText] {
        items.flatMap { item -> [SceneText] in
            switch item {
            case .path, .shaded, .filled, .image, .drawing: []
            case .text(let text): [text]
            case .group(let children, _, _), .labeled(let children, _): texts(children)
            }
        }
    }

    @Test(arguments: [320.0, 640.0], [false, true])
    func everyFixtureLosesItsTextElements(_ width: Double, _ dark: Bool) throws {
        let widget = try String(contentsOf: Self.cases.appendingPathComponent("mixed.widget"), encoding: .utf8)
        let source = try scene(widget, width: width, dark: dark)
        let outlined = TextOutliner().outlined(source)
        let svg = SVGWriter().svg(outlined)
        #expect(TextOutliner().uncovered(in: source).isEmpty)
        #expect(!svg.contains("<text") && !svg.contains("font-family"))
        #expect(svg == SVGWriter().svg(TextOutliner().outlined(source)), "equal scenes give equal bytes")
        // One labelled run for each run of text, in the same order and within the measured width.
        let before = texts(source.items).filter { !$0.text.allSatisfy(\.isWhitespace) }
        let after = runs(outlined.items)
        #expect(before.map(\.text) == after.map(\.label))
        for (text, run) in zip(before, after) {
            let slack = 0.12 * text.font.size
            #expect(run.box.minX >= text.origin.x - slack && run.box.maxX <= text.origin.x + text.width + slack, "\(text.text)")
            #expect(run.box.maxY <= text.origin.y + 0.4 * text.font.size && run.box.minY >= text.origin.y - 1.2 * text.font.size)
        }
    }

    /// The rounded theme is outlined in Inter: every run, in every weight, within the width its metrics gave.
    @Test(arguments: Appearance.allCases) func theRoundedThemeIsOutlinedInInter(_ appearance: Appearance) throws {
        let widget = try String(contentsOf: Self.cases.appendingPathComponent("mixed.widget"), encoding: .utf8)
        let source = try CompositionRenderer(theme: WidgetThemeTokens.rounded(appearance), width: 480).layout(markup: widget).scene
        #expect(source.sansFamily == .inter)
        let outlined = TextOutliner().outlined(source)
        #expect(!SVGWriter().svg(outlined).contains("<text"))
        let before = texts(source.items).filter { !$0.text.allSatisfy(\.isWhitespace) }, after = runs(outlined.items)
        #expect(before.map(\.text) == after.map(\.label))
        for (text, run) in zip(before, after) {
            let slack = 0.12 * text.font.size
            #expect(run.box.minX >= text.origin.x - slack && run.box.maxX <= text.origin.x + text.width + slack, "\(text.text)")
        }
        let shapes = [FontWeight.regular, .medium, .semibold, .bold].map { weight -> SceneItem in
            var scene = Scene(size: Size(width: 100, height: 20), items: [.text(SceneText(text: "Hamburg", origin: Point(x: 0, y: 15), font: FontSpec(size: 16, weight: weight), color: .black, width: 60))])
            scene.sansFamily = .inter
            return TextOutliner().outlined(scene).items[0]
        }
        #expect(Set(shapes).count == 4, "each weight has its own outlines")
    }

    @Test func weightsSlopesAndFamiliesHaveTheirOwnOutlines() throws {
        func path(_ markup: String) throws -> String { SVGWriter().svg(TextOutliner().outlined(try scene(markup))) }
        let variants = try ["normal", "medium", "semibold", "bold"].map { try path(#"<Text value="Grün" weight="\#($0)"/>"#) }
        #expect(Set(variants).count == 4)
        #expect(try path("<Markdown value=\"*Grün*\"/>") != path("<Markdown value=\"Grün\"/>"))
        #expect(try path("<Markdown value=\"`Grün`\"/>") != path("<Markdown value=\"Grün\"/>"))
    }

    @Test func charactersWithoutAGlyphStayTextWhereTheyWere() throws {
        let source = try scene(#"<Text value="Ja 漢字 gut"/>"#)
        #expect(TextOutliner().uncovered(in: source) == ["漢", "字"])
        let original = try #require(texts(source.items).first)
        let outlined = TextOutliner().outlined(source)
        let rest = try #require(texts(outlined.items).first)
        #expect(texts(outlined.items).count == 1 && rest.text == "漢字")
        #expect(rest.origin.x > original.origin.x && rest.origin.x + rest.width < original.origin.x + original.width)
        #expect(SVGWriter().svg(outlined).contains(#"<g role="img" aria-label="Ja 漢字 gut">"#))
    }

    @Test func theEngineOutlinesTheSVGOnly() throws {
        var options = CompositionDiagramOptions()
        options.svgTextOutliner = TextOutliner()
        let request = DiagramRequest(language: .widget, source: #"<Card><Text value="Hallo"/></Card>"#)
        let outlined = try CompositionDiagramEngine.drawing(for: request, options: options)
        let plain = try CompositionDiagramEngine.drawing(for: request)
        #expect(!outlined.svg.contains("<text") && plain.svg.contains("<text"))
        #expect(outlined.scene == plain.scene, "the PDF keeps text")
    }
}
