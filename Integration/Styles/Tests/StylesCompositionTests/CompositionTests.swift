// SPDX-License-Identifier: Apache-2.0
// Direct-consumer check of Swift-Composition-Graphics on the released Swift-Style-Engine graph
// (issue #12), through public API only (no @testable). The checks are those of ../../../Wave2;
// face hashes and golden files are the same, only the font catalogue commit is newer.
//
// Set STYLES_ARTIFACTS to a folder to write the drawn SVGs, the PDF (Apple) and a JSON record
// of every text run: the face the layout measured, the bytes the PDF writer loads and the
// face Swift-Typography's FaceResolver chooses for the same family, weight and slope.
import CompositionDiagrams
import CompositionLayout
import struct CompositionLayout.SceneText // DiagramKit 0.4 has one too.
import CompositionSVG
import CompositionTokens
import Crypto
import DesignTokens
import DiagramKit
import Fonts
import Foundation
import Testing
import Typography
#if canImport(CoreText)
import CompositionPDF
import CoreText
#endif

let sourceSansRegular = "08df266400933d3178d081a45f94a08814c3e55b4b7dd2e0ff69cb1329f13ab6"
let sourceSansItalic = "430b9f0eb1170be0981706d14b6cf87122efba9d86c373bbdf69daf276421462"
let cascadiaRegular = "7498d9174e5d41203ed3025415ee5a19069f4bb87b06828596991e4c8ced67d1"
/// `catalogSource.commit` in catalog-projection.json of Swift-Fonts 0.3.1. The earlier
/// qualification (../../../Wave2) saw 6d96a3b4, the projection of Swift-Fonts 4173189.
let selectedCatalogCommit = "2631dc216c8e21182fac8f427bc725b940acaa2a"

let repository = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
/// The widget of the check: regular, semibold, bold and italic sans text and one code span.
let widgetName = "03-export-steps"
let widgetSource: String = {
    let url = repository.appendingPathComponent("Tests/CompositionLayoutTests/Widgets/\(widgetName).widget")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}()
let themeFile = repository.appendingPathComponent("Themes/widget.resolver.json")

func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

func texts(_ items: [SceneItem]) -> [SceneText] {
    items.flatMap { item -> [SceneText] in
        switch item {
        case .text(let text): [text]
        case .group(let children, _, _), .labeled(let children, _): texts(children)
        case .path, .shaded, .filled, .image, .drawing: []
        }
    }
}

func artifact(_ name: String, _ data: Data) throws {
    guard let folder = ProcessInfo.processInfo.environment["STYLES_ARTIFACTS"] else { return }
    let url = URL(fileURLWithPath: folder)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try data.write(to: url.appendingPathComponent(name))
}

/// The Swift-Fonts family, weight and slope of a face the layout measures, by PostScript name.
func fontsFace(_ postScriptName: String) -> (family: String, weight: Int, slope: FontSlope) {
    switch postScriptName {
    case "SourceSans3-Regular": ("source-sans-3", 400, .upright)
    case "SourceSans3-It": ("source-sans-3", 400, .italic)
    case "SourceSans3-Medium": ("source-sans-3", 500, .upright)
    case "SourceSans3-Semibold": ("source-sans-3", 600, .upright)
    case "SourceSans3-SemiboldIt": ("source-sans-3", 600, .italic)
    case "SourceSans3-Bold": ("source-sans-3", 700, .upright)
    case "SourceSans3-BoldIt": ("source-sans-3", 700, .italic)
    default: ("cascadia-mono", 400, .upright)
    }
}

@Suite struct StylesCompositionTests {
    // MARK: Graph

    @Test func oneFontsProjection() throws {
        let catalog = try FontCatalog.bundled()
        #expect(catalog.catalogRevision == "R1-VENDOR-R0" && catalog.catalogCommit == selectedCatalogCommit)
        #expect(try FaceResolver.bundled().projection.catalogCommit == selectedCatalogCommit)
        #expect(!widgetSource.isEmpty)
    }

    // MARK: Tokens (checklist 2)

