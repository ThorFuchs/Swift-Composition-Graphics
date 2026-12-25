// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import CompositionMarkup
import CompositionSVG
import CompositionTemplates
import CompositionTokens
import Foundation
import Testing

/// The refined finish over every specimen, and the choices it makes.
@Suite struct RefinedTemplateTests {
    private func markup(_ profile: String, _ input: String, parameters: String = "{}", width: Int = 320) throws -> String {
        let json = #"{"schemaVersion": 1, "profile": "composition.\#(profile)", "frame": {"width": \#(width), "height": 200, "unit": "pt", "padding": 16}, "parameters": \#(parameters), "input": \#(input)}"#
        return try ProfileTemplates.bundled(finish: .refined).lower(json: Data(json.utf8), bindings: AssetBindings()).markup
    }

    @Test func everySpecimenFitsItsWidth() throws {
        let catalogue = try #require(SpecimenTests.catalogue), templates = try ProfileTemplates.bundled(finish: .refined)
        let assets = try AssetTests.samples()
        for appearance in Appearance.allCases {
            let theme = try WidgetThemeTokens.rounded(appearance)
            for specimen in catalogue.specimens {
                let lowered = try templates.lower(specimen.request, artwork: assets.bindings)
                var renderer = CompositionRenderer(theme: theme, width: lowered.width, drawsBackground: true)
                renderer.assets = assets
                let result = renderer.layout(lowered.element)
                let warnings = result.diagnostics.filter { $0.severity == .warning || $0.code == .imageNotLoaded }
                #expect(warnings.isEmpty, "\(specimen.id): \(warnings.map(\.description))")
                // The markup reads back as the same drawing, also with colors for light and dark.
                let reparsed = try renderer.layout(markup: lowered.markup)
                #expect(SVGWriter().svg(reparsed.scene) == SVGWriter().svg(result.scene), "\(specimen.id): markup round trip differs")
            }
        }
    }

    @Test func longNumbersSideBySideShareOneSmallerSize() throws {
        let card = try markup("comparison-card", #"{"left": {"title": "Members", "value": 1284000, "currency": "EUR"}, "right": {"title": "Guests", "value": 932500, "currency": "EUR"}}"#,
                              parameters: #"{"numberFormat": "currency"}"#)
        #expect(card.contains("1,284,000\"") && !card.contains("1,284,000.00"))
        #expect(card.components(separatedBy: "<Title").count == 3)
        #expect(!card.contains("2xl"))
    }

    @Test func aStripWithoutRoomGoesDownwards() throws {
        let metrics = #"{"metrics": [{"title": "Visits", "value": 1284000}, {"title": "Loans", "value": 5310000}, {"title": "Events", "value": 4200000}]}"#
        #expect(try markup("metric-strip", metrics, width: 640).contains("<Grid"))
        let narrow = try markup("metric-strip", metrics, width: 240)
        #expect(!narrow.contains("<Grid") && narrow.contains("<Divider"))
    }

    @Test func yearsHaveNoSeparatorAndOtherThousandsDo() throws {
        let opened = try markup("key-value-card", #"{"fields": [{"key": "a", "label": "Opened", "value": 1974}, {"key": "b", "label": "Area", "value": 4200, "unit": "m²"}]}"#)
        #expect(opened.contains("\"1974\"") && opened.contains("4,200"))
        let counts = try markup("key-value-card", #"{"fields": [{"key": "a", "label": "Loans", "value": 1890}, {"key": "b", "label": "Visits", "value": 3120}]}"#)
        #expect(counts.contains("1,890") && counts.contains("3,120"))
    }

    @Test func aRangeIsReadable() throws {
        let below = #"{"title": "Night", "domainMin": -20, "domainMax": 20, "lower": -2.5, "upper": -1}"#
        #expect(try markup("range-card", below).contains("\u{2212}2.5 to \u{2212}1"))
        #expect(try markup("range-card", below, parameters: #"{"locale": "de-DE"}"#).contains("\u{2212}2,5 bis \u{2212}1"))
        let point = try markup("range-card", #"{"title": "Exact", "domainMin": 0, "domainMax": 1, "lower": 0.5, "upper": 0.5}"#)
        #expect(point.contains("\"0.5\"") && point.contains("background=\"blue\""))
    }

    @Test func aFilledTrackEndsOnItsValue() throws {
        // 288 points of track, half of it filled.
        let card = try markup("progress-card", #"{"title": "Returned", "value": 125, "minimum": 0, "maximum": 250}"#)
        #expect(card.contains("width=\"144px\"") && card.contains("of\u{00A0}250"))
        #expect(try !markup("progress-card", #"{"title": "Returned", "value": 0, "minimum": 0, "maximum": 250}"#).contains("background=\"blue\" height=\"10px\" radius=\"1"))
    }

    @Test func aSparklineKeepsGapsAndLabelsItsEnds() throws {
        let widget = #"<Chart sparkline data={[{"x": "Jan", "y": 1}, {"x": "Feb", "y": 3}, {"x": "Mar"}, {"x": "Apr", "y": 2}, {"x": "May", "y": 4}]} series={[{"type": "line", "dataKey": "y"}]} xAxis={{"dataKey": "x"}} showLegend={false} height={60} />"#
        let scene = try CompositionRenderer(theme: .light, width: 200).layout(markup: widget).scene
        var texts: [String] = [], lines = 0
        func walk(_ items: [SceneItem]) {
            for item in items {
                if case .text(let t) = item { texts.append(t.text) }
                if case .path(_, _, let stroke?) = item, stroke.width == 2 { lines += 1 }
                if case .group(let inner, _, _) = item { walk(inner) }
            }
        }
        walk(scene.items)
        #expect(texts == ["Jan", "May"])
        #expect(lines == 2)
    }
}
