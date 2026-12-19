// SPDX-License-Identifier: Apache-2.0
#if canImport(CoreGraphics) && canImport(CoreText)
import CompositionLayout
import CompositionPDF
import CoreGraphics
import CoreText
import Foundation
import Testing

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
