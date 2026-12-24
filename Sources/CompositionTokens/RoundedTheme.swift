// SPDX-License-Identifier: Apache-2.0
import ColorKit
import CompositionLayout
#if os(WASI)
import DesignTokensCore
#else
import DesignTokens
#endif

extension WidgetThemeTokens {
    /// The rounded look of the diagram profile `diagram-rounded-v1` in Swift-Styles, so that widgets stand
    /// next to charts in the same look: rounded bars with small gaps and a light gradient, and Inter.
    ///
    /// Surface, text, the blue, green and orange, and the shape of the marks are values of the profile. It has no
    /// further hues and no status colors: those are Apple's published system colors, moved towards the text color
    /// where they stand for words, until they reach 4.5 to 1 on every surface.
    ///
    /// The app links the product `FontPackSans` of Swift-Fonts, which has Inter. Without it an SVG names the
    /// font only, outlined text stays text, and a PDF fails with `PDFWriter.Failure.missingFont(_:)`.
    ///
    /// ```swift
    /// let options = CompositionDiagramOptions(lightTheme: try WidgetThemeTokens.rounded(.light),
    ///                                         darkTheme: try WidgetThemeTokens.rounded(.dark))
    /// ```
    public static func rounded(_ appearance: Appearance) throws -> WidgetTheme {
        let profile = DiagramProfile.rounded, bindings = try profile.styleBindings()
        let tokens = try profile.resolver().resolvePortable(context: ["theme": appearance == .dark ? "midnight" : "editorial"])
        func color(_ role: String) throws -> RGBA {
            guard let path = bindings.roleBindings[role], let value = tokens.color(path) else { throw DesignTokenError.invalidValue(role, "no color in the profile") }
            return RGBA(value)
        }
        let palette = bindings.categoricalPalette(in: tokens).map(RGBA.init), shape = try bindings.shape(in: tokens)
        guard palette.count >= 3 else { throw DesignTokenError.invalidValue("categorical", "fewer than three colors") }
        let ink = try color("labelColor"), paper = try color("background"), line = try color("stroke")

        var theme = WidgetTheme.standard(appearance)
        for (name, light, dark) in systemColors { theme.hues[name] = RGBA(appearance == .dark ? dark : light) }
        (theme.hues["blue"], theme.hues["green"], theme.hues["orange"]) = (palette[0], palette[1], palette[2])
        for (alias, name) in aliases { theme.hues[alias] = theme.hues[name] }
        theme.chart = chartNames.enumerated().map { theme.hues[$1] ?? theme.chart[$0] }
        theme.seriesOrder = ["blue", "green", "orange"] + chartNames.filter { !["blue", "green", "orange"].contains($0) }

        theme.prose = ink
        theme.surface = paper
        theme.surfaceSecondary = paper.mixed(with: ink, 0.04)
        theme.surfaceTertiary = paper.mixed(with: ink, 0.08)
        theme.surfaceElevated = appearance == .dark ? theme.surfaceSecondary : paper
        theme.surfaceElevatedSecondary = theme.surfaceSecondary
        theme.border = line
        theme.borderSubtle = paper.mixed(with: line, 0.6)
        theme.borderStrong = paper.mixed(with: ink, 0.35)

        func readable(_ color: RGBA) -> RGBA {
            let surfaces = [paper, theme.surfaceSecondary, theme.surfaceTertiary]
            let softFill = appearance == .light ? 0.12 : 0.2
            // Also on the soft fill of badges and callouts, which is a tint of the word's own color.
            func fits(_ word: RGBA) -> Bool {
                surfaces.allSatisfy { word.contrast(with: $0) >= 4.5 && word.contrast(with: $0.mixed(with: word, softFill)) >= 4.5 }
            }
            return stride(from: 0.0, through: 1, by: 0.05).lazy.map { color.mixed(with: ink, $0) }.first(where: fits) ?? ink
        }
        func word(_ hue: String) -> RGBA { readable(theme.hues[hue] ?? ink) }
        theme.secondary = readable(ink.mixed(with: paper, 0.3))
        theme.tertiary = readable(ink.mixed(with: paper, 0.5))
        (theme.success, theme.warning, theme.danger) = (word("green"), word("orange"), word("red"))
        (theme.info, theme.discovery, theme.caution) = (word("blue"), word("purple"), word("yellow"))

        (theme.markRadius, theme.markGap, theme.markGradient) = (shape.markRadius, shape.markGap, shape.markGradient)
        if let path = bindings.roleBindings["label"], let label = tokens.typography(path) { theme.fontFamily = label.fontFamily }
        return theme
    }

    /// The system colors of Apple's Human Interface Guidelines, light and dark, read on 2026-12-24.
    private static let systemColors: [(String, UInt32, UInt32)] = [
        ("red", 0xFF383C, 0xFF4245), ("yellow", 0xFFCC00, 0xFFD600), ("cyan", 0x00C0E8, 0x3CD3FE),
        ("teal", 0x00C3D0, 0x00D2E0), ("indigo", 0x6155F5, 0x6D7CFF), ("purple", 0xCB30E0, 0xDB34F2), ("pink", 0xFF2D55, 0xFF375F), ("brown", 0xAC7F5E, 0xB78A66),
    ]
    /// Hue names of the widget vocabulary that Apple does not have, by their neighbor.
    private static let aliases = [("rose", "pink"), ("fuchsia", "purple"), ("violet", "indigo"), ("sky", "cyan"), ("emerald", "green"), ("amber", "orange")]
}

extension RGBA {
    init(_ color: RGBColor) { self.init(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha) }
}
