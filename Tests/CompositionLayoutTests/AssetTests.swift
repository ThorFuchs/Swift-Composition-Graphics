// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import CompositionSVG
import CompositionTemplates
import DiagramKit
import Foundation
import Testing

/// Pictures the caller hands over: what is admitted, how it is drawn and what stays a frame.
@Suite struct AssetTests {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples/Catalog/R0/assets")
    static func sample(_ name: String) throws -> Data { try Data(contentsOf: folder.appendingPathComponent(name)) }
    static func samples() throws -> LocalAssets {
        var assets = LocalAssets()
        try assets.addImage("sample-image", png: sample("sample-image.png"))
        try assets.addGraphic("sample-graphic", svg: String(decoding: sample("sample-graphic.svg"), as: UTF8.self))
        return assets
    }

    static func draw(_ markup: String, _ assets: LocalAssets, width: Double = 400) throws -> RenderedWidget {
        var renderer = CompositionRenderer(width: width)
        renderer.assets = assets
        return try renderer.layout(markup: markup)
    }

    static func images(_ items: [SceneItem]) -> [Rect] {
        items.flatMap { item -> [Rect] in
            switch item {
            case .image(_, let rect): [rect]
            case .group(let children, _, _), .labeled(let children, _): images(children)
            case .path, .shaded, .filled, .text, .drawing: []
            }
        }
    }

    // MARK: A small PNG writer, with stored blocks

