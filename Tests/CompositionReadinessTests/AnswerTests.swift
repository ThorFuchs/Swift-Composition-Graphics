// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import CompositionMarkup
@testable import CompositionReadiness
import CompositionTemplates
import Foundation
import Testing

/// The visual answers are drawn completely, readable in both appearances and at both widths.
@Suite struct AnswerTests {
    static let catalog = Result { try AnswerCatalog(contentsOf: InventoryTests.root.appendingPathComponent("Examples/Catalog/Answers/catalog.json")) }
    static let ids = ((try? catalog.get())?.answers ?? []).map(\.id)
    static func page(_ appearance: Appearance) -> RGBA { WidgetTheme.standard(appearance).surface }

    @Test func coversTheAgreedForms() {
        #expect(Self.ids == ["two-options", "three-steps", "decision", "combined-answer", "strengths-limitations", "numeric-comparison", "before-after"])
    }

    @Test(arguments: ids, Appearance.allCases)
    func drawsCompletely(_ id: String, _ appearance: Appearance) throws {
        let catalog = try Self.catalog.get()
        let answer = try #require(catalog.answers.first { $0.id == id })
        for width in catalog.widths {
            let drawing = try catalog.drawing(answer, width: width, appearance: appearance)
            #expect(drawing.diagnostics.isEmpty && drawing.templateNotes.isEmpty, "\(width): \(drawing.diagnostics)")
            #expect(drawing.scene.size.width == width)
            let audit = SceneAudit(drawing.scene, page: Self.page(appearance))
            #expect(audit.findings.isEmpty, "\(width): \(audit.findings)")
            // The words of the drawing hold what a reader needs, in reading order.
            var rest = audit.texts.map(\.text).joined(separator: " ").replacing(/[\u{A0}\u{202F}]/, with: " ")[...]
            for words in answer.reads {
                let found = try #require(rest.range(of: words), "\(words) is missing or out of order at \(width)")
                rest = rest[found.upperBound...]
            }
        }
    }

    @Test func bothSpellingsGiveTheSameDrawing() throws {
        let catalog = try Self.catalog.get()
        for answer in catalog.answers {
            guard let file = answer.equivalent else { continue }
            let width = try #require(catalog.widths.max())
            #expect(try catalog.drawing(answer, width: width, appearance: .light).scene == catalog.drawing(answer, width: width, appearance: .light, file: file).scene)
        }
        #expect(catalog.answers.contains { $0.equivalent != nil })
    }

    /// Every label four times as long still wraps instead of running into its neighbor.
    @Test(arguments: ((try? catalog.get())?.answers ?? []).filter { $0.language == .widget }.map(\.id))
    func longLabelsWrap(_ id: String) throws {
        let catalog = try Self.catalog.get()
        let answer = try #require(catalog.answers.first { $0.id == id })
        for width in catalog.widths {
            let source = try String(contentsOf: catalog.folder.appendingPathComponent(answer.source(width: width).file), encoding: .utf8)
            let longer = source.replacing(/<(Text|Title|Caption|Label) value="([^"]*)"/) { "<\($0.1) value=\"\($0.2) with a considerably longer explanation than anyone planned for\"" }
            let result = try CompositionRenderer(width: width).layout(markup: longer)
            #expect(result.diagnostics.isEmpty, "\(result.diagnostics)")
            #expect(SceneAudit(result.scene, page: .white).findings.isEmpty, "\(SceneAudit(result.scene, page: .white).findings)")
        }
    }

    @Test func theAuditFindsWhatItIsFor() {
        let font = FontSpec(size: 12)
        func text(_ s: String, x: Double, y: Double, _ color: RGBA) -> SceneItem { .text(SceneText(text: s, origin: Point(x: x, y: y), font: font, color: color, width: 40)) }
        let box = ScenePath.roundedRect(Rect(x: 0, y: 0, width: 50, height: 20), radius: 4)
        let scene = Scene(size: Size(width: 100, height: 40), background: .white, items: [
            .path(box, fill: .black, stroke: nil), text("on black", x: 4, y: 14, .black), text("too far", x: 70, y: 14, .black),
            .group([text("clipped", x: 20, y: 34, .black)], clip: box, source: nil), text("over it", x: 22, y: 34, .black),
        ])
        let audit = SceneAudit(scene, page: .white)
        #expect(Set(audit.findings.map(\.problem)) == [.cut, .textContrast, .overlap])
        #expect(audit.findings.filter { $0.problem == .cut }.map(\.subject) == ["too far", "clipped"])
        #expect(audit.lowestTextContrast == 1)
    }

    /// Every R0 example that draws completely is readable in both appearances.
    @Test(arguments: Appearance.allCases)
    func originalsAreReadable(_ appearance: Appearance) throws {
        let templates = try ProfileTemplates.bundled()
        for entry in try InventoryTests.shared.get().entries where entry.results.allSatisfy({ $0.outcome == .rendered }) {
            let lowered = try templates.lower(entry.request)
            let result = CompositionRenderer(theme: .standard(appearance), width: lowered.width, drawsBackground: true).layout(lowered.element)
            let findings = SceneAudit(result.scene, page: Self.page(appearance)).findings
            #expect(findings.isEmpty, "\(entry.id): \(findings)")
        }
    }

    /// The status colors as text, on a soft badge and under text on a solid badge.
    @Test(arguments: Appearance.allCases)
    func builtInColorsAreReadable(_ appearance: Appearance) throws {
        let rows = ["secondary", "tertiary", "success", "warning", "caution", "danger", "info", "discovery"].map { color in
            #"<Row gap={2}><Text value="\#(color)" color="\#(color)"/>"# + (color == "tertiary" ? "" : #"<Badge label="soft" color="\#(color)"/>"#)
                + #"<Badge label="solid" variant="solid" color="\#(color)"/><Icon name="check" color="\#(color)"/></Row>"#
        }
        let result = try CompositionRenderer(theme: .standard(appearance), width: 480).layout(markup: "<Card>" + rows.joined() + "</Card>")
        let findings = SceneAudit(result.scene, page: Self.page(appearance)).findings
        #expect(findings.isEmpty, "\(findings)")
    }
}
