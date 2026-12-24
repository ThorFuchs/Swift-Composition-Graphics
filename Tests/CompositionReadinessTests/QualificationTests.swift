// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
@testable import CompositionReadiness
import CompositionTokens
import DiagramKit
import Foundation
import Testing
#if canImport(PDFKit)
import CompositionPDF
import PDFKit
#endif

/// The 87 originals, judged by what is in their drawings.
@Suite struct QualificationTests {
    static let shared = Result { try Qualification(InventoryTests.shared.get(), assets: InventoryTests.assets()) }

    /// The checked-in digests were written on Linux. Passing on another platform means the same SVG bytes there.
    @Test func everyPlatformDrawsTheSameSVG() throws {
        let qualification = try Self.shared.get()
        #expect(try qualification.json() == InventoryTests.data("Reports/R0/qualification.json"), "run Tools/update_examples.sh")
        #expect(qualification.entries.count == 87 && Set(qualification.entries.map(\.request)).count == 87)
    }

    @Test func everyOriginalIsCompleteAndReadable() throws {
        for entry in try Self.shared.get().entries {
            for drawing in entry.drawings {
                #expect(drawing.absent.isEmpty, "\(entry.id) \(drawing.appearance): \(drawing.absent)")
                #expect(drawing.findings.isEmpty, "\(entry.id) \(drawing.appearance): \(drawing.findings)")
                #expect(drawing.passes && drawing.authored > 0, "\(entry.id) \(drawing.appearance): \(drawing.diagnostics)")
            }
            #expect(Set(entry.drawings.map(\.digest)).count == 2, "\(entry.id): light and dark are the same")
        }
    }

    /// The rounded theme has other widths and colors; everything still has to be there, fit and be readable.
    @Test func everyOriginalIsCompleteAndReadableInTheRoundedTheme() throws {
        let options = CompositionDiagramOptions(lightTheme: try WidgetThemeTokens.rounded(.light), darkTheme: try WidgetThemeTokens.rounded(.dark))
        let rounded = try Qualification(InventoryTests.shared.get(), assets: InventoryTests.assets(), options: options)
        #expect(rounded.entries.count == 87)
        for entry in rounded.entries {
            for drawing in entry.drawings {
                #expect(drawing.passes, "\(entry.id) \(drawing.appearance): \(drawing.absent) \(drawing.findings) \(drawing.diagnostics)")
            }
        }
    }

    /// The check itself: it finds a text, a value and a series that are not there.
    @Test func missingContentIsFound() throws {
        let request = try CompositionJSON.decode(Data(#"{"profile":"composition.status-card","parameters":{"showDetail":false},"input":{"title":"Release","detail":"Hidden","status":"success","value":1280,"nested":{"profile":"p","parameters":{},"input":{"detail":"Shown"}},"observations":[{"label":"a","value":1},{"label":"b","value":2}]}}"#.utf8))
        #expect(Qualification.authored(in: request).map { $0[0] } == ["Shown", "Release", "1280.0"])
        #expect(Qualification.authored(in: request)[2].contains("1,280"))
        #expect(Qualification.missingSeries(request, []) == ["a series of 2 points"])
    }

    @Test func drawingsAreRepeatableAndPassive() throws {
        let again = try Qualification(InventoryTests.shared.get(), assets: InventoryTests.assets())
        #expect(again.entries.flatMap(\.drawings).map(\.digest) == (try Self.shared.get()).entries.flatMap(\.drawings).map(\.digest))
        for entry in try InventoryTests.shared.get().entries {
            let svg = try Self.draw(entry.request.wireValue).svg
            for forbidden in ["<script", "<a ", "<foreignObject", "<animate", " onclick", " onload", "href=\"http", "href=\"file", "url(http", "@import"] {
                #expect(!svg.contains(forbidden), "\(entry.id): \(forbidden)")
            }
        }
    }

    static func draw(_ request: JSONValue, dark: Bool = false) throws -> CompositionDrawing {
        var options = CompositionDiagramOptions()
        options.assets = try InventoryTests.assets()
        return try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: String(decoding: CompositionJSON.encode(request), as: UTF8.self),
                                                                        appearance: dark ? .dark : .light), options: options)
    }

