// SPDX-License-Identifier: Apache-2.0
// Which faces are drawn, by file digest, and what a changed semantic selector does to them.
import CompositionDiagrams
import CompositionLayout
import CompositionTokens
import DesignTokens
import DiagramKit
import FontPackSans
import Fonts
import Foundation
import Testing
import Typography
#if canImport(CoreGraphics)
import CompositionPDF
import CoreGraphics
#endif

/// The faces the check widget draws, by the SHA-256 the Wave 2 qualification recorded.
let drawnFaces = [
    "SourceSans3-Regular": sourceSansRegular,
    "SourceSans3-Medium": "02607dc31274d1589a996b8a78e71f256f56d1633a797fe8103dbd8fa9893db6",
    "SourceSans3-Semibold": "36f1cd2c344aa3109e64429bce41a41e4b2b923beb2db19b8dbf9bb56f05a4f9",
    "SourceSans3-Bold": "7776ddb9f3eb58683e59f28d558d8896b768c2d0c80799fb3f1c56c54dfd98c9",
    "SourceSans3-It": sourceSansItalic,
    "CascadiaMono-Regular": cascadiaRegular,
]

@Suite struct FaceIdentityTests {
    /// Regular, medium, semibold, bold, italic and mono runs, in the same places in light and dark.
    @Test func bothAppearancesDrawTheRecordedFaces() throws {
        let runs = try Appearance.allCases.map {
            texts(try CompositionRenderer(theme: .standard($0), width: 480).layout(markup: widgetSource).scene.items)
        }
        for appearance in runs {
            #expect(Set(appearance.map { UIFontMetrics.face($0.font).postScriptName }) == Set(drawnFaces.keys))
        }
        #expect(runs[0].map(\.text) == runs[1].map(\.text) && runs[0].map(\.font) == runs[1].map(\.font))
        #expect(runs[0].map(\.origin) == runs[1].map(\.origin) && runs[0].map(\.width) == runs[1].map(\.width))
        for id in ["source-sans-3", "cascadia-mono"] {
            for file in try #require(try FontLibrary.family(id: id)).files {
                let name = URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
                guard let expected = drawnFaces[name] else { continue }
                #expect(sha256(try Data(contentsOf: FontLibrary.url(of: file))) == expected, "\(name)")
            }
        }
    }

    /// Swift-Fonts 0.3.1 maps the selector `sans.rounded` to Comfortaa; it was Quicksand. A saved
    /// choice of the family Quicksand stays its own identity: it fails, it does not become Comfortaa.
    @Test func roundedSelectorMovedWithoutReplacingAnExplicitFamily() throws {
        _ = FontPackSans.bundle   // Comfortaa is in the opt-in Sans pack
        let resolver = try FaceResolver.bundled()
        let rounded = try resolver.resolve(FaceRequest(.selector("sans.rounded"), size: 12))
        #expect(rounded.familyID == "comfortaa" && rounded.postScriptName == "Comfortaa-Regular")
        #expect(rounded.sha256 == "0fc3f45dc48b614db9c39181502544b37217ecbf8bee2fb35886992bc96c5bd3")
        #expect(try resolver.resolve(FaceRequest(.familyID("comfortaa"), size: 12)).sha256 == rounded.sha256)
        #expect(throws: FaceSelectionError.unknown(.familyID("quicksand"))) {
            try resolver.resolve(FaceRequest(.familyID("quicksand"), size: 12))
        }
        // The faces of the widget profile are bound by family and do not move with the selector.
        for (family, expected) in [("source-sans-3", sourceSansRegular), ("cascadia-mono", cascadiaRegular)] {
            #expect(try resolver.resolve(FaceRequest(.familyID(family), size: 12)).sha256 == expected)
        }
    }

    /// A family label in the theme changes neither the drawn face nor the label itself.
    @Test(arguments: ["Quicksand", "Comfortaa"])
    func familyLabelsAreKeptAsWritten(_ family: String) throws {
        var tokens: Theme = try DTCGResolver(data: WidgetThemeTokens.builtInResolverJSON()).resolve()
        tokens.values["widget.font.sans"] = .fontFamily(family)
        let theme = WidgetThemeTokens.theme(from: tokens, appearance: .light)
        #expect(theme.fontFamily == family)
        let scene = try CompositionRenderer(theme: theme, width: 480).layout(markup: widgetSource).scene
        #expect(scene == (try CompositionRenderer(theme: .light, width: 480).layout(markup: widgetSource).scene))
    }

    #if canImport(CoreGraphics)
    /// The PDF embeds exactly the faces of its text runs, read back from the written file.
    @Test(arguments: Appearance.allCases)
    func pdfEmbedsTheDrawnFaces(_ appearance: Appearance) throws {
        let request = DiagramRequest(language: .widget, source: widgetSource,
                                     appearance: appearance == .dark ? .dark : .light)
        let adapter = try CompositionDiagramEngine.artwork(for: request).get().pdf
        let direct = try PDFWriter().pdf(CompositionRenderer(theme: .standard(appearance), width: 480)
            .layout(markup: widgetSource).scene)
        for pdf in [adapter, direct] {
            let fonts = try embeddedFonts(pdf)
            let names = Set(fonts.map { $0.name })
            let missing = fonts.filter { !$0.embedded }.map { $0.name }
            #expect(names == Set(drawnFaces.keys))
            #expect(missing.isEmpty)
        }
    }

    /// The base font name (without the subset prefix) of every font of page 1, and whether the
    /// file holds its font program.
    func embeddedFonts(_ pdf: Data) throws -> [(name: String, embedded: Bool)] {
        let document = try #require(CGDataProvider(data: pdf as CFData).flatMap { CGPDFDocument($0) })
        #expect(document.numberOfPages == 1)
        let page = try #require(document.page(at: 1)?.dictionary)
        let resources = try #require(dictionary(page, "Resources"))
        let fonts = try #require(dictionary(resources, "Font"))
        var found: [(name: String, embedded: Bool)] = []
        CGPDFDictionaryApplyBlock(fonts, { _, object, _ in
            var value: CGPDFDictionaryRef?
            guard CGPDFObjectGetValue(object, .dictionary, &value), let font = value else { return true }
            var name: UnsafePointer<CChar>?
            guard CGPDFDictionaryGetName(font, "BaseFont", &name), let name else { return true }
            // A composite font keeps its descriptor in its one descendant.
            var holder = font
            var descendants: CGPDFArrayRef?
            if CGPDFDictionaryGetArray(font, "DescendantFonts", &descendants), let descendants {
                var descendant: CGPDFDictionaryRef?
                if CGPDFArrayGetDictionary(descendants, 0, &descendant), let descendant { holder = descendant }
            }
            let descriptor = self.dictionary(holder, "FontDescriptor")
            let embedded = ["FontFile", "FontFile2", "FontFile3"].contains { key in
                var stream: CGPDFStreamRef?
                return descriptor.map { CGPDFDictionaryGetStream($0, key, &stream) } ?? false
            }
            let base = String(cString: name)
            found.append((base.split(separator: "+").last.map(String.init) ?? base, embedded))
            return true
        }, nil)
        return found
    }

    func dictionary(_ parent: CGPDFDictionaryRef, _ key: String) -> CGPDFDictionaryRef? {
        var value: CGPDFDictionaryRef?
        return CGPDFDictionaryGetDictionary(parent, key, &value) ? value : nil
    }
    #endif
}
