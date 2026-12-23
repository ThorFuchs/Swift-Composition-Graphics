// SPDX-License-Identifier: Apache-2.0
import ColorKit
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

    /// The published entry point: a `Theme` a host resolved and changed itself.
    @Test(arguments: Appearance.allCases)
    func resolvedThemeWithHostValues(_ appearance: Appearance) throws {
        let resolver = try DTCGResolver(data: Data(contentsOf: Self.themeFile))
        var tokens: DesignTokens.Theme = try resolver.resolve(context: ["appearance": appearance.rawValue])
        tokens.values["widget.status.info"] = .color(RGBColor(red: 0, green: 0.5, blue: 0.5))
        tokens.values["widget.font.sans"] = .fontFamily("Literata")
        var expected = WidgetTheme.standard(appearance)
        expected.info = RGBA(red: 0, green: 0.5, blue: 0.5)
        expected.fontFamily = "Literata"
        #expect(WidgetThemeTokens.theme(from: tokens, appearance: appearance) == expected)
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
