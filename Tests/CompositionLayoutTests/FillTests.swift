// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import CompositionReadiness
import CompositionSVG
import Foundation
import Testing
#if canImport(CoreGraphics) && canImport(CoreText)
import CompositionPDF
#endif

/// Gradients and patterns in place of the color of a chart series.
@Suite struct FillTests {
    static let red = RGBA(0xFF0000), green = RGBA(0x00FF00), blue = RGBA(0x0000FF)
    static let tile = SceneFill.tile(SceneTile(width: 8, height: 6, background: green, shapes: [
        .init(.roundedRect(Rect(x: 0, y: 0, width: 4, height: 3), radius: 0), color: red)]))
    static let fade = SceneFill.gradient(angle: 90, stops: [.init(offset: 0, color: .white), .init(offset: 1, color: blue)])

    static func chart(_ kind: String, extra: String = "") -> String {
        #"<Chart data={[{ x: "A", a: 10, b: 20 }, { x: "B", a: 12, b: 20 }]} series={[{ type: "\#(kind)", dataKey: "a"\#(extra) }, { type: "\#(kind)", dataKey: "b" }]} xAxis="x" height={200} showLegend />"#
    }
    func scene(_ markup: String, fills: [SceneFill?]) throws -> Scene {
        var theme = WidgetTheme.light
        theme.seriesColors = [Self.red, Self.blue]
        theme.seriesFills = fills
        return try CompositionRenderer(theme: theme, width: 400).layout(markup: markup).scene
    }
    func fills(_ items: [SceneItem]) -> [(path: ScenePath, fill: SceneFill)] {
        items.flatMap { item -> [(path: ScenePath, fill: SceneFill)] in
            switch item {
            case .group(let children, _, _), .labeled(let children, _): fills(children)
            case .filled(let path, let fill): [(path, fill)]
            default: []
            }
        }
    }

    /// Two bars and the legend of each series.
    @Test func barsAndTheirLegendTakeTheFillOfTheirColor() throws {
        #expect(fills(try scene(Self.chart("bar"), fills: [Self.tile, Self.fade]).items).map(\.fill) == [Self.tile, Self.fade, Self.tile, Self.fade, Self.tile, Self.fade])
        #expect(fills(try scene(Self.chart("bar"), fills: [nil, Self.fade]).items).count == 3)
        #expect(fills(try scene(Self.chart("bar", extra: #", color: "green""#), fills: [Self.tile]).items).isEmpty, "a color of the markup wins")
        #expect(try scene(Self.chart("bar"), fills: []) == scene(Self.chart("bar"), fills: [nil, nil]))
    }

    @Test func linesStayPlainAndAreasAreSeeThrough() throws {
        #expect(try scene(Self.chart("line"), fills: [Self.tile, Self.fade]) == scene(Self.chart("line"), fills: []))
        let areas = fills(try scene(Self.chart("area"), fills: [Self.tile, Self.fade]).items).map(\.fill)
        #expect(areas.prefix(2) == [Self.tile.opacity(0.5), Self.fade.opacity(0.5)] && areas.suffix(2) == [Self.tile, Self.fade])
    }

    @Test func brokenFillsKeepTheColor() throws {
        let broken: [SceneFill] = [.gradient(angle: .infinity, stops: [.init(offset: 0, color: Self.red), .init(offset: 1, color: Self.blue)]),
                                   .gradient(angle: 0, stops: [.init(offset: 1, color: Self.red), .init(offset: 0, color: Self.blue)]),
                                   .tile(SceneTile(width: 0, height: 5, background: Self.red, shapes: []))]
        for fill in broken { #expect(try scene(Self.chart("bar"), fills: [fill]) == scene(Self.chart("bar"), fills: [])) }
    }

    @Test func svgDefinesAPatternOnce() throws {
        let svg = SVGWriter().svg(try scene(Self.chart("bar"), fills: [Self.tile, Self.fade]), idPrefix: "x")
        #expect(svg.components(separatedBy: "<pattern ").count == 2 && svg.components(separatedBy: "url(#x-t1)").count == 4)
        #expect(svg.contains("<pattern id=\"x-t1\" patternUnits=\"userSpaceOnUse\" width=\"8\" height=\"6\">"))
        #expect(svg.components(separatedBy: "<linearGradient ").count == 4)
    }

    #if canImport(CoreGraphics) && canImport(CoreText)
    @Test func thePDFHasPatternsAndGradients() throws {
        let scene = Scene(size: Size(width: 80, height: 48), items: [
            .filled(.roundedRect(Rect(x: 0, y: 0, width: 40, height: 48), radius: 0), Self.tile),
            .filled(.roundedRect(Rect(x: 40, y: 0, width: 40, height: 48), radius: 0), Self.fade)])
        let points = [Point(x: 2, y: 1), Point(x: 6, y: 1), Point(x: 2, y: 4), Point(x: 34, y: 43), Point(x: 60, y: 1), Point(x: 60, y: 46)]
        let colors = try PDFTests.colors(PDFWriter().pdf(scene), size: scene.size, at: points)
        let expected = [[255, 0, 0], [0, 255, 0], [0, 255, 0], [255, 0, 0], [250, 250, 255], [5, 5, 255]]
        for (color, wanted) in zip(colors, expected) { #expect(zip(color, wanted).allSatisfy { abs($0 - $1) <= 24 }, "\(colors)") }
    }
    #endif
}