    static func crc(_ bytes: [UInt8]) -> UInt32 {
        ~bytes.reduce(UInt32.max) { c, b in (0..<8).reduce(c ^ UInt32(b)) { c, _ in c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 } }
    }
    static func big(_ n: UInt32) -> [UInt8] { [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: n >> $0) } }
    static func chunk(_ name: String, _ body: [UInt8]) -> [UInt8] { big(UInt32(body.count)) + Array(name.utf8) + body + big(crc(Array(name.utf8) + body)) }
    static func zlib(_ raw: [UInt8]) -> [UInt8] {
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in raw { a = (a + UInt32(byte)) % 65521; b = (b + a) % 65521 }
        let n = UInt16(raw.count)
        return [0x78, 0x01, 1, UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8(~n >> 8)] + raw + big(b << 16 | a)
    }
    static func png(width: UInt32 = 2, height: UInt32 = 2, color: UInt8 = 2, raw: [UInt8]? = nil, before: [UInt8] = [], tail: [UInt8] = []) -> Data {
        let raw = raw ?? (0..<height).flatMap { _ in [0] + [UInt8](repeating: 200, count: Int(width) * 3) }
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + chunk("IHDR", big(width) + big(height) + [8, color, 0, 0, 0]) + before
            + chunk("IDAT", zlib(raw)) + chunk("IEND", []) + tail)
    }

    // MARK: Admission

    @Test func onlyWholePNGFilesAreAdmitted() throws {
        var assets = LocalAssets()
        try assets.addImage("ok", png: Self.png())
        #expect(assets.kind(of: "ok") == .image)
        func reason(_ png: Data) -> String {
            var copy = LocalAssets()
            do { try copy.addImage("x", png: png); return "admitted" } catch {
                #expect(copy.isEmpty)
                switch error {
                case .corrupt: return "corrupt"
                case .unsupported: return "unsupported"
                case .oversized: return "oversized"
                default: return "\(error)"
                }
            }
        }
        let good = try Self.sample("sample-image.png")
        #expect(reason(good) == "admitted")
        // Cutting the file anywhere, or changing any part of it, never passes.
        for length in stride(from: 8, to: good.count, by: 7) { #expect(reason(good.prefix(length)) == "corrupt", "\(length)") }
        for index in stride(from: 8, to: good.count, by: 5) {
            var changed = good
            changed[index] ^= 0x10
            #expect(reason(changed) != "admitted", "\(index)")
        }
        #expect(reason(Data()) == "unsupported")
        #expect(reason(Data("GIF89a…".utf8)) == "unsupported")
        #expect(reason(Self.png(tail: [0])) == "corrupt")
        #expect(reason(Self.png(raw: [0, 1, 2, 3])) == "corrupt")
        #expect(reason(Self.png(raw: [9] + [UInt8](repeating: 0, count: 13))) == "corrupt")
        #expect(reason(Self.png(color: 3, raw: [0, 0, 0, 0, 0, 0])) == "corrupt")
        #expect(reason(Self.png(width: 0)) == "corrupt")
        #expect(reason(Self.png(width: 1 << 20, height: 1 << 20, raw: [0])) == "oversized")
        #expect(reason(Self.png(before: Self.chunk("acTL", [0, 0, 0, 1, 0, 0, 0, 0]))) == "unsupported")
        #expect(reason(Self.png(before: Self.chunk("ABCD", []))) == "unsupported")
    }

    @Test func textInAnImageNeverReachesTheDrawing() throws {
        var assets = LocalAssets()
        try assets.addImage("photo", png: Self.png(before: Self.chunk("tEXt", Array("Author\0Somebody".utf8)) + Self.chunk("eXIf", Array("somewhere".utf8))))
        try assets.addImage("plain", png: Self.png())
        let result = try Self.draw(#"<Row><Image src="asset:photo"/><Image src="asset:plain"/></Row>"#, assets)
        // Without their text both files are the same, so one copy is embedded.
        let svg = SVGWriter().svg(result.scene)
        #expect(svg.components(separatedBy: "data:image/png;base64,").count == 2)
        #expect(svg.contains(Self.png().base64EncodedString()))
    }

    @Test func idsAndLimits() throws {
        var assets = LocalAssets()
        for id in ["", "1a", "a b", "ä", "a/b", String(repeating: "a", count: 129)] {
            #expect(throws: LocalAssets.Failure.invalidID(id)) { try assets.addImage(id, png: Self.png()) }
        }
        try assets.addImage("a", png: Self.png())
        #expect(throws: LocalAssets.Failure.duplicate("a")) { try assets.addGraphic("a", scene: Scene(size: Size(width: 1, height: 1), items: [])) }
        assets.remove("a")
        try assets.addGraphic("a", scene: Scene(size: Size(width: 1, height: 1), items: []))
        #expect(assets.kind(of: "a") == .graphic && assets.ids == ["a"])

        var limits = LocalAssets.Limits()
        limits.count = 1
        limits.totalBytes = Self.png().count + 1
        limits.items = 1
        var small = LocalAssets(limits: limits)
        let two = #"<svg viewBox="0 0 9 9"><circle r="1"/><circle r="2"/></svg>"#
        #expect(throws: LocalAssets.Failure.self) { try small.addGraphic("g", svg: two) }
        try small.addImage("a", png: Self.png())
        #expect(throws: LocalAssets.Failure.self) { try small.addImage("b", png: Self.png()) }
        small.remove("a")
        try small.addImage("b", png: Self.png())
        limits.count = 2
        small = LocalAssets(limits: limits)
        try small.addImage("a", png: Self.png())
        #expect(throws: LocalAssets.Failure.self) { try small.addImage("b", png: Self.png()) }
        limits.bytes = 8
        small = LocalAssets(limits: limits)
        #expect(throws: LocalAssets.Failure.self) { try small.addImage("a", png: Self.png()) }
    }

    @Test(arguments: [
        #"<svg viewBox="0 0 9 9"><script>alert(1)</script></svg>"#, #"<svg viewBox="0 0 9 9"><text>Hi</text></svg>"#,
        #"<svg viewBox="0 0 9 9"><style>rect{}</style></svg>"#, #"<svg viewBox="0 0 9 9"><foreignObject/></svg>"#,
        #"<svg viewBox="0 0 9 9"><rect width="1" height="1" onclick="x()"/></svg>"#, #"<svg viewBox="0 0 9 9"><g opacity="0.5"><rect width="1" height="1"/></g></svg>"#,
        #"<svg viewBox="0 0 9 9"><path d="M0 0h1v1z" fill-rule="evenodd"/></svg>"#, #"<svg viewBox="0 0 9 9"><rect width="1" height="1" fill="currentColor"/></svg>"#,
        #"<svg viewBox="0 0 9 9"><rect width="1" height="1" style="fill:red"/></svg>"#, #"<svg viewBox="0 0 9 9"><linearGradient id="g"/></svg>"#,
        #"<svg viewBox="0 0 9 9"><circle r="2" stroke="red" transform="scale(1 2)"/></svg>"#, #"<svg viewBox="0 0 9 9"><circle r="2" transform="spin(3)"/></svg>"#,
        "<!DOCTYPE svg [<!ENTITY a \"b\">]><svg viewBox=\"0 0 9 9\"/>", "<html/>",
    ])
    func unsupportedSVGIsRefused(_ svg: String) {
        var assets = LocalAssets()
        do { try assets.addGraphic("g", svg: svg); Issue.record("admitted") } catch {
            guard case .unsupported = error else { Issue.record("\(error)"); return }
        }
        #expect(assets.isEmpty)
    }

    @Test(arguments: [
        #"<svg viewBox="0 0 9 9"><image href="https://example.com/a.png"/></svg>"#, #"<svg viewBox="0 0 9 9"><use xlink:href="other.svg#a"/></svg>"#,
        #"<svg viewBox="0 0 9 9"><rect width="1" height="1" fill="url(https://example.com/#g)"/></svg>"#,
    ])
    func referencesAreRefused(_ svg: String) {
        var assets = LocalAssets()
        do { try assets.addGraphic("g", svg: svg); Issue.record("admitted") } catch {
            switch error {
            // An element outside the subset is named first; either way nothing is loaded.
            case .externalReference, .unsupported: break
            default: Issue.record("\(error)")
            }
        }
        #expect(assets.isEmpty)
    }

    @Test(arguments: [
        "", "<svg", #"<svg/>"#, #"<svg viewBox="0 0 9"/>"#, #"<svg viewBox="0 0 0 9"/>"#, #"<svg viewBox="0 0 9 9"><path d="M0 0 L"/></svg>"#,
        #"<svg viewBox="0 0 9 9"><polygon points="1 2 3"/></svg>"#, #"<svg viewBox="0 0 9 9"><circle r="-1"/></svg>"#, "<svg viewBox=\"0 0 9 9\"><!-- </svg>",
    ])
    func damagedSVGIsRefused(_ svg: String) {
        var assets = LocalAssets()
        do { try assets.addGraphic("g", svg: svg); Issue.record("admitted") } catch {
            guard case .corrupt = error else { Issue.record("\(error)"); return }
        }
    }

    @Test func svgShapesKeepTheirGeometry() throws {
        var assets = LocalAssets()
        try assets.addGraphic("g", svg: """
        <?xml version="1.0"?><!-- drawn by hand -->
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="10 10 100 50" role="img"><title>Shapes</title>
          <g transform="translate(10 10) scale(2)" fill="#ff0000" stroke="blue" stroke-width="1.5">
            <rect x="1" y="2" width="10" height="5"/>
            <line x1="0" y1="0" x2="3" y2="4" stroke-dasharray="2 1"/>
            <circle cx="20" cy="10" r="4" stroke="none" fill-opacity="0.5" transform="rotate(90 20 10)"/>
          </g>
        </svg>
        """)
        let result = try Self.draw(#"<Image src="asset:g"/>"#, assets, width: 100)
        #expect(result.scene.size == Size(width: 100, height: 50))
        guard case .group(let outer, _, _)? = result.scene.items.first, case .group(let items, _, _)? = outer.first, items.count == 3,
              case .path(let rect, let fill, let stroke) = items[0], case .path(let line, let none, let dashed) = items[1], case .path(let circle, let half, nil) = items[2] else {
            Issue.record("\(result.scene.items)"); return
        }
        #expect(rect.commands.first == .move(Point(x: 2, y: 4)))
        #expect(fill == RGBA(0xFF0000) && stroke?.width == 3 && stroke?.color == RGBA(0x0000FF))
        #expect(line.commands == [.move(Point(x: 0, y: 0)), .line(Point(x: 6, y: 8))] && none == nil && dashed?.dash == [4, 2])
        #expect(half?.alpha == 0.5)
        let ys = circle.commands.compactMap { command -> Double? in if case .curve(_, _, let p) = command { p.y } else { nil } }
        #expect(abs((ys.max() ?? 0) - 28) < 1e-9 && abs((ys.min() ?? 0) - 12) < 1e-9)
    }

    // MARK: Drawing

    @Test func proportionsAreKept() throws {
        let assets = try Self.samples()
        // Natural size; one side given; both given, whole and filling.
        #expect(try Self.images(Self.draw(#"<Row><Image src="asset:sample-image"/></Row>"#, assets).scene.items) == [Rect(x: 0, y: 0, width: 64, height: 64)])
        #expect(try Self.images(Self.draw(#"<Row><Image src="asset:sample-image" height={30}/></Row>"#, assets).scene.items).map(\.width) == [30])
        #expect(try Self.draw(#"<Image src="asset:sample-graphic" width="60px"/>"#, assets).scene.size == Size(width: 60, height: 40))
        #expect(try Self.images(Self.draw(#"<Image src="asset:sample-image" width="200px" height="100px"/>"#, assets).scene.items) == [Rect(x: 50, y: 0, width: 100, height: 100)])
        let cover = try Self.draw(#"<Image src="asset:sample-image" width="200px" height="100px" fit="cover"/>"#, assets)
        #expect(Self.images(cover.scene.items) == [Rect(x: 0, y: -50, width: 200, height: 200)])
        #expect(SVGWriter().svg(cover.scene).contains("clip-path"))
        // A picture wider than its place shrinks as a whole.
        #expect(try Self.draw(#"<Image src="asset:sample-graphic"/>"#, assets, width: 90).scene.size == Size(width: 90, height: 60))
    }

    @Test func aRepeatedImageIsEmbeddedOnce() throws {
        let assets = try Self.samples()
        let markup = "<Col>" + String(repeating: #"<Image src="asset:sample-image" width={64} alt="Circle"/>"#, count: 40) + "</Col>"
        let svg = SVGWriter().svg(try Self.draw(markup, assets).scene)
        #expect(svg.components(separatedBy: "base64,").count == 2)
        #expect(svg.components(separatedBy: "<use ").count == 41)
        #expect(svg.components(separatedBy: #"aria-label="Circle""#).count == 41)
    }

    @Test func missingAndMismatchedAssetsStayFrames() throws {
        let assets = try Self.samples()
        for markup in [#"<Image src="asset:nothing"/>"#, #"<Image src="asset:sample-image" kind="graphic"/>"#, #"<Image src="https://example.com/a.png"/>"#, #"<Image src="data:image/png;base64,AAAA"/>"#] {
            let result = try Self.draw(markup, assets)
            #expect(result.diagnostics.map(\.code) == [.imageNotLoaded], "\(markup)")
            #expect(Self.images(result.scene.items).isEmpty)
            let svg = SVGWriter().svg(result.scene)
            #expect(!svg.contains("example.com") && !svg.contains("AAAA"))
        }
        #expect(try Self.draw(#"<Image src="asset:sample-image"/>"#, assets).diagnostics.isEmpty)
    }

    @Test func repeatedGraphicsHaveABudget() throws {
        var assets = LocalAssets()
        let dot = SceneItem.path(ScenePath([.move(Point(x: 0, y: 0)), .line(Point(x: 1, y: 1))]), fill: nil, stroke: Stroke(color: .black, width: 1))
        try assets.addGraphic("dense", scene: Scene(size: Size(width: 10, height: 10), items: Array(repeating: dot, count: 4096)))
        #expect(throws: LocalAssets.Failure.self) { try assets.addGraphic("more", scene: Scene(size: Size(width: 10, height: 10), items: Array(repeating: dot, count: 4097))) }
        let result = try Self.draw("<Col>" + String(repeating: #"<Image src="asset:dense"/>"#, count: 20) + "</Col>", assets)
        #expect(result.diagnostics.filter { $0.code == .imageNotLoaded }.count == 5)
    }

    // MARK: Requests

    static let figure = #"{"schemaVersion":1,"profile":"composition.figure-card","input":{"asset":{"assetID":"figure","kind":"graphic","alt":"A \"quoted\" {alt} & more"}},"parameters":{},"frame":{"width":320,"height":240,"unit":"pt","padding":12}}"#

    static func options(_ svg: String) throws -> CompositionDiagramOptions {
        var options = CompositionDiagramOptions()
        try options.assets.addGraphic("figure", svg: svg)
        return options
    }

    @Test func requestsDrawTheEnginesAssets() throws {
        let request = DiagramRequest(language: .composition, source: Self.figure)
        #expect(throws: DiagramError.self) { try CompositionDiagramEngine.drawing(for: request) }
        let options = try Self.options(##"<svg viewBox="0 0 10 10"><rect width="10" height="10" fill="#123456"/></svg>"##)
        let drawing = try CompositionDiagramEngine.drawing(for: request, options: options)
        #expect(drawing.svg.contains("#123456"))
        #expect(drawing.limitations.isEmpty && drawing.diagnostics.isEmpty)
        #expect(drawing.svg.contains("A &quot;quoted&quot; {alt} &amp; more"), "\(drawing.svg)")

        // Only bound, so a frame with a note; bound as another kind, so not admitted.
        let framed = try CompositionDiagramEngine.drawing(for: request, options: CompositionDiagramOptions(bindings: AssetBindings([AssetBinding(id: "figure", kind: .graphic)])))
        #expect(framed.limitations == [.assetPlaceholder])
        var wrong = CompositionDiagramOptions()
        try wrong.assets.addImage("figure", png: Self.png())
        #expect(throws: DiagramError.self) { try CompositionDiagramEngine.drawing(for: request, options: wrong) }
    }

    /// A cache keyed by the engine version must miss when an ID gets other content.
    @Test func contentIsPartOfTheEngineVersion() throws {
        let red = try Self.options(#"<svg viewBox="0 0 10 10"><rect width="10" height="10" fill="red"/></svg>"#)
        let blue = try Self.options(#"<svg viewBox="0 0 10 10"><rect width="10" height="10" fill="blue"/></svg>"#)
        let versions = [CompositionDiagramOptions(), red, blue].map { options in
            Set(CompositionDiagramEngine.registrations(options: options).map(\.descriptor.engineVersion))
        }
        #expect(versions.allSatisfy { $0.count == 1 } && Set(versions).count == 3)
        #expect(versions[0] == [CompositionDiagramEngine.engineVersion])
        #expect(red.assets.fingerprint == (try Self.options(##"<svg viewBox="0 0 10 10"><!-- same --><rect width="10" height="10" fill="#f00"/></svg>"##)).assets.fingerprint)

        var one = LocalAssets(), two = LocalAssets()
        try one.addImage("a", png: Self.png()); try one.addImage("b", png: Self.png(width: 3))
        try two.addImage("b", png: Self.png(width: 3)); try two.addImage("a", png: Self.png())
        #expect(one.fingerprint == two.fingerprint && one == two)
        two.remove("a"); try two.addImage("a", png: Self.png(width: 4))
        #expect(one.fingerprint != two.fingerprint)
    }
}
