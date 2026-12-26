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
            case .group(let children, _, _), .labeled(let children, _): texts(children)
            case .path, .shaded, .filled, .image, .drawing: []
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

    // MARK: Wave 2

    @Test func tableColumnsLineUpAcrossRows() throws {
        let markup = #"""
        <Table>
          <Table.Row header><Table.Cell><Text value="Name"/></Table.Cell><Table.Cell align="end"><Text value="N"/></Table.Cell></Table.Row>
          <Table.Row><Table.Cell><Text value="A much longer name"/></Table.Cell><Table.Cell align="end"><Text value="12"/></Table.Cell></Table.Row>
        </Table>
        """#
        let result = try renderer.layout(markup: markup)
        let t = texts(result.scene.items)
        #expect(t.map(\.text) == ["Name", "N", "A much longer name", "12"])
        #expect(t[0].origin.x == t[2].origin.x)
        // Right-aligned cells end at the table's right edge.
        #expect(abs(t[1].origin.x + t[1].width - 400) < 0.01)
        #expect(abs(t[3].origin.x + t[3].width - 400) < 0.01)
        #expect(t[0].font.weight == .semibold)
        #expect(result.diagnostics.isEmpty)
    }

    @Test func chartReadsTheExportContentForm() throws {
        let markup = #"<chart content={{ chartType: "bar", xKey: "m", data: [{ m: "Jan", v: 4 }, { m: "Feb", v: 7 }], series: [{ dataKey: "v", label: "Visits", valueSuffix: "%" }] }} />"#
        let result = try renderer.layout(markup: markup)
        let labels = texts(result.scene.items).map(\.text)
        #expect(labels.contains("Jan") && labels.contains("Feb"))
        #expect(labels.contains("0%") && labels.contains("7%"))
        // One series: no legend.
        #expect(!labels.contains("Visits"))
        #expect(result.diagnostics.isEmpty)
    }

    @Test func chartWithoutDataIsAPlaceholder() throws {
        let result = try renderer.layout(markup: #"<chart content={{ chartType: "bar" }} />"#)
        #expect(result.diagnostics.contains { $0.code == .notYetSupported })
    }

    @Test func radioGroupMarksTheSelectedOption() throws {
        let markup = #"<RadioGroup defaultValue="b" options={[{ value: "a", label: "One" }, { value: "b", label: "Two" }]} />"#
        let result = try renderer.layout(markup: markup)
        #expect(texts(result.scene.items).map(\.text) == ["One", "Two"])
        let svg = SVGWriter().svg(result.scene)
        // The selected option has a white center dot.
        #expect(svg.contains("fill=\"#ffffff\""))
    }

    @Test func lucidePrefixReachesAnyLucideIcon() {
        #expect(IconCatalog.icon(named: "lucide:share-2").isKnown)
        #expect(IconCatalog.icon(named: "lucide:share-2").lucideName == "share-2")
    }

    @Test func cardStatusAndActionsBecomeWidgets() throws {
        let result = try renderer.layout(markup: #"""
            <Card status={{ text: "Saved", icon: "check" }} confirm={{ label: "Send", action: { type: "x" } }} cancel={{ label: "Back" }}>
              <Text value="Body"/>
            </Card>
            """#)
        let shown = texts(result.scene.items).map(\.text)
        #expect(shown == ["Saved", "Body", "Back", "Send"])
        let collapsed = try renderer.layout(markup: #"<Card collapsed status={{ text: "Done" }}><Text value="Body"/></Card>"#)
        #expect(texts(collapsed.scene.items).map(\.text) == ["Done"])
    }

    @Test func listViewLimitShowsTheFirstItems() throws {
        let result = try renderer.layout(markup: #"""
            <ListView limit={2}><ListViewItem><Text value="A"/></ListViewItem><ListViewItem><Text value="B"/></ListViewItem><ListViewItem><Text value="C"/></ListViewItem></ListView>
            """#)
        #expect(texts(result.scene.items).map(\.text).joined(separator: " ") == "A B Show more (1)")
    }

    @Test func curveTypesFollowD3() {
        let points = [Point(x: 0, y: 0), Point(x: 10, y: 10), Point(x: 20, y: 0)]
        #expect(ScenePath.curve(points, type: "linear").commands.count == 3)
        // step: two corners per segment, then the last point.
        #expect(ScenePath.curve(points, type: "step").commands.count == 6)
        #expect(ScenePath.curve(points, type: "stepAfter").commands.count == 5)
        // natural and bump pass through every point.
        for type in ["natural", "bumpX", "monotone"] {
            let path = ScenePath.curve(points, type: type)
            guard case .curve(_, _, let end)? = path.commands.last else { Issue.record("\(type) ends without a curve"); continue }
            #expect(end == points[2])
        }
    }

    @Test func tickLabelsAreNice() {
        let axis = Ticks.nice(0, 22.8)
        #expect(axis.ticks == [0, 5, 10, 15, 20, 25])
        #expect(Ticks.format(1250, step: 250) == "1,250")
        #expect(Ticks.format(0.25, step: 0.05) == "0.25")
        #expect(Ticks.format(-10, step: 10) == "\u{2212}10")
    }

    /// A control or badge that cannot shrink says so in every container.
    @Test(arguments: ["Row", "Row wrap", "Col", "Card", "Grid columns={2}"], ["Badge", "Button"])
    func rigidContentReportsLackOfRoom(_ container: String, _ tag: String) throws {
        let name = container.prefix { $0 != " " }
        let markup = "<\(container)><\(tag) label=\"Qualified by three people\"/></\(name)>"
        #expect(try CompositionRenderer(width: 90).layout(markup: markup).diagnostics.contains { $0.code == .overflow })
        #expect(try CompositionRenderer(width: 480).layout(markup: markup).diagnostics.allSatisfy { $0.code != .overflow })
    }
}