    /// `request` in a frame of another width, its prose repeated `times` times.
    static func changed(_ request: JSONValue, width: Int, times: Int) -> JSONValue {
        let prose: Set<String> = ["title", "label", "heading", "statusLabel", "detail", "quote", "attribution", "definition", "context", "message", "caption", "credit", "conclusion", "name", "subtitle", "subject", "term"]
        func longer(_ value: JSONValue, _ key: String) -> JSONValue {
            if let object = value.object { return .object(Dictionary(uniqueKeysWithValues: object.map { ($0.key, longer($0.value, $0.key)) })) }
            if let array = value.array { return .array(array.map { longer($0, key) }) }
            if let string = value.string, prose.contains(key) { return .string(Array(repeating: string, count: times).joined(separator: " ")) }
            return value
        }
        var object = request.object ?? [:]
        object["input"] = longer(object["input"] ?? .null, "")
        var frame = object["frame"]?.object ?? [:]
        frame["width"] = .number(JSONNumber(width))
        object["frame"] = .object(frame)
        return .object(object)
    }

    /// Other widths and long texts: a drawing may run out of room, but never without saying so.
    @Test(arguments: [(240, 1), (320, 1), (480, 1), (1200, 1), (320, 6), (640, 6)])
    func lackOfRoomIsAlwaysReported(_ width: Int, _ times: Int) throws {
        for entry in try InventoryTests.shared.get().entries {
            let drawing = try Self.draw(Self.changed(entry.request.wireValue, width: width, times: times))
            let findings = SceneAudit(drawing.scene, page: WidgetTheme.standard(.light).surface).findings
            let reported = drawing.diagnostics.contains { $0.code == .overflow || $0.code == .truncated }
            #expect(findings.isEmpty || reported, "\(entry.id): \(findings)")
            #expect(drawing.limitations.isEmpty, "\(entry.id): \(drawing.limitations)")
        }
    }

    #if canImport(PDFKit)
    /// The PDF of every original: one page of the scene's size, all text in it as text in the bundled fonts, and the
    /// pictures painted.
    @Test(arguments: [false, true])
    func everyOriginalIsAVectorPDF(_ dark: Bool) throws {
        for entry in try InventoryTests.shared.get().entries {
            let scene = try Self.draw(entry.request.wireValue, dark: dark).scene
            let data = try PDFWriter().pdf(scene)
            let document = try #require(PDFDocument(data: data)), page = try #require(document.page(at: 0))
            let box = page.bounds(for: .mediaBox)
            #expect(document.pageCount == 1 && abs(Double(box.width) - scene.size.width) < 0.01 && abs(Double(box.height) - scene.size.height) < 0.01, "\(entry.id)")

            let text = Qualification.plain(page.string ?? "")
            let runs = SceneAudit(scene, page: .white).texts
            for run in runs { #expect(text.contains(Qualification.plain(run.text)), "\(entry.id): \(run.text)") }
            let reference = try #require(page.pageRef)
            let fonts = Self.fonts(reference)
            let foreign = fonts.filter { !$0.contains("SourceSans3") && !$0.contains("CascadiaMono") }
            // Two originals are a picture alone and need no font.
            #expect(fonts.isEmpty == runs.isEmpty && foreign.isEmpty, "\(entry.id): \(fonts)")
            // Both sample pictures are drawn in this blue, and nothing else in the catalogue is.
            let blue = try Self.pixels(reference, of: [0x4B, 0x80, 0xAE])
            #expect((blue > 200) == !entry.assets.isEmpty, "\(entry.id): \(blue) pixels of the pictures")
        }
    }

    static func fonts(_ page: CGPDFPage) -> [String] {
        final class Names { var all: [String] = [] }
        let names = Names()
        var resources: CGPDFDictionaryRef?, fonts: CGPDFDictionaryRef?
        guard let dictionary = page.dictionary, CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources,
              CGPDFDictionaryGetDictionary(resources, "Font", &fonts), let fonts else { return [] }
        CGPDFDictionaryApplyBlock(fonts, { _, value, _ in
            var font: CGPDFDictionaryRef?, name: UnsafePointer<CChar>?
            if CGPDFObjectGetValue(value, .dictionary, &font), let font, CGPDFDictionaryGetName(font, "BaseFont", &name), let name { names.all.append(String(cString: name)) }
            return true
        }, nil)
        return names.all
    }

    /// How many pixels of the page are close to `color`.
    static func pixels(_ page: CGPDFPage, of color: [Int]) throws -> Int {
        let box = page.getBoxRect(.mediaBox), width = Int(box.width.rounded(.up)), height = Int(box.height.rounded(.up))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.drawPDFPage(page)
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return (0..<width * height).reduce(0) { count, i in (0..<3).allSatisfy { abs(Int(bytes[i * 4 + $0]) - color[$0]) <= 6 } ? count + 1 : count }
    }
    #endif
}
