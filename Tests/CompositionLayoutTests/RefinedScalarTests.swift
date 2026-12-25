// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionTemplates
import Foundation
import Testing

@Suite struct RefinedScalarTests {
    private func markup(value: String, unit: String, width: Int, _ finish: ProfileTemplates.Finish) throws -> String {
        let json = #"{"schemaVersion": 1, "profile": "composition.scalar-card", "frame": {"width": \#(width), "height": 200, "unit": "pt", "padding": 12}, "parameters": {"locale": "en"}, "input": {"title": "Visits", "value": \#(value), "unit": "\#(unit)"}}"#
        return try ProfileTemplates.bundled(finish: finish).lower(json: Data(json.utf8), bindings: AssetBindings()).markup
    }

    @Test func theNumberIsLargeAndTheUnitQuiet() throws {
        let card = try markup(value: "184200", unit: "visitors", width: 320, .refined)
        #expect(card.contains("4xl"))
        #expect(card.contains("baseline"))
        #expect(try !markup(value: "184200", unit: "visitors", width: 320, .plain).contains("4xl"))
    }

    @Test func aLongNumberGetsSmallerInsteadOfBreaking() throws {
        let card = try markup(value: "1284093771205", unit: "euros", width: 200, .refined)
        #expect(!card.contains("4xl"))
        #expect(!card.contains("baseline"))
    }
}
