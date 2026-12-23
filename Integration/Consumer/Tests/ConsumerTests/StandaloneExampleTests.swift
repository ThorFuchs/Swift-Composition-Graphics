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
}
