// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import DiagramKit
import Foundation
import Testing

/// What an app does to draw the examples that name pictures: read the two files and hand them over.
@Suite struct LocalAssetTests {
    struct Inventory: Decodable {
        struct Asset: Decodable { let assetID: String, kind: String }
        struct Entry: Decodable { let id: String, request: String, assets: [Asset] }
        let examples: [Entry]
    }
    private struct Failed: Error {}
    static let folder = StandaloneExampleTests.root.appendingPathComponent("Examples/Catalog/R0")

    /// The requests as they are in the catalogue, by position.
    static func requests() throws -> [(id: String, source: String, assets: Int)] {
        let inventory = try JSONDecoder().decode(Inventory.self, from: Data(contentsOf: folder.appendingPathComponent("readiness.json")))
        guard let root = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("specimens.json"))) as? [String: Any],
              let specimens = root["specimens"] as? [[String: Any]] else { throw Failed() }
        return try inventory.examples.map { entry in
            guard let index = Int(entry.request.split(separator: "/")[1]), let request = specimens[index]["request"] else { throw Failed() }
            return (entry.id, String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self), entry.assets.count)
        }
    }

    static func options() throws -> CompositionDiagramOptions {
        var options = CompositionDiagramOptions()
        try options.assets.addImage("sample-image", png: Data(contentsOf: folder.appendingPathComponent("assets/sample-image.png")))
        try options.assets.addGraphic("sample-graphic", svg: String(contentsOf: folder.appendingPathComponent("assets/sample-graphic.svg"), encoding: .utf8))
        return options
    }

    @Test(arguments: [DiagramAppearance.light, .dark])
    func drawsAllOriginals(_ appearance: DiagramAppearance) throws {
        let options = try Self.options(), requests = try Self.requests()
        #expect(requests.count == 87 && requests.filter { $0.assets > 0 }.count == 20)
        for request in requests {
            let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: request.source, appearance: appearance), options: options)
            #expect(drawing.limitations.isEmpty && drawing.diagnostics.allSatisfy { $0.code == .archivedControl }, "\(request.id): \(drawing.diagnostics)")
        }
    }

    /// A cache as hosts keep one: by request and engine version. New bytes under an old ID must miss it.
    @Test func aCacheNeverShowsAnOldPicture() throws {
        var cache: [String: String] = [:], drawn = 0
        func render(_ options: CompositionDiagramOptions) throws -> String {
            let request = DiagramRequest(language: .widget, source: #"<Image src="asset:logo" alt="Logo"/>"#)
            let registration = try #require(CompositionDiagramEngine.registrations(options: options).first { $0.descriptor.language == .widget })
            let key = registration.descriptor.engineVersion + "\n" + request.source
            if let known = cache[key] { return known }
            drawn += 1
            let svg = try CompositionDiagramEngine.drawing(for: request, options: options).svg
            cache[key] = svg
            return svg
        }
        func options(_ color: String) throws -> CompositionDiagramOptions {
            var options = CompositionDiagramOptions()
            try options.assets.addGraphic("logo", svg: #"<svg viewBox="0 0 8 8"><circle cx="4" cy="4" r="3" fill="\#(color)"/></svg>"#)
            return options
        }
        let framed = try render(CompositionDiagramOptions()), red = try render(options("red")), blue = try render(options("blue"))
        #expect(Set([framed, red, blue]).count == 3)
        #expect(try render(options("red")) == red && drawn == 3)
    }
}
