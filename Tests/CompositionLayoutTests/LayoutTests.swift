// SPDX-License-Identifier: Apache-2.0
import CompositionLayout
import CompositionMarkup
import CompositionSVG
import Foundation
import Testing

@Suite struct LayoutTests {
    let renderer = CompositionRenderer(width: 400)

    func texts(_ items: [SceneItem]) -> [SceneText] {
        items.flatMap { item -> [SceneText] in
            switch item {
            case .text(let t): [t]
            case .group(let children, _, _): texts(children)
            case .path: []
            }
        }
    }

    @Test func measuresStandardFontsDeterministically() {
        let m = StandardFontMetrics()
        #expect(abs(m.width(of: "Hello", font: FontSpec(size: 10)) - 22.78) < 1e-9)
        #expect(abs(m.width(of: "Hello", font: FontSpec(size: 10, weight: .bold)) - 24.45) < 1e-9)
        #expect(m.width(of: "abc", font: FontSpec(family: .mono, size: 10)) == 18)
    }

    @Test func spacerPushesToTheEnd() throws {
        let result = try renderer.layout(markup: #"<Row><Text value="Left"/><Spacer/><Text value="Right"/></Row>"#)
        let t = texts(result.scene.items)
        #expect(t.map(\.text) == ["Left", "Right"])
        #expect(t[0].origin.x == 0)
        #expect(abs(t[1].origin.x + t[1].width - 400) < 0.01)
    }

    @Test func paddingAndGapUseFourPointUnits() throws {
        let result = try renderer.layout(markup: #"<Col padding={2} gap={3}><Text value="A"/><Text value="B"/></Col>"#)
        let t = texts(result.scene.items)
        #expect(t[0].origin.x == 8)
        // Line height 24 at md: the second line starts 24 + 12 below the first.
        #expect(t[1].origin.y - t[0].origin.y == 36)
        #expect(result.scene.size.height == 8 + 24 + 12 + 24 + 8)
    }

    @Test func wrapsAndTruncatesText() throws {
        let long = String(repeating: "word ", count: 60)
        let wrapped = try renderer.layout(markup: "<Text value=\"\(long)\"/>")
        #expect(texts(wrapped.scene.items).count > 3)
        let cut = try renderer.layout(markup: "<Text value=\"\(long)\" truncate/>")
        let lines = texts(cut.scene.items)
        #expect(lines.count == 1)
        #expect(lines[0].text.hasSuffix("\u{2026}"))
        #expect(lines[0].width <= 400)
    }

    @Test func rowsShrinkToTheLongestWord() throws {
        let result = try CompositionRenderer(width: 120).layout(markup: #"<Row gap={2}><Text value="alpha beta gamma"/><Text value="delta epsilon"/></Row>"#)
        for t in texts(result.scene.items) { #expect(t.origin.x + t.width <= 120.01) }
        #expect(!result.diagnostics.contains { $0.code == .overflow })
    }

    @Test func reportsWhatItCannotDraw() throws {
        let result = try renderer.layout(markup: #"<box><chart content={{}}/><mystery/><icon name="no-such-icon-x"/><text weight={a ? "b" : "c"}>x</text></box>"#)
        let codes = Set(result.diagnostics.map(\.code))
        #expect(codes.isSuperset(of: [.notYetSupported, .unknownTag, .unknownIcon, .expressionNotEvaluated]))
    }

    @Test func knowsEveryChatKitIcon() {
        let chatKit = ["agent", "analytics", "atom", "batch", "bolt", "book-open", "book-clock", "book-closed", "bug", "calendar",
                       "chart", "check", "check-circle", "check-circle-filled", "chevron-left", "chevron-right", "circle-question",
                       "compass", "confetti", "cube", "desktop", "document", "dot", "dots-horizontal", "dots-vertical",
                       "empty-circle", "external-link", "globe", "keys", "lab", "images", "info", "lifesaver", "lightbulb",
                       "mail", "map-pin", "maps", "mobile", "name", "notebook", "notebook-pencil", "page-blank", "phone", "play",
                       "plus", "profile", "profile-card", "reload", "star", "star-filled", "search", "sparkle", "sparkle-double",
                       "square-code", "square-image", "square-text", "suitcase", "settings-slider", "user", "wreath", "write",
                       "write-alt", "write-alt2"]
        for name in chatKit {
            let icon = IconCatalog.icon(named: name)
            #expect(icon.isKnown, "\(name)")
            #expect(!icon.paths.isEmpty, "\(name)")
        }
        #expect(!IconCatalog.icon(named: "zzz-unknown").isKnown)
        #expect(IconCatalog.icon(named: "file-spreadsheet").isKnown)
    }

    @Test func resolvesColors() {
        let theme = WidgetTheme.light
        #expect(theme.color(.string("success")) == theme.success)
        #expect(theme.color(.string("#ff000080")) == RGBA(0xFF0000, alpha: 128.0 / 255))
        #expect(theme.color(.string("rgba(0, 0, 255, 0.5)")) == RGBA(0x0000FF, alpha: 0.5))
        #expect(theme.color(.object([.init(key: "light", value: .string("red-500")), .init(key: "dark", value: .string("blue-500"))])) == theme.hues["red"])
        #expect(WidgetTheme.dark.color(.object([.init(key: "light", value: .string("red-500")), .init(key: "dark", value: .string("blue-500"))])) == theme.hues["blue"])
        #expect(theme.background(.string("surface-secondary")) == theme.surfaceSecondary)
    }

    @Test func svgIsStaticAndEscaped() throws {
        let result = try renderer.layout(markup: #"<Text value="&lt;script&gt; &amp; &quot;quotes&quot;"/>"#)
        let svg = SVGWriter().svg(result.scene)
        #expect(svg.contains("&lt;script&gt; &amp; &quot;quotes&quot;"))
        #expect(!svg.contains("<script"))
        #expect(!svg.contains("href"))
    }
}