    @Test(arguments: Appearance.allCases)
    func shippedResolverRoundTrips(_ appearance: Appearance) throws {
        #expect(try Data(contentsOf: themeFile) == WidgetThemeTokens.builtInResolverJSON())
        let resolver = try DTCGResolver(data: Data(contentsOf: themeFile))
        #expect(resolver.modifiers[WidgetThemeTokens.appearanceModifier] == ["dark", "light"])
        let theme = try WidgetThemeTokens.theme(resolver: resolver, appearance: appearance)
        #expect(theme == WidgetTheme.standard(appearance))
        #expect(theme.fontFamily == "Source Sans 3" && theme.monoFamily == "Cascadia Mono")
    }

    /// An explicit override in both appearances; every omitted path keeps the built-in value.
    @Test(arguments: Appearance.allCases)
    func explicitOverrideAndOmittedPaths(_ appearance: Appearance) throws {
        let json = #"""
        {
          "resolutionOrder": [{ "$ref": "#/modifiers/appearance" }],
          "modifiers": { "appearance": { "default": "light", "contexts": {
            "light": [{ "widget": {
              "status": { "info": { "$type": "color", "$value": { "colorSpace": "srgb", "components": [0, 0.5, 0.5], "alpha": 1 } } },
              "font": { "mono": { "$type": "fontFamily", "$value": "JetBrains Mono" } } } }],
            "dark": [{ "widget": {
              "status": { "info": { "$type": "color", "$value": { "colorSpace": "srgb", "components": [0, 0.25, 0.25], "alpha": 1 } } },
              "font": { "mono": { "$type": "fontFamily", "$value": "JetBrains Mono" } } } }]
          } } }
        }
        """#
        let resolver = try DTCGResolver(data: Data(json.utf8))
        let theme = try WidgetThemeTokens.theme(resolver: resolver, appearance: appearance)
        var expected = WidgetTheme.standard(appearance)
        expected.info = appearance == .light ? RGBA(red: 0, green: 0.5, blue: 0.5) : RGBA(red: 0, green: 0.25, blue: 0.25)
        expected.monoFamily = "JetBrains Mono"
        #expect(theme == expected)
        #expect(theme.fontFamily == "Source Sans 3", "omitted widget.font.sans keeps the built-in family")
    }

    /// The widget profile reads only `widget.*`: the document roles of the DesignTokens
    /// typography candidate (font.body, font.code, component.*.typography) leave it untouched, and the
    /// widget resolver declares none of them.
    @Test(arguments: Appearance.allCases)
    func widgetProfileIsIndependentOfDocumentRoles(_ appearance: Appearance) throws {
        let documentTheme = try DTCGResolver.typographyCandidate().resolve()
        #expect(WidgetThemeTokens.theme(from: documentTheme, appearance: appearance) == WidgetTheme.standard(appearance))
        let widgetTokens = try DTCGResolver(data: Data(contentsOf: themeFile)).resolve(context: ["appearance": appearance.rawValue])
        for role in ["font.body", "font.emphasis", "font.code", "component.axisLabel.typography",
                     "component.codeLabel.typography", "component.dayLabel.typography"] {
            #expect(widgetTokens[TokenPath(role)] == nil, "\(role) is not part of the widget profile")
        }
        // The document roles still resolve to the exact faces on the same graph.
        let resolved = try documentTheme.resolveTypography(bindings: FontBindings.candidate(), resolver: FaceResolver.bundled())
        let byRole = Dictionary(uniqueKeysWithValues: resolved.map { ($0.role.description, $0) })
        #expect(byRole["font.body"]?.face.sha256 == sourceSansRegular)
        #expect(byRole["font.emphasis"]?.face.sha256 == sourceSansItalic)
        #expect(byRole["font.code"]?.face.sha256 == cascadiaRegular)
        #expect(byRole["font.body"]?.sizePoints == 12)
    }

    /// The family tokens are labels: the layout, the SVG writer and the PDF writer draw the
    /// bundled faces whatever `widget.font.sans` / `widget.font.mono` say. The label is a display
    /// name, not a Swift-Fonts family ID or selector.
    @Test func familyTokensDoNotSelectTheDrawnFace() throws {
        var relabelled = WidgetTheme.light
        relabelled.fontFamily = "Comic Neue"
        relabelled.monoFamily = "JetBrains Mono"
        let a = try CompositionRenderer(theme: .light).layout(markup: widgetSource).scene
        let b = try CompositionRenderer(theme: relabelled).layout(markup: widgetSource).scene
        #expect(a == b)
        #expect(SVGWriter().svg(a) == SVGWriter().svg(b))
        let resolver = try FaceResolver.bundled()
        #expect(throws: (any Error).self) { try resolver.resolve(FaceRequest(.familyID(WidgetTheme.light.fontFamily), size: 12)) }
        #expect(throws: (any Error).self) { try resolver.resolve(FaceRequest(.familyID(WidgetTheme.light.monoFamily), size: 12)) }
    }

    // MARK: Widget (checklists 1 and 3)

    /// Byte-for-byte the repository's golden SVGs: no geometry change on the released graph.
    @Test(arguments: Appearance.allCases)
    func widgetMatchesGolden(_ appearance: Appearance) throws {
        let renderer = CompositionRenderer(theme: .standard(appearance), width: 480, drawsBackground: true)
        let svg = SVGWriter().svg(try renderer.layout(markup: widgetSource).scene)
        let golden = try String(contentsOf: repository.appendingPathComponent(
            "Tests/CompositionLayoutTests/Golden/\(widgetName)-\(appearance.rawValue).svg"), encoding: .utf8)
        #expect(svg == golden)
        try artifact("direct-\(widgetName)-\(appearance.rawValue).svg", Data(svg.utf8))
    }

    /// The direct renderer and the DiagramKit adapter give the same scene and SVG bytes.
    @Test(arguments: Appearance.allCases)
    func directRendererAndDiagramAdapterAgree(_ appearance: Appearance) throws {
        let direct = try CompositionRenderer(theme: .standard(appearance), width: 480).layout(markup: widgetSource)
        let request = DiagramRequest(language: .widget, source: widgetSource,
                                     appearance: appearance == .dark ? .dark : .light)
        let drawing = try CompositionDiagramEngine.drawing(for: request)
        #expect(drawing.scene == direct.scene)
        #expect(drawing.svg == SVGWriter().svg(direct.scene))
        #expect(drawing.diagnostics.isEmpty)
        let svg = drawing.svg
        #expect(svg.contains("font-family=\"&#39;Source Sans 3&#39;, &#39;Source Sans Pro&#39;, sans-serif\""))
        #expect(svg.contains("font-family=\"&#39;Cascadia Mono&#39;, &#39;Cascadia Code&#39;, monospace\""))
        #expect(!svg.contains("@font-face") && !svg.contains("data:"), "the SVG names families; it embeds no face")
        try artifact("adapter-\(widgetName)-\(appearance.rawValue).svg", Data(svg.utf8))
        #if canImport(CoreText)
        let artwork = try CompositionDiagramEngine.artwork(for: request).get()
        #expect(artwork.pdf.starts(with: Data("%PDF".utf8)))
        try artifact("adapter-\(widgetName)-\(appearance.rawValue).pdf", artwork.pdf)
        #else
        // Without CoreGraphics the adapter refuses PDF output by design.
        guard case .failure(.engine) = CompositionDiagramEngine.artwork(for: request) else {
            Issue.record("expected the engine error without CoreGraphics"); return
        }
        #endif
    }

    /// Every text run: the face the layout measured (UIFontMetrics), the digest of that file in
    /// the resolved Swift-Fonts, the FaceResolver face for the same family, weight and slope,
    /// per-scalar advances from the resolver against the layout's table, and the run width.
    @Test func everyTextRunIsMeasuredInTheResolvedFace() throws {
        let scene = try CompositionRenderer(theme: .light, width: 480).layout(markup: widgetSource).scene
        let runs = texts(scene.items)
        #expect(Set(runs.map(\.font.family)) == [.sans, .mono])
        let resolver = try FaceResolver.bundled()
        let metrics = UIFontMetrics()
        var records: [[String: String]] = []
        for run in runs {
            let face = UIFontMetrics.face(run.font)
            let mapped = fontsFace(face.postScriptName)
            let requestedWeight = run.font.family == .mono ? 400 : run.font.weight.rawValue
            let substituted = mapped.weight != (run.font.family == .mono ? 400 : run.font.weight.rawValue)
                || (mapped.slope == .italic) != run.font.italic
            // The bytes the layout tables were built from and the PDF writer loads (Swift-Fonts FontLibrary).
            let family = try #require(try FontLibrary.family(id: mapped.family))
            let file = try #require(family.files.first { URL(fileURLWithPath: $0).lastPathComponent == face.postScriptName + ".otf" })
            let loaded = sha256(try Data(contentsOf: FontLibrary.url(of: file)))
            // Typography's choice for the same family, weight and slope.
            let unitRequest = try FaceRequest(.familyID(mapped.family), weight: mapped.weight, slope: mapped.slope,
                                              size: face.unitsPerEm, unit: .point)
            let resolved = try resolver.resolve(unitRequest)
            #expect(resolved.sha256 == loaded, "\(face.postScriptName): FaceResolver and the loaded file agree")
            #expect(resolved.postScriptName == face.postScriptName && resolved.faceIndex == 0)
            #expect(Double(resolved.unitsPerEm) == face.unitsPerEm)
            // Per-scalar advances at size = units per em: the resolver's shaped advance in font
            // units against the layout's generated table, with no kerning involved.
            var maxDelta = 0.0
            for scalar in Set(run.text.unicodeScalars) {
                let single = String(scalar)
                let shaped = try resolver.measure(single, script: .latin, with: unitRequest)
                let table = metrics.width(of: single, font: FontSpec(family: run.font.family, size: face.unitsPerEm,
                                                                     weight: run.font.weight, italic: run.font.italic))
                maxDelta = max(maxDelta, abs(shaped.width - table))
            }
            #expect(maxDelta < 1e-6, "\(face.postScriptName): every advance of \(run.text.debugDescription) matches")
            // Whole run at its size, shaped by the backend (kerning on by default).
            let shaped = try resolver.measure(run.text, script: .latin, with: FaceRequest(
                .familyID(mapped.family), weight: mapped.weight, slope: mapped.slope, size: run.font.size, unit: .point))
            #expect(abs(metrics.width(of: run.text, font: run.font) - run.width) < 1e-9)
            records.append([
                "text": run.text, "family": run.font.family == .mono ? "mono" : "sans",
                "requestedWeight": String(requestedWeight), "italic": String(run.font.italic),
                "sizePoints": String(run.font.size), "layoutFace": face.postScriptName,
                "loadedFile": file, "loadedSHA256": loaded,
                "faceResolver": "\(resolved.faceID) \(resolved.sha256) index \(resolved.faceIndex)",
                "layoutFaceStatus": substituted ? "substituted" : "exact",
                "maxAdvanceDeltaUnits": String(maxDelta),
                "layoutWidth": String(run.width), "shapedWidth": String(shaped.width), "shapingBackend": shaped.backend.rawValue,
                "svgFaceStatus": "unverified (CSS family stack, no embedded face)",
                "pdfFaceStatus": pdfStatus(run.font, expected: loaded),
            ])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try artifact("text-runs.json", encoder.encode(records))
    }

    func pdfStatus(_ font: FontSpec, expected: String) -> String {
        #if canImport(CoreText)
        let ctFont = PDFWriter().ctFont(font)
        guard let url = CTFontCopyAttribute(ctFont, kCTFontURLAttribute) as? URL,
              let data = try? Data(contentsOf: url) else { return "unverified (no font URL)" }
        let name = CTFontCopyPostScriptName(ctFont) as String
        let status = sha256(data) == expected && name == UIFontMetrics.face(font).postScriptName ? "exact" : "substituted"
        #expect(status == "exact", "the PDF draws \(name) from \(url.lastPathComponent)")
        return "\(status) (\(name), \(sha256(data)))"
        #else
        return "unsupported (CompositionPDF needs CoreGraphics and CoreText)"
        #endif
    }
}
