// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import CompositionMarkup
import CompositionSVG
import CompositionTemplates
import Foundation
import Testing

/// The 87 specimens of the R0 catalogue, each lowered by its profile's template and laid out.
/// One specimen per profile (the advanced tier) is compared with `Golden/Specimens/`.
@Suite struct SpecimenTests {
    static let catalogue: SpecimenCatalog? = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/Catalog/R0/specimens.json")
        guard let data = try? Data(contentsOf: url), let registry = try? ProfileRegistry.bundled() else { return nil }
        return try? SpecimenCatalog(json: data, registry: registry)
    }()

    static let ids: [String] = catalogue?.specimens.map(\.id) ?? []

    @Test func readsTheWholeCatalogue() {
        #expect(Self.catalogue?.specimens.count == 87)
        #expect(Set(Self.catalogue?.specimens.map(\.request.profile) ?? []) == Set(ProfileID.allCases))
    }

    @Test(arguments: ids, ProfileTemplates.Finish.allCases)
    func lowersAndLaysOut(_ id: String, _ finish: ProfileTemplates.Finish) throws {
        let specimen = try #require(Self.catalogue?.specimens.first { $0.id == id })
        let templates = try ProfileTemplates.bundled(finish: finish)
        let lowered = try templates.lower(specimen.request, artwork: AssetTests.samples().bindings)
        #expect(lowered.limitations.isEmpty, "\(id): \(lowered.limitations)")
        var renderer = CompositionRenderer(theme: .light, width: lowered.width)
        renderer.assets = try AssetTests.samples()
        let result = renderer.layout(lowered.element)
        let problems = result.diagnostics.filter { $0.severity == .warning || [.unknownTag, .unknownIcon, .imageNotLoaded].contains($0.code) }
        #expect(problems.isEmpty, "\(id): \(problems)")
        // The markup a template writes is itself valid widget markup that lays out the same.
        let reparsed = try renderer.layout(markup: lowered.markup)
        #expect(SVGWriter().svg(reparsed.scene) == SVGWriter().svg(result.scene), "\(id): markup round trip differs")

        guard specimen.tier == "advanced" else { return }
        renderer.drawsBackground = true
        let svg = SVGWriter().svg(renderer.layout(lowered.element).scene)
        let name = (finish == .plain ? "Specimens/" : "Specimens/Refined/") + id + ".svg"
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden")
        if ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1" {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent("Specimens/Refined"), withIntermediateDirectories: true)
            try svg.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            return
        }
        let expected = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
        #expect(svg == expected, "\(name) differs from its golden file")
    }

    @Test func numberTextIsDeterministic() {
        let en = NumberText(), de = NumberText(locale: "de-DE")
        #expect(en.format(1280, .integer) == "1,280")
        #expect(de.format(2_840_000, .currency, currency: "EUR") == "2.840.000,00\u{00A0}\u{20AC}")
        #expect(en.format(2_840_000, .currency, currency: "EUR") == "\u{20AC}2,840,000.00")
        #expect(en.format(0.96, .percent) == "96%")
        #expect(en.format(2_840_000, .compact) == "2.8M")
        #expect(en.format(-2.5, .decimal) == "\u{2212}2.5")
        #expect(en.format(1280, .scientific) == "1.28E3")
    }
}
