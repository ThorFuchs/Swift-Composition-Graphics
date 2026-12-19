// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import CompositionMarkup
import CompositionSVG
import CompositionTemplates
import Foundation
import Testing

/// The code examples of the DocC catalogues, so that the documentation keeps compiling and
/// stays true.
@Suite struct DocumentationExampleTests {
    @Test func markupOverview() throws {
        let card = try MarkupParser.parse(#"<Card size="sm"><Text value="Saved" color="success"/></Card>"#)
        #expect(card.canonicalName == "card")
        #expect(card["size"]?.string == "sm")
        let segments = MarkupParser.split("Intro\n\n<Card><Text value=\"Hi\"/></Card>\n\nOutro")
        #expect(segments.count == 3)
    }

    @Test func literalExamples() {
        #expect(MarkupLiteral.parse("{ x: 4, top: 2 }")["x"]?.number == 4)
        #expect(MarkupLiteral.parse("[{ label: 'A', value: 'a' }]").array?.count == 1)
        #expect(MarkupLiteral.parse("total.toFixed(2)") == .code("total.toFixed(2)"))
        #expect(MarkupLiteral.parse("{ label }")["label"] == .code("label"))
    }

    @Test func layoutOverview() throws {
        let renderer = CompositionRenderer(theme: .light, width: 480)
        let result = try renderer.layout(markup: """
        <Card size="sm">
          <Row gap={2}><Icon name="calendar"/><Title value="Quarterly review" size="sm"/></Row>
          <Caption value="Thursday, 10:00 · Room 4B"/>
        </Card>
        """)
        #expect(result.scene.size.width <= 360)
        #expect(result.diagnostics.isEmpty)
        #expect(SVGWriter().svg(result.scene).hasPrefix("<svg"))
    }

    @Test func nativeRequest() throws {
        let codec = CompositionCodec(registry: try ProfileRegistry.bundled(), bindings: try AssetBindings())
        let request = CompositionRequest(
            instance: CompositionInstance(declaration: .scalarCard(
                input: ScalarCardInput(title: "Employees", value: JSONNumber(1280)),
                parameters: ScalarCardParameters(numberFormat: .integer))),
            frame: CompositionFrame(width: JSONNumber(320), height: JSONNumber(200), unit: .pt, padding: JSONNumber(12)))
        let admitted = try codec.validate(request)
        #expect(admitted.request.profile == .scalarCard)

        let lowered = try ProfileTemplates(registry: codec.registry).lower(admitted.request)
        let result = CompositionRenderer(width: lowered.width).layout(lowered.element)
        #expect(result.diagnostics.allSatisfy { $0.severity == .info })
    }
}
