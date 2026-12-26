// SPDX-License-Identifier: Apache-2.0
#if canImport(CoreGraphics) && canImport(CoreText)
import CompositionCore
import CompositionDiagrams
import CompositionPDF
import CompositionSVG
import CoreGraphics
import CoreText
import DiagramKit
import Foundation
import PDFKit
import Testing
@testable import CompositionLayout
@testable import CompositionTemplates

@Suite struct PDFTests {
    @Test func writesOnePageAtTheSceneSize() throws {
        let result = try CompositionRenderer(width: 320).layout(markup: #"<Card><Title value="Invoice"/><Text value="Due in 14 days"/><Badge label="Open" color="info"/></Card>"#)
        let data = try PDFWriter().pdf(result.scene)
        #expect(data.starts(with: Array("%PDF".utf8)))
        let document = try #require(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        #expect(document.numberOfPages == 1)
        let box = try #require(document.page(at: 1)?.getBoxRect(.mediaBox))
        #expect(abs(Double(box.width) - result.scene.size.width) < 0.001)
        #expect(abs(Double(box.height) - result.scene.size.height) < 0.001)
    }

    /// With `.standard` faces the layout measures Adobe's Helvetica widths; CoreText must draw the same advances.
    @Test(arguments: ["Hello world", "Quarterly review · 10:00", "Wraps freely: Supercalifragilistic", "0123456789 %$€"])
    func coreTextMatchesStandardMetrics(_ text: String) {
        let measurer = StandardFontMetrics()
        for font in [FontSpec(size: 16), FontSpec(size: 14, weight: .bold)] {
            let ctFont = CTFontCreateWithName((font.weight.usesBoldFace ? "Helvetica-Bold" : "Helvetica") as CFString, font.size, nil)
            let attributes: [CFString: Any] = [kCTFontAttributeName: ctFont, kCTKernAttributeName: 0 as CFNumber, kCTLigatureAttributeName: 0 as CFNumber]
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!)
            let coreText = CTLineGetTypographicBounds(line, nil, nil, nil)
            let ours = measurer.width(of: text, font: font)
            #expect(abs(coreText - ours) <= max(0.5, ours * 0.005), "\(text) \(font.weight): CoreText \(coreText) vs \(ours)")
        }
    }

    /// The color of a PDF page at a point of the scene, as 8-bit red, green and blue.
    static func colors(_ pdf: Data, size: Size, at points: [Point]) throws -> [[Int]] {
        let page = try #require(CGPDFDocument(CGDataProvider(data: pdf as CFData)!)?.page(at: 1))
        let width = Int(size.width.rounded(.up)), height = Int(size.height.rounded(.up))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.drawPDFPage(page)
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return points.map { p in (0..<3).map { Int(bytes[Int(p.y) * width * 4 + Int(p.x) * 4 + $0]) } }
    }

    /// The alternative texts in the document's structure tree.
    static func alternativeTexts(_ pdf: Data) throws -> [String] {
        let document = try #require(CGPDFDocument(CGDataProvider(data: pdf as CFData)!))
        var root: CGPDFDictionaryRef?, found: [String] = []
        guard let catalog = document.catalog, CGPDFDictionaryGetDictionary(catalog, "StructTreeRoot", &root), let root else { return [] }
        func visit(_ element: CGPDFDictionaryRef, depth: Int) {
            guard depth < 20 else { return }
            var text: CGPDFStringRef?, child: CGPDFDictionaryRef?, children: CGPDFArrayRef?
            if CGPDFDictionaryGetString(element, "Alt", &text), let text, let string = CGPDFStringCopyTextString(text) { found.append(string as String) }
            if CGPDFDictionaryGetDictionary(element, "K", &child), let child { visit(child, depth: depth + 1) }
            if CGPDFDictionaryGetArray(element, "K", &children), let children {
                for index in 0..<CGPDFArrayGetCount(children) {
                    var next: CGPDFDictionaryRef?
                    if CGPDFArrayGetDictionary(children, index, &next), let next { visit(next, depth: depth + 1) }
                }
            }
        }
        visit(root, depth: 0)
        return found
    }

