// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import CompositionTokens
import DesignTokens
import Foundation
import Testing

@Suite struct TokenThemeTests {
    static let themeFile = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Themes/widget.resolver.json")

    @Test func shippedResolverIsCurrent() throws {
        // Regenerate with: swift run composition-render --export-tokens > Themes/widget.resolver.json
        let shipped = try Data(contentsOf: Self.themeFile)
        #expect(shipped == (try WidgetThemeTokens.builtInResolverJSON()))
    }

    @Test(arguments: Appearance.allCases)
    func builtInThemeRoundTripsExactly(_ appearance: Appearance) throws {
        let resolver = try DTCGResolver(data: Data(contentsOf: Self.themeFile))
        #expect(resolver.modifiers["appearance"] == ["dark", "light"])
        let theme = try WidgetThemeTokens.theme(resolver: resolver, appearance: appearance)
        #expect(theme == WidgetTheme.standard(appearance))
    }

    @Test func absentPathsKeepTheBuiltInValues() throws {
        let json = #"""
        {
          "resolutionOrder": [{ "$ref": "#/sets/brand" }],
          "sets": { "brand": { "sources": [{
            "widget": {
              "status": { "info": { "$type": "color", "$value": { "colorSpace": "srgb", "components": [0, 0.5, 0.5], "alpha": 1 } } },
              "chart": { "blue": { "$type": "color", "$value": { "colorSpace": "srgb", "components": [0, 0.5, 0.5], "alpha": 1 } } },
              "font": { "sans": { "$type": "fontFamily", "$value": "Source Sans 3" } }
            }
          }] } }
        }
        """#
        let resolver = try DTCGResolver(data: Data(json.utf8))
        let theme = try WidgetThemeTokens.theme(resolver: resolver, appearance: .dark)
        let teal = RGBA(red: 0, green: 0.5, blue: 0.5)
        #expect(theme.info == teal)
        #expect(theme.chart[0] == teal)
        #expect(theme.fontFamily == "Source Sans 3")
        var expected = WidgetTheme.dark
        expected.info = teal
        expected.chart[0] = teal
        expected.fontFamily = "Source Sans 3"
        #expect(theme == expected)
    }
}
