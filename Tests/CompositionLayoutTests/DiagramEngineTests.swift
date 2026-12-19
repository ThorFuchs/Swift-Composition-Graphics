// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import CompositionLayout
import DiagramKit
import Foundation
import Testing

/// The Swift-DiagramKit adapter: both languages, errors with positions, options and the registry.
@Suite struct DiagramEngineTests {
    static let card = #"<Card size="sm"><Title value="Quarterly review" size="sm"/><Badge label="Confirmed" color="success"/></Card>"#
    static let scalar = #"{"schemaVersion":1,"profile":"composition.scalar-card","input":{"title":"Employees","value":1280},"parameters":{"numberFormat":"integer"},"frame":{"width":320,"height":200,"unit":"pt","padding":12}}"#

    @Test func widgetMarkupDraws() throws {
        let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: Self.card))
        #expect(drawing.svg.contains("Quarterly review"))
        #expect(drawing.scene.size.width <= 360)
        #expect(drawing.diagnostics.isEmpty)
    }

    @Test func chartSizeSetsTheWidth() throws {
        let narrow = try CompositionDiagramEngine.drawing(for: DiagramRequest(
            language: .widget, source: #"<Box><Text value="Some text that wraps when the width is small."/></Box>"#,
            chartSize: DiagramSize(width: 120, height: 0)))
        #expect(narrow.scene.size.width <= 120)
    }

    @Test func compositionRequestDraws() throws {
        let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: Self.scalar))
        #expect(drawing.svg.contains("1,280"))
        #expect(drawing.scene.size.width == 320)
        #expect(drawing.markup?.contains("Employees") == true)
    }

    @Test func darkAppearanceUsesTheDarkTheme() throws {
        let light = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: Self.card))
        let dark = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: Self.card, appearance: .dark))
        #expect(light.svg != dark.svg)
    }

    @Test func idPrefixNamesTheClipIDs() throws {
        let source = #"<Card><Image src="x"/></Card>"#
        let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: source, idPrefix: "w1"))
        if drawing.svg.contains("clipPath") { #expect(drawing.svg.contains("id=\"w1-")) }
        #expect(throws: DiagramError.self) {
            try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: source, idPrefix: "1 bad"))
        }
    }

    @Test func markupErrorsCarryTheirPosition() {
        do {
            _ = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .widget, source: "<Card>\n  <Text value=\"ä\"/>\n</Box>"))
            Issue.record("expected a parse error")
        } catch {
            guard case .parse(let diagnostic) = error else { Issue.record("expected a parse error, got \(error)"); return }
            #expect(diagnostic.line == 3)
            #expect(diagnostic.column == 1)
            #expect(diagnostic.utf16Offset == 27)
        }
    }

    @Test func requestErrorsNameTheirStage() {
        do {
            _ = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: #"{"schemaVersion":1,"profile":"composition.nope"}"#))
            Issue.record("expected a parse error")
        } catch {
            guard case .parse(let diagnostic) = error else { Issue.record("expected a parse error, got \(error)"); return }
            #expect(diagnostic.message.hasPrefix("schema"))
        }
    }

    @MainActor @Test func descriptorsRegisterWithoutConflicts() throws {
        let registrations = CompositionDiagramEngine.registrations
        #expect(registrations.map(\.descriptor.language) == [.widget, .composition])
        _ = try DiagramRegistry(registrations)
    }

    #if canImport(CoreGraphics) && canImport(CoreText)
    @MainActor @Test func registryRendersArtwork() async throws {
        let registry = try DiagramRegistry(CompositionDiagramEngine.registrations)
        let artwork = try await registry.render(DiagramRequest(language: .composition, source: Self.scalar))
        #expect(artwork.width == 320)
        #expect(artwork.pdf.starts(with: Data("%PDF".utf8)))
        #expect(artwork.engineVersion == CompositionDiagramEngine.engineVersion)
    }
    #endif
}
