// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import CompositionSVG
import Testing

/// Text states its measured width, so that a wider replacement font cannot run into a clip (#20).
/// `Tools/check_text_fit.py` measures the painted ink in a browser.
@Suite struct TextFitTests {
    let markup = #"<Card><Text value="Übersicht & Größe" weight="bold"/><Text value="Donaudampfschifffahrtsgesellschaft"/></Card>"#

    @Test func everyRunStatesItsMeasuredWidth() throws {
        let svg = SVGWriter().svg(try CompositionRenderer(width: 320).layout(markup: markup).scene)
        let runs = svg.components(separatedBy: "<text ").dropFirst()
        #expect(runs.count >= 2)
        for run in runs { #expect(run.contains(#" textLength=""#) && run.contains(#" lengthAdjust="spacingAndGlyphs""#)) }
    }

    @Test func fittingCanBeTurnedOff() throws {
        var writer = SVGWriter()
        writer.fitsText = false
        #expect(!writer.svg(try CompositionRenderer(width: 320).layout(markup: markup).scene).contains("textLength"))
    }

    @Test func labelledItemsAreNamedAndEscaped() {
        let path = ScenePath([.move(Point(x: 0, y: 0)), .line(Point(x: 4, y: 0)), .close])
        let scene = Scene(size: Size(width: 10, height: 10), background: nil,
                          items: [.labeled([.path(path, fill: .black, stroke: nil)], label: "A & \"B\""), .labeled([], label: "leer")])
        let svg = SVGWriter().svg(scene)
        #expect(svg.contains(#"<g role="img" aria-label="A &amp; &quot;B&quot;">"#))
        #expect(!svg.contains("leer"))
    }
}
