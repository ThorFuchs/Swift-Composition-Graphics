// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import CompositionTemplates
import CompositionCore
import DiagramKit
import Foundation
import Testing
@testable import CompositionLayout

/// The files of other renderers: what is refused, and what happens to the other parts of a figure then.
@Suite struct DrawingFileTests {
    private static let size = Size(width: 40, height: 20)
    private static func svg(_ inside: String, _ attributes: String = #"viewBox="0 0 40 20""#) -> String { #"<svg xmlns="http://www.w3.org/2000/svg" \#(attributes)>\#(inside)</svg>"# }
    private func failure(svg: String) -> LocalAssets.Failure? {
        var assets = LocalAssets()
        do { try assets.addDrawing("a", svg: svg, png: AssetTests.png(), size: Self.size); return nil } catch { #expect(assets.isEmpty); return error as? LocalAssets.Failure }
    }
    private func failure(pdf: Data) -> LocalAssets.Failure? {
        var assets = LocalAssets()
        do { try assets.addDrawing("a", pdf: pdf, png: AssetTests.png(), size: Self.size); return nil } catch { #expect(assets.isEmpty); return error as? LocalAssets.Failure }
    }

    @Test(arguments: [
        svg("<text>Maß &amp; Größe &#176; 東京</text>"), svg("", #"width="40" height="20""#), svg(#"<a href="https://example.com/"><rect width="1" height="1"/></a>"#),
        svg(##"<defs><clipPath id="c"><rect width="9" height="9"/></clipPath></defs><g clip-path="url(#c)" style="fill:url('#c')"/><use href="#c"/>"##),
        svg(#"<image href="data:image/png;base64,AAAA" width="1" height="1"/>"#), svg("<style><![CDATA[ text > tspan { fill: red } ]]></style>"),
        #"<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd"><!-- A > B -->"# + "\n" + svg("") + "\n",
        ##"<s:svg xmlns:s="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox='0 0 1 1'><s:use xlink:href="#a"/></s:svg>"##,
    ]) func aCompleteDrawingIsTaken(_ svg: String) {
        #expect(failure(svg: svg) == nil)
    }

    @Test(arguments: [
        svg("<script>x()</script>"), svg("<script/>"), svg(#"<rect onclick="x()"/>"#), svg(#"<a href=" JavaScript:x()"/>"#), svg("", #"viewBox="0 0 1 1" onload="x()""#),
        #"<!DOCTYPE svg [<!ENTITY a "b">]>"# + svg(""),
    ]) func whatRunsIsRefused(_ svg: String) {
        guard case .unsupported? = failure(svg: svg) else { Issue.record("\(svg): \(String(describing: failure(svg: svg)))"); return }
    }

    @Test(arguments: [
        svg(#"<image href="https://example.com/a.png"/>"#), svg(#"<image href="a.png"/>"#), svg(##"<use href="other.svg#a"/>"##), svg("<style>@import 'a.css';</style>"),
        svg("<style>@font-face { font-family: A; src: url( 'https://example.com/a.woff2' ) }</style>"), svg(#"<rect fill="url(other.svg)"/>"#), svg(#"<rect style="fill:url(&quot;a.svg&quot;)"/>"#),
        #"<?xml-stylesheet href="a.css"?>"# + svg(""),
    ]) func whatIsLoadedIsRefused(_ svg: String) {
        guard case .externalReference? = failure(svg: svg) else { Issue.record("\(svg): \(String(describing: failure(svg: svg)))"); return }
    }

    @Test(arguments: [
        "", "<svg", "no", svg("<g>"), svg("</g>"), svg("<g></h>"), svg("<br>"), svg("a&nbsp;b"), svg("a & b"), svg("<g a=b/>"), svg(#"<g a="1" a="2"/>"#), svg("<g hidden/>"), svg(##"<use xlink:href="#a"/>"##),
        "<svg viewBox='0 0 1 1'/>", svg("", ""), svg("", #"width="40""#), svg("") + svg(""), svg("") + "more", String(svg("<text>Cut off here</text>").dropLast(20)), svg("<!-- open"), "<html/>",
    ]) func aDamagedSVGIsRefused(_ svg: String) {
        guard case .corrupt? = failure(svg: svg) else { Issue.record("\(svg): \(String(describing: failure(svg: svg)))"); return }
    }

    @Test func aDamagedPDFIsRefused() {
        let whole = MiniPDF.page(width: 40, height: 20)
        #expect(failure(pdf: whole) == nil)
        #expect(failure(pdf: whole.dropLast(30)) == .corrupt("the PDF has no end"))
        #expect(failure(pdf: Data("<html>%%EOF".utf8)) == .corrupt("the PDF has no header"))
        #if canImport(CoreGraphics)
        #expect(failure(pdf: Data("%PDF-1.7\nnothing\n%%EOF".utf8)) != nil)
        #expect(failure(pdf: MiniPDF.page(width: 40, height: 20, pages: 2)) == .unsupported("the PDF has 2 pages, not one"))
        #endif
    }

    private func figure(_ ids: String...) -> String {
        let items = ids.map { #"{"kind": "diagram", "asset": "\#($0)", "alt": "Shows \#($0)"}"# }.joined(separator: ", ")
        return #"{"schemaVersion": 1, "figure": {"message": "Message", "items": [\#(items)]}, "frame": {"width": 680, "height": 100, "unit": "pt"}}"#
    }

    /// One drawing that fails leaves a frame with its alternative text and a note that names it. The others are drawn.
    @Test func aFailedDrawingDoesNotTakeTheOthersWithIt() throws {
        var options = CompositionDiagramOptions()
        try options.assets.addDrawing("good", svg: Self.svg("<text>Words</text>"), png: AssetTests.png(), size: Size(width: 330, height: 165))
        #expect(throws: LocalAssets.Failure.self) { try options.assets.addDrawing("bad", svg: Self.svg("<g>"), png: AssetTests.png(), size: Size(width: 330, height: 165)) }
        #expect(options.assets.ids == ["good"])
        let result = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: figure("good", "bad")), options: options)
        #expect(result.limitations == [.assetPlaceholder] && result.templateNotes.first?.contains("asset bad") == true)
        #expect(result.svg.contains("data:image/svg+xml;base64,") && result.svg.contains("Shows bad"))
        // The ID is free again for a second try.
        try options.assets.addDrawing("bad", svg: Self.svg(""), png: AssetTests.png(), size: Size(width: 330, height: 165))
        #expect(try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: figure("good", "bad")), options: options).limitations.isEmpty)
    }

    @Test func aDrawingThatBecomesTooSmallToReadIsNoted() throws {
        for (width, shown) in [(330.0, true), (340, true), (1200, false)] {
            var options = CompositionDiagramOptions()
            try options.assets.addDrawing("a", svg: Self.svg(""), png: AssetTests.png(), size: Size(width: width, height: width / 2))
            let notes = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: figure("a", "a")), options: options).diagnostics
            #expect(notes.isEmpty == shown && notes.allSatisfy { $0.code == .reduced && $0.message.contains("28 %") }, "\(width): \(notes)")
        }
    }
}

/// A PDF with empty pages, with the right places in its table of contents.
enum MiniPDF {
    static func page(width: Int, height: Int, extra: String = "", pages: Int = 1) -> Data {
        let page = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(width) \(height)] \(extra) >>"
        let objects = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [\((0..<pages).map { "\($0 + 3) 0 R" }.joined(separator: " "))] /Count \(pages) >>"] + Array(repeating: page, count: pages)
        var out = "%PDF-1.4\n", places: [Int] = []
        for (index, object) in objects.enumerated() { places.append(out.utf8.count); out += "\(index + 1) 0 obj\n\(object)\nendobj\n" }
        let table = out.utf8.count
        out += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        for place in places { out += String(repeating: "0", count: 10 - "\(place)".count) + "\(place) 00000 n \n" }
        return Data((out + "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(table)\n%%EOF\n").utf8)
    }
}
