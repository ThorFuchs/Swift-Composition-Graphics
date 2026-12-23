// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import CompositionLayout
import CompositionSVG
import CompositionTokens
import Foundation
import Testing

@Test(arguments: Appearance.allCases)
func builtInTokensDrawTheBuiltInTheme(_ appearance: Appearance) throws {
    let markup = #"<Card><Title value="Hello"/><Badge label="New" color="info"/></Card>"#
    let theme = WidgetThemeTokens.theme(from: .init(name: "empty"), appearance: appearance)
    #expect(theme == WidgetTheme.standard(appearance))
    let svg = SVGWriter().svg(try CompositionRenderer(theme: theme, width: 480).layout(markup: markup).scene)
    #expect(svg.hasPrefix("<svg") && svg.contains("Hello"))
}
