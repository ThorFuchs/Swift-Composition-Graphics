// SPDX-License-Identifier: Apache-2.0
@testable import CompositionDiagrams
import CompositionLayout
import CompositionTokens
import DiagramKit
import Foundation
import Testing

/// `DiagramRequest.style`: the document's colors and font instead of those of the theme.
@Suite struct DocumentStyleTests {
    static let light = DiagramStyle(
        ink: DiagramColor(hex: "#3B0A45"), background: DiagramColor(hex: "#FFF4D6"), lineColor: DiagramColor(hex: "#A0522D"),
        accent: DiagramColor(hex: "#C2185B"), palette: ["#C2185B", "#00796B", "#5D4037"].compactMap { DiagramColor(hex: $0) })
    static let dark = DiagramStyle(
        ink: DiagramColor(hex: "#E0FFE0"), background: DiagramColor(hex: "#10241A"),
        accent: DiagramColor(hex: "#FFAB40"), palette: ["#FFAB40", "#80DEEA"].compactMap { DiagramColor(hex: $0) })

    func svg(_ source: String, _ style: DiagramStyle?, _ appearance: DiagramAppearance = .light, options: CompositionDiagramOptions = .init()) throws -> String {
        try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: source, appearance: appearance, style: style), options: options).svg
    }

    @Test func noStyleChangesNothing() throws {
        let plain = try svg(RoundedThemeTests.stacked, nil)
        #expect(try svg(RoundedThemeTests.stacked, DiagramStyle()) == plain)
    }

    @Test func seriesTakeThePaletteUnlessTheyNameAColor() throws {
        let drawn = try svg(RoundedThemeTests.stacked, Self.light).uppercased()
        #expect(drawn.contains("#C2185B") && drawn.contains("#00796B"))
        #expect(!drawn.contains(WidgetTheme.light.chart[0].hex.uppercased()))
        let named = RoundedThemeTests.stacked.replacingOccurrences(of: #"dataKey: "a","#, with: #"dataKey: "a", color: "blue","#)
        #expect(try svg(named, Self.light).uppercased().contains(WidgetTheme.light.chart[0].hex.uppercased()))
    }

    /// The palette can be that of the theme, which then keeps its own list of colors.
    @Test(arguments: [false, true]) func seriesTakeTheFillsOfTheirColors(_ rounded: Bool) throws {
        let options = rounded ? CompositionDiagramOptions(lightTheme: try WidgetThemeTokens.rounded(.light)) : .init()
        let theme = options.lightTheme
        let ordered = theme.seriesOrder.prefix(2).compactMap { WidgetThemeTokens.chartNames.firstIndex(of: $0) }.map { theme.chart[$0] }
        func hex(_ color: RGBA) -> DiagramColor? { DiagramColor(hex: String(color.hex.prefix(7))) }
        var style = rounded ? DiagramStyle(palette: ordered.compactMap(hex)) : Self.light
        style.fills = [.pattern(DiagramPattern("dots.fine")), .gradient(DiagramGradient(angle: 90, colors: style.palette))]
        let drawn = try svg(RoundedThemeTests.stacked, style, options: options)
        #expect(drawn.contains("<pattern ") && drawn.contains("<linearGradient "))
        // A color that the markup names keeps its meaning, and an unknown pattern the plain color.
        let named = RoundedThemeTests.stacked.replacingOccurrences(of: #"dataKey: "a","#, with: ##"dataKey: "a", color: "#123456","##)
        #expect(!(try svg(named, style, options: options).contains("<pattern ")))
        style.fills = [.pattern(DiagramPattern("no.such")), .plain]
        var plain = style
        plain.fills = []
        #expect(try svg(RoundedThemeTests.stacked, style, options: options) == svg(RoundedThemeTests.stacked, plain, options: options))
    }

    /// A composition document names no colors, so nothing of it stays in the blue of the theme.
    @Test func compositionsTakeTheAccent() throws {
        let gantt = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Examples/Gantt/spring-exhibition.composition.json"), encoding: .utf8)
        let drawn = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: gantt, style: Self.light)).svg.uppercased()
        #expect(drawn.contains("#C2185B") && !drawn.contains(WidgetTheme.light.chart[0].hex.uppercased()))
    }

    @Test(arguments: [(light, Appearance.light), (dark, .dark)]) func wordsStayReadable(_ style: DiagramStyle, _ appearance: Appearance) throws {
        let request = DiagramRequest(language: .widget, source: "<Box/>", appearance: appearance == .dark ? .dark : .light, style: style)
        for options in [CompositionDiagramOptions(), CompositionDiagramOptions(lightTheme: try WidgetThemeTokens.rounded(.light), darkTheme: try WidgetThemeTokens.rounded(.dark))] {
            let theme = try CompositionDiagramEngine.styledTheme(for: request, options: options)
            for word in [theme.prose, theme.secondary, theme.tertiary, theme.success, theme.warning, theme.danger, theme.info, theme.discovery, theme.caution] {
                for surface in [theme.surface, theme.surfaceSecondary, theme.surfaceTertiary, theme.surfaceElevated] {
                    #expect(word.contrast(with: surface) >= 4.5, "\(word.hex) on \(surface.hex)")
                }
            }
        }
    }

    /// Only a background: the text of the light theme would vanish on it.
    @Test func aDarkBackgroundGetsLightText() {
        let theme = WidgetTheme.light.styled(surface: RGBA(0x101418))
        #expect(theme.prose.contrast(with: theme.surface) >= 4.5)
    }

    @Test func onlyFontsWithMetricsAreUsed() {
        #expect(WidgetTheme.light.styled(fontFamily: "Inter").fontFamily == "Inter")
        #expect(WidgetTheme.light.styled(fontFamily: "Papyrus") == .light)
    }

    @Test func theThemesOwnColorsChangeNothing() throws {
        for appearance in Appearance.allCases {
            let theme = try WidgetThemeTokens.rounded(appearance)
            let names = theme.seriesOrder.prefix(3).compactMap { WidgetThemeTokens.chartNames.firstIndex(of: $0) }.map { theme.chart[$0] }
            #expect(theme.styled(surface: theme.surface, prose: theme.prose, border: theme.border, accent: names[0], series: names, fontFamily: "Inter") == theme)
        }
    }

    @Test func aBrokenStyleIsRefused() {
        #expect(throws: DiagramError.self) { try svg("<Box/>", DiagramStyle(palette: [DiagramColor(red: 1, green: 2, blue: 3)])) }
    }
}
