// SPDX-License-Identifier: Apache-2.0

extension WidgetTheme {
    /// This theme in the colors and the font of a document. A value that is nil or empty, or that the theme
    /// already has, changes nothing.
    ///
    /// The other surfaces, borders and quiet texts are mixed from the new ones. `accent` takes the place of the
    /// informational color: links, selections and progress. Status colors and named hues keep their meaning and
    /// move towards the text color until they can be read on the new surface.
    ///
    /// - Parameters:
    ///   - surface: The page and cards; the other surfaces are mixed from it.
    ///   - prose: Body text; quiet texts are mixed from it.
    ///   - border: Borders and grid lines.
    ///   - accent: Links, selections and progress.
    ///   - series: The colors of chart series that name none, in order.
    ///   - fontFamily: A name of `UIFontMetrics.Family`; the layout has no metrics for others, so
    ///     the font of the theme stays.
    /// - Returns: The changed theme, or this one when nothing is new.
    public func styled(surface: RGBA? = nil, prose: RGBA? = nil, border: RGBA? = nil, accent: RGBA? = nil,
                       series: [RGBA] = [], fontFamily: String? = nil) -> WidgetTheme {
        var theme = self
        if let fontFamily, UIFontMetrics.Family(rawValue: fontFamily) != nil { theme.fontFamily = fontFamily }

        let paper = surface ?? self.surface
        // A new surface can hide the text of the theme.
        let candidates = [self.prose, WidgetTheme.light.prose, WidgetTheme.dark.prose]
        let ink = prose ?? candidates.first { $0.contrast(with: paper) >= 4.5 } ?? contrastingText(on: paper)
        let changesGround = paper != self.surface || ink != self.prose
        if changesGround {
            theme.prose = ink
            theme.surface = paper
            theme.surfaceSecondary = paper.mixed(with: ink, 0.04)
            theme.surfaceTertiary = paper.mixed(with: ink, 0.08)
            theme.surfaceElevated = appearance == .dark ? theme.surfaceSecondary : paper
            theme.surfaceElevatedSecondary = theme.surfaceSecondary
            theme.secondary = theme.readable(ink.mixed(with: paper, 0.3))
            theme.tertiary = theme.readable(ink.mixed(with: paper, 0.5))
            theme.success = theme.readable(success)
            theme.warning = theme.readable(warning)
            theme.danger = theme.readable(danger)
            theme.info = theme.readable(info)
            theme.discovery = theme.readable(discovery)
            theme.caution = theme.readable(caution)
        }
        if let line = border ?? (changesGround ? paper.mixed(with: ink, 0.18) : nil), changesGround || line != self.border {
            theme.border = line
            theme.borderSubtle = paper.mixed(with: line, 0.6)
            theme.borderStrong = paper.mixed(with: ink, 0.35)
        }

        let current = seriesColors.isEmpty ? orderedSeriesColors : seriesColors
        // A theme and its document style often share their first colors. Then the theme keeps its own.
        let own = !series.isEmpty && Array(current.prefix(series.count)) == series
        if !series.isEmpty, !own { theme.seriesColors = series }
        if let accent, accent != current.first { theme.info = theme.readable(accent) }
        return theme
    }

    /// The colors of ``chart`` in ``seriesOrder``.
    package var orderedSeriesColors: [RGBA] {
        seriesOrder.compactMap { WidgetTheme.chartNames.firstIndex(of: $0) }.filter(chart.indices.contains).map { chart[$0] }
    }

    /// `color` moved towards the text color until it reaches 4.5 to 1 on every surface, also on the soft fill
    /// that badges and callouts mix from the word's own color.
    ///
    /// - Parameter color: The color of a word.
    /// - Returns: The first step that can be read, or the text color.
    public func readable(_ color: RGBA) -> RGBA {
        let surfaces = [surface, surfaceSecondary, surfaceTertiary]
        let softFill = appearance == .light ? 0.12 : 0.2
        func fits(_ word: RGBA) -> Bool {
            surfaces.allSatisfy { word.contrast(with: $0) >= 4.5 && word.contrast(with: $0.mixed(with: word, softFill)) >= 4.5 }
        }
        var share = 0.0
        while share < 1 {
            let word = color.mixed(with: prose, share)
            if fits(word) { return word }
            share += 0.05
        }
        return prose
    }
}