    /// The page of another renderer keeps its place, its size and which way is up.
    @Test func drawsThePageOfAnotherDrawing() throws {
        func half(_ y: Double, _ color: RGBA) -> SceneItem { .path(.roundedRect(Rect(x: 0, y: y, width: 40, height: 20), radius: 0), fill: color, stroke: nil) }
        let red = RGBA(0xFF0000), blue = RGBA(0x0000FF)
        let inner = try PDFWriter().pdf(Scene(size: Size(width: 40, height: 40), items: [half(0, red), half(20, blue)]))
        var renderer = CompositionRenderer(width: 100)
        try renderer.assets.addDrawing("inner", pdf: inner, svg: #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40"/>"#, size: Size(width: 40, height: 40))
        let scene = try renderer.layout(markup: #"<Box padding="10px"><Image src="asset:inner" alt="Two halves"/></Box>"#).scene
        let pdf = try PDFWriter().pdf(scene)
        #expect(try Self.alternativeTexts(pdf) == ["Two halves"])
        let seen = try Self.colors(pdf, size: scene.size, at: [Point(x: 40, y: 20), Point(x: 40, y: 40), Point(x: 5, y: 30)])
        #expect(seen[0][0] > 200 && seen[0][2] < 60 && seen[1][2] > 200 && seen[1][0] < 60 && seen[2] == [255, 255, 255], "\(seen)")
    }

    /// A page of 40 by 20 points, red at its left and blue at its right, with a dictionary entry of your own.
    private static func strip(_ extra: String = "", box: String = "0 0 40 20") -> Data {
        let content = "1 0 0 rg 0 0 20 20 re f 0 0 1 rg 20 0 20 20 re f"
        let objects = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>", "<< /Type /Page /Parent 2 0 R /MediaBox [\(box)] /Contents 4 0 R \(extra) >>",
                       "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream"]
        var out = "%PDF-1.4\n", places: [Int] = []
        for (index, object) in objects.enumerated() { places.append(out.utf8.count); out += "\(index + 1) 0 obj\n\(object)\nendobj\n" }
        let table = out.utf8.count
        out += "xref\n0 5\n0000000000 65535 f \n" + places.map { String(repeating: "0", count: 10 - "\($0)".count) + "\($0) 00000 n \n" }.joined()
        return Data((out + "trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n\(table)\n%%EOF\n").utf8)
    }

    /// A page can be turned, show only a part, or have other proportions than were said. It is always whole, centered and never stretched.
    @Test func aPageStandsAsAReaderShowsIt() throws {
        let size = Size(width: 100, height: 100)
        func seen(_ pdf: Data, at points: [Point]) throws -> [String] {
            var assets = LocalAssets()
            try assets.addDrawing("a", pdf: pdf, svg: #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40"/>"#, size: size)
            guard case .drawing(let drawing)? = assets.contents["a"] else { return [] }
            let page = try PDFWriter().pdf(Scene(size: size, items: [.drawing(drawing, in: Rect(x: 0, y: 0, width: 100, height: 100))]))
            return try Self.colors(page, size: size, at: points).map { $0[0] > 200 && $0[2] < 60 ? "red" : $0[2] > 200 && $0[0] < 60 ? "blue" : $0 == [255, 255, 255] ? "white" : "\($0)" }
        }
        // 100 by 50 points in the middle of the square.
        #expect(try seen(Self.strip(), at: [Point(x: 25, y: 50), Point(x: 75, y: 50), Point(x: 50, y: 10), Point(x: 50, y: 90)]) == ["red", "blue", "white", "white"])
        // Turned to the right, the left end is at the top.
        #expect(try seen(Self.strip("/Rotate 90"), at: [Point(x: 50, y: 25), Point(x: 50, y: 75), Point(x: 10, y: 50), Point(x: 90, y: 50)]) == ["red", "blue", "white", "white"])
        #expect(try seen(Self.strip("/Rotate 180"), at: [Point(x: 25, y: 50), Point(x: 75, y: 50)]) == ["blue", "red"])
        // Only the blue half is visible.
        #expect(try seen(Self.strip("/CropBox [20 0 40 20]"), at: [Point(x: 5, y: 5), Point(x: 95, y: 95)]) == ["blue", "blue"])
    }

    /// Diagrams drawn at the widths that the figure asks for: their text is found in the PDF, as large as it was drawn.
    @Test func aFigureKeepsTheTextOfItsDiagramsAndItsSize() throws {
        let source = #"{"schemaVersion": 1, "figure": {"message": "Zwei Teile", "items": [{"kind": "diagram", "asset": "one", "alt": "Erster"}, {"kind": "diagram", "asset": "two", "alt": "Zweiter"}]}, "frame": {"width": 680, "height": 100, "unit": "pt", "padding": 16}}"#
        let (wire, frame) = try #require(try ProfileTemplates.block("figure", of: CompositionJSON.decode(Data(source.utf8))))
        let widths = try MessageFigure(wire: wire).diagramWidths(in: frame)
        var options = CompositionDiagramOptions(), children: [Data] = []
        for ((id, word), width) in zip([("one", "Straßenbahnhaltestelle"), ("two", "Überprüfungsmaßnahme")], widths) {
            let drawn = try CompositionRenderer(width: width).layout(markup: #"<Card><Text value="\#(word)"/><Divider/><Badge label="42"/></Card>"#)
            #expect(drawn.diagnostics.isEmpty)
            let child = drawn.scene
            children.append(try PDFWriter().pdf(child))
            try options.assets.addDrawing(id, pdf: children.last, svg: SVGWriter().svg(child), size: child.size)
        }
        let artwork = try CompositionDiagramEngine.artwork(for: DiagramRequest(language: .composition, source: source), options: options).get()
        let whole = try #require(PDFDocument(data: artwork.pdf))
        #expect(whole.string?.contains("Zwei Teile") == true)
        for (child, word) in zip(children, ["Straßenbahnhaltestelle", "Überprüfungsmaßnahme"]) {
            func width(_ document: PDFDocument?) throws -> Double {
                let found = try #require(document?.findString(word, withOptions: []).first), page = try #require(found.pages.first)
                return Double(found.bounds(for: page).width)
            }
            let own = try width(PDFDocument(data: child)), shown = try width(whole)
            #expect(own > 50 && abs(own - shown) < 0.5, "\(word): \(own) and \(shown)")
        }
        #expect(try Self.alternativeTexts(artwork.pdf) == ["Erster", "Zweiter"])
        #expect(try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source), options: options).diagnostics.isEmpty)
        if let out = ProcessInfo.processInfo.environment["PREVIEW"] { try artwork.pdf.write(to: URL(fileURLWithPath: out + "/figure-embedded.pdf")) }
    }

    /// Images and graphics are upright, in their place and in their colors, and carry their alternative text.
    @Test func drawsLocalPictures() throws {
        // Two rows of pixels, red above blue.
        var assets = LocalAssets()
        try assets.addImage("rows", png: AssetTests.png(raw: [0, 255, 0, 0, 255, 0, 0, 0, 0, 0, 255, 0, 0, 255]))
        try assets.addGraphic("bars", svg: ##"<svg viewBox="0 0 20 20"><rect width="20" height="10" fill="#00ff00"/><rect y="10" width="20" height="10" fill="#000000"/></svg>"##)
        let result = try AssetTests.draw(#"<Row gap="0px"><Image src="asset:rows" width="80px" height="80px" alt="Red above blue"/><Image src="asset:bars" width="80px" height="80px"/></Row>"#, assets, width: 160)
        let pdf = try PDFWriter().pdf(result.scene)
        let alternatives = try Self.alternativeTexts(pdf)
        #expect(alternatives == ["Red above blue"])
        let colors = try Self.colors(pdf, size: result.scene.size, at: [Point(x: 40, y: 8), Point(x: 40, y: 72), Point(x: 120, y: 20), Point(x: 120, y: 60)])
        for (color, expected) in zip(colors, [[255, 0, 0], [0, 0, 255], [0, 255, 0], [0, 0, 0]]) {
            let difference = zip(color, expected).map { abs($0 - $1) }.max() ?? 255
            #expect(difference <= 24, "\(color) instead of \(expected)")
        }
    }

    static let uiFonts: [FontSpec] = [
        FontSpec(size: 16), FontSpec(size: 14, weight: .medium), FontSpec(size: 14, weight: .semibold),
        FontSpec(size: 14, weight: .bold), FontSpec(size: 15, italic: true), FontSpec(size: 15, weight: .semibold, italic: true),
        FontSpec(size: 15, weight: .bold, italic: true), FontSpec(family: .mono, size: 13),
    ]

    /// The PDF draws the Swift-Fonts files themselves, and their advances match the layout's tables.
    @Test(arguments: ["Hello world", "Quarterly review · 10:00", "Wraps freely: Supercalifragilistic", "0123456789 %$€", "Grüße, naïve café – „Zitat“"])
    func coreTextMatchesUIMetrics(_ text: String) {
        let writer = PDFWriter()
        let measurer = UIFontMetrics()
        for font in Self.uiFonts {
            let ctFont = writer.ctFont(font)
            #expect(CTFontCopyPostScriptName(ctFont) as String == UIFontMetrics.face(font).postScriptName)
            let attributes: [CFString: Any] = [kCTFontAttributeName: ctFont, kCTKernAttributeName: 0 as CFNumber, kCTLigatureAttributeName: 0 as CFNumber]
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!)
            let coreText = CTLineGetTypographicBounds(line, nil, nil, nil)
            let ours = measurer.width(of: text, font: font)
            #expect(abs(coreText - ours) < 0.01, "\(text) \(font): CoreText \(coreText) vs \(ours)")
        }
    }
}
#endif
