// SPDX-License-Identifier: Apache-2.0
import CompositionDiagrams
import CompositionLayout
@testable import CompositionReadiness
import CompositionTemplates
import DiagramKit
import Foundation
import Testing

/// Every document example, narrow and wide, light and dark, plain and refined, as it is and with long German words, other
/// scripts and emoji. A drawing holds all of its words inside its page and readable, or there is an error that says why.
@Suite struct DocumentQualificationTests {
    static let folders = ["Argument", "Figure", "Gantt", "Journey", "Kanban", "Outline", "Tables"]
    static let widths = [320, 480, 680, 1000]
    static let examples: [String] = folders.flatMap { folder in
        ((try? FileManager.default.contentsOfDirectory(atPath: InventoryTests.root.appendingPathComponent("Examples/" + folder).path)) ?? [])
            .filter { $0.hasSuffix(".composition.json") }.map { folder + "/" + $0 }
    }.sorted()

    enum Wording: String, CaseIterable, Sendable { case asWritten, long, scripts }

    /// The keys whose values are words of the author. The same words stay the same, so that references still hold.
    static let wordKeys: Set<String> = ["title", "message", "text", "label", "group", "parent", "role", "period", "column", "row", "before", "after", "start", "end", "columns", "rows",
                                        "zones", "highlight", "size", "link", "conclusion", "value", "levels", "periods", "low", "high", "center", "short", "points", "source", "by", "alt",
                                        "card", "assignee", "section", "task", "step", "actors", "note", "route", "region", "house", "way", "id", "figure", "from", "to", "current", "target", "turn"]
    static func reworded(_ value: Any, _ key: String, _ wording: Wording, isDate: Bool) -> Any {
        switch value {
        case let object as [String: Any]: Dictionary(uniqueKeysWithValues: object.map { ($0, reworded($1, $0, wording, isDate: isDate)) })
        case let list as [Any]: list.map { reworded($0, key, wording, isDate: isDate) }
        case let words as String where wordKeys.contains(key) && !(isDate && ["start", "end"].contains(key)) && !(key == "group" && ["peers", "steps", "ranking"].contains(words)):
            switch wording {
            case .asWritten: words
            case .long: words + [" und Wartungsvereinbarung", " (Übergangsregelung)", " für Straßenbahnhaltestellen"][words.unicodeScalars.count % 3]
            case .scripts: words + [" Ωμέγα Жизнь", " 東京の駅", " čaj – naïve"][words.unicodeScalars.count % 3]
            }
        default: value
        }
    }

    static func source(_ example: String, width: Int, _ wording: Wording) throws -> String {
        let data = try Data(contentsOf: InventoryTests.root.appendingPathComponent("Examples/" + example))
        var document = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        if wording != .asWritten {
            for (key, value) in document where !["frame", "schemaVersion"].contains(key) { document[key] = reworded(value, "", wording, isDate: key == "gantt") }
        }
        var frame = try #require(document["frame"] as? [String: Any])
        frame["width"] = width
        // Only an argument keeps to the height of its frame.
        frame["height"] = max(700, width / 2)
        document["frame"] = frame
        return String(decoding: try JSONSerialization.data(withJSONObject: document, options: .sortedKeys), as: UTF8.self)
    }

    static func assets() throws -> LocalAssets {
        var assets = LocalAssets()
        let png = try InventoryTests.data("Examples/Catalog/R0/assets/sample-image.png")
        for id in ["loans", "hours"] {
            let svg = try String(contentsOf: InventoryTests.root.appendingPathComponent("Examples/Figure/\(id).svg"), encoding: .utf8)
            try assets.addDrawing(id, svg: svg, png: png, size: Size(width: 414, height: 240))
        }
        return assets
    }

    @Test(arguments: examples, Wording.allCases) func everyWordFitsOrTheErrorSaysWhy(_ example: String, _ wording: Wording) throws {
        var drawn = 0
        for finish in [ProfileTemplates.Finish.plain, .refined] {
            var options = CompositionDiagramOptions()
            options.finish = finish
            options.assets = try Self.assets()
            for width in Self.widths {
                let source = try Self.source(example, width: width, wording)
                for appearance in [DiagramAppearance.light, .dark] {
                    let at = "\(finish) \(width) \(appearance)"
                    let drawing: CompositionDrawing
                    do {
                        drawing = try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source, appearance: appearance), options: options)
                    } catch {
                        // Only words that need more room than there is are an error, never an example as it was written at its usual widths.
                        #expect("\(error)".contains(".fit at /frame") && (wording != .asWritten || width < 480), "\(at): \(error)")
                        continue
                    }
                    drawn += 1
                    let audit = SceneAudit(drawing.scene, page: options.theme(for: appearance).surface)
                    #expect(audit.findings.isEmpty, "\(at): \(audit.findings.prefix(6))")
                    #expect(drawing.diagnostics.allSatisfy { $0.code == .reduced }, "\(at): \(drawing.diagnostics.prefix(4))")
                    // Tables, boards, plans and journeys become wider than their frame rather than losing a column.
                    let size = drawing.scene.size.width
                    #expect(["Argument", "Figure", "Outline"].contains { example.hasPrefix($0) } ? size == Double(width) : size >= Double(width), "\(at): \(drawing.scene.size)")
                    #expect(!audit.texts.contains { $0.text.hasSuffix("…") }, "\(at)")
                }
            }
        }
        #expect(drawn > 0)
    }
}
