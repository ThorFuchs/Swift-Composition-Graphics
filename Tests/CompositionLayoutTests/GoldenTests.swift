// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import CompositionMarkup
import CompositionSVG
import Foundation
import Testing

/// Every widget in `Widgets/` is drawn at 480 pt in both appearances and compared byte for byte
/// with `Golden/`. Set `UPDATE_GOLDEN=1` to rewrite the golden files after an intended change.
@Suite struct GoldenTests {
    static let widgets: [URL] = {
        guard let folder = Bundle.module.url(forResource: "Widgets", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "widget" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }()

    @Test func hasFixtures() { #expect(Self.widgets.count >= 16) }

    @Test(arguments: widgets, Appearance.allCases)
    func matchesGolden(_ file: URL, _ appearance: Appearance) throws {
        let source = try String(contentsOf: file, encoding: .utf8)
        let renderer = CompositionRenderer(theme: .standard(appearance), width: 480, drawsBackground: true)
        let result = try renderer.layout(markup: source)
        let svg = SVGWriter().svg(result.scene)
        let name = file.deletingPathExtension().lastPathComponent + "-" + appearance.rawValue + ".svg"
        if ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1" {
            let target = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden/" + name)
            try svg.write(to: target, atomically: true, encoding: .utf8)
            return
        }
        guard let golden = Bundle.module.url(forResource: "Golden/" + name, withExtension: nil)
            ?? Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Golden") else {
            Issue.record("missing golden \(name); run with UPDATE_GOLDEN=1")
            return
        }
        let expected = try String(contentsOf: golden, encoding: .utf8)
        #expect(svg == expected, "\(name) differs from its golden file")
    }
}
