// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import DiagramKit
import Foundation
import Testing

/// What a consumer does with the example catalogue: read the inventory, take the entries that need
/// no asset, and draw each file with an engine that has no options.
@Suite struct StandaloneExampleTests {
    struct Inventory: Decodable {
        struct Entry: Decodable { let id: String, standalone: String? }
        let examples: [Entry]
    }
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let files: [String] = {
        let data = try? Data(contentsOf: root.appendingPathComponent("Examples/Catalog/R0/readiness.json"))
        return data.flatMap { try? JSONDecoder().decode(Inventory.self, from: $0) }?.examples.compactMap(\.standalone) ?? []
    }()

    @Test func offersAtLeastTheExamplesOfTheFirstInventory() { #expect(Self.files.count >= 66) }

    @Test(arguments: files, [DiagramAppearance.light, .dark])
    func drawsWithoutConfiguration(_ file: String, _ appearance: DiagramAppearance) throws {
        let source = try String(contentsOf: Self.root.appendingPathComponent(file), encoding: .utf8)
        let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source, appearance: appearance))
        #expect(drawing.svg.contains("<text") || drawing.svg.contains("<path"))
        #expect(drawing.templateNotes.isEmpty)
    }

    struct TierSets: Decodable {
        struct Request: Decodable { let tier: String, example: String, variant: String?, request: String }
        struct TierSet: Decodable { let profile: String, requests: [Request] }
        let sets: [TierSet]
    }

    /// Simple, Advanced and Showcase of the two comparison profiles, without any asset.
    @Test(arguments: ["composition.side-by-side", "composition.before-after"], [DiagramAppearance.light, .dark])
    func drawsACompleteTierSet(_ profile: String, _ appearance: DiagramAppearance) throws {
        let folder = Self.root.appendingPathComponent("Examples/Catalog/R0")
        let sets = try JSONDecoder().decode(TierSets.self, from: Data(contentsOf: folder.appendingPathComponent("tier-sets.json"))).sets
        let set = try #require(sets.first { $0.profile == profile })
        #expect(set.requests.map(\.tier) == ["simple", "advanced", "showcase"])
        for request in set.requests {
            let source = try String(contentsOf: folder.appendingPathComponent(request.request), encoding: .utf8)
            let drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source, appearance: appearance))
            #expect(drawing.limitations.isEmpty && drawing.diagnostics.isEmpty, "\(request.example)")
        }
    }
}
