// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import CompositionSVG
import CompositionTokens
import Foundation
import Testing
#if canImport(CoreGraphics) && canImport(CoreText)
import CompositionPDF
import CoreText
#endif

/// The rounded theme: colors and shape of the diagram profile `diagram-rounded-v1`, text in Inter.
@Suite struct RoundedThemeTests {
    static let stacked = #"<Chart data={[{ x: "A", a: 10, b: 20 }, { x: "B", a: -10, b: -20 }]} series={[{ type: "bar", dataKey: "a", stack: "s" }, { type: "bar", dataKey: "b", stack: "s" }]} xAxis="x" height={200} />"#

    func scene(_ markup: String, _ theme: WidgetTheme) throws -> Scene {
        try CompositionRenderer(theme: theme, width: 400).layout(markup: markup).scene
    }
    func flat(_ items: [SceneItem]) -> [SceneItem] {
        items.flatMap { item -> [SceneItem] in
            switch item {
            case .group(let children, _, _), .labeled(let children, _): flat(children)
            default: [item]
            }
        }
    }
    func bounds(_ path: ScenePath) -> ClosedRange<Double> {
        let ys = path.commands.compactMap { command -> Double? in
            switch command {
            case .move(let p), .line(let p), .curve(_, _, let p): p.y
            case .close: nil
            }
        }
        return ys.min()!...ys.max()!
    }

    @Test(arguments: Appearance.allCases) func wordsAreReadableOnEverySurface(_ appearance: Appearance) throws {
        let theme = try WidgetThemeTokens.rounded(appearance)
        #expect(theme.fontFamily == "Inter" && theme.markRadius == 8 && theme.markGap == 2.5 && theme.markGradient == 0.24)
        for color in [theme.prose, theme.secondary, theme.tertiary, theme.success, theme.warning, theme.danger, theme.info, theme.discovery, theme.caution] {
            for surface in [theme.surface, theme.surfaceSecondary, theme.surfaceTertiary, theme.surfaceElevated, theme.surfaceElevatedSecondary] {
                #expect(color.contrast(with: surface) >= 4.5, "\(color.hex) on \(surface.hex)")
                let soft = surface.mixed(with: color, appearance == .light ? 0.12 : 0.2)
                #expect(color == theme.prose || color.contrast(with: soft) >= 4.5, "\(color.hex) on its own soft fill")
            }
        }
        #expect(theme.chart.count == WidgetThemeTokens.chartNames.count)
        #expect(theme.chart[0].hex.uppercased() == (appearance == .light ? "#0088FF" : "#0091FF"))
    }

    /// The gap comes out of the inside of a stack: its far end stays on the total, above and below the axis.
    @Test func stacksKeepTheirTotals() throws {
        let rounded = try WidgetThemeTokens.rounded(.light)
        var plain = rounded
        (plain.markGap, plain.markGradient) = (0, 0)
        let pieces = flat(try scene(Self.stacked, rounded).items).compactMap { item in if case .shaded(let path, _, _) = item { bounds(path) } else { nil } }
        let whole = flat(try scene(Self.stacked, plain).items).compactMap { item -> ClosedRange<Double>? in
            if case .path(let path, .some(let fill), nil) = item, plain.chart.contains(fill) { bounds(path) } else { nil }
        }.prefix(4)
        #expect(pieces.count == 4 && whole.count == 4)
        // A at the axis, B on top of it with the gap at its lower end; then the same downwards.
        #expect(pieces[0] == whole[0] && pieces[2] == whole[2])
        #expect(pieces[1].lowerBound == whole[1].lowerBound && abs(whole[1].upperBound - pieces[1].upperBound - 2.5) < 0.011)
        #expect(pieces[3].upperBound == whole[3].upperBound && abs(pieces[3].lowerBound - whole[3].lowerBound - 2.5) < 0.011)
    }

    @Test func seriesWithoutColorsFollowTheProfile() throws {
        let theme = try WidgetThemeTokens.rounded(.light)
        let bottoms = flat(try scene(Self.stacked, theme).items).compactMap { item in if case .shaded(_, _, let bottom) = item { bottom } else { nil } }
        #expect(bottoms.prefix(2) == [theme.chart[0], theme.chart[3]], "blue, then green")
    }

    @Test func gradientsHaveTheirOwnIDs() throws {
        let drawn = try scene(Self.stacked, WidgetThemeTokens.rounded(.dark))
        let svg = SVGWriter().svg(drawn, idPrefix: "x")
        for id in ["x-g1", "x-g2", "x-g3", "x-g4"] {
            #expect(svg.contains("<linearGradient id=\"\(id)\"") && svg.contains("fill=\"url(#\(id))\""))
        }
        #expect(svg.contains("font-family=\"Inter, sans-serif\"") && !svg.contains("Source Sans"))
    }

    /// The metrics follow the theme, unless the caller names a family.
    @Test func theMeasurerFollowsTheTheme() throws {
        let inter = try WidgetThemeTokens.rounded(.light), markup = #"<Text value="Quarterly review" />"#
        #expect(try scene(markup, inter).sansFamily == .inter)
        #expect(try scene(markup, .light).sansFamily == .sourceSans3)
        #expect(try CompositionRenderer(theme: inter, measurer: UIFontMetrics(family: .sourceSans3)).layout(markup: markup).scene.sansFamily == .sourceSans3)
        #expect(UIFontMetrics().width(of: "Quarterly", font: FontSpec(size: 16)) == UIFontMetrics(family: .sourceSans3).width(of: "Quarterly", font: FontSpec(size: 16)))
        #expect(UIFontMetrics(family: .inter).width(of: "x", font: FontSpec(family: .mono, size: 16)) == UIFontMetrics().width(of: "x", font: FontSpec(family: .mono, size: 16)))
    }

    #if canImport(CoreGraphics) && canImport(CoreText)
    /// CoreText draws the instance the tables measured: weight, slope and optical size.
    @Test func coreTextMatchesTheInterMetrics() throws {
        let metrics = UIFontMetrics(family: .inter)
        var writer = PDFWriter()
        writer.family = .inter
        for size in [11.0, 16, 40] {
            for weight in [FontWeight.regular, .medium, .semibold, .bold] {
                for italic in [false, true] {
                    let font = FontSpec(size: size, weight: weight, italic: italic), text = "Quarterly review 12,480"
                    let attributes: [CFString: Any] = [kCTFontAttributeName: writer.ctFont(font), kCTKernAttributeName: 0 as CFNumber, kCTLigatureAttributeName: 0 as CFNumber]
                    let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!)
                    let drawn = CTLineGetTypographicBounds(line, nil, nil, nil), measured = metrics.width(of: text, font: font)
                    #expect(abs(drawn - measured) <= max(0.1, measured * 0.002), "\(font): \(drawn) instead of \(measured)")
                }
            }
        }
    }

    @Test func thePDFHasTheGradient() throws {
        let drawn = try scene(Self.stacked, WidgetThemeTokens.rounded(.light))
        let pdf = try PDFWriter().pdf(drawn)
        let bar = try #require(flat(drawn.items).compactMap { item -> ScenePath? in if case .shaded(let path, _, _) = item { path } else { nil } }.first)
        guard case .move(let start)? = bar.commands.first else { return }
        let x = start.x + 12, range = bounds(bar)
        let colors = try PDFTests.colors(pdf, size: drawn.size, at: [Point(x: x, y: range.lowerBound + 2), Point(x: x, y: range.upperBound - 2)])
        #expect(colors[0][0] > colors[1][0] + 30, "lighter at the top: \(colors)")
    }
    #endif
}
