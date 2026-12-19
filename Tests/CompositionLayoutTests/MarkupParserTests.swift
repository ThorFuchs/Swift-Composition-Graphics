// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Testing

@Suite struct MarkupParserTests {
    @Test func parsesChatKitSpelling() throws {
        let root = try MarkupParser.parse(#"<Card size="md"><Text value="Hi" weight="semibold"/><Table.Row/></Card>"#)
        #expect(root.canonicalName == "card")
        #expect(root["size"] == .string("md"))
        #expect(root.children.count == 2)
        #expect(root.children[0].element?["value"]?.string == "Hi")
        #expect(root.children[1].element?.canonicalName == "table-row")
    }

    @Test func parsesExportDialect() throws {
        let root = try MarkupParser.parse("""
        <box padding={{ x: 4, y: 2 }} gap={3} border={{ color: "subtle", size: 1 }}>
          <text size="sm">Hello **world**</text>
          <icon name=eye />
        </box>
        """)
        #expect(root.canonicalName == "box")
        #expect(root["gap"] == .number(3))
        #expect(root["padding"]?.literal?["x"] == .number(4))
        #expect(root["border"]?.literal?["color"]?.string == "subtle")
        guard case .element(let icon) = root.children[1] else { Issue.record("no icon"); return }
        #expect(icon["name"] == .string("eye"))
        guard case .element(let text) = root.children[0] else { Issue.record("no text"); return }
        #expect(text.children == [.text("Hello **world**")])
    }

    @Test func keepsExpressionsUnevaluated() throws {
        let root = try MarkupParser.parse(#"<text weight={i === 3 ? "bold" : "normal"}>{count} items{" "}</text>"#)
        #expect(root["weight"] == .expression(#"i === 3 ? "bold" : "normal""#))
        #expect(root["weight"]?.literal == .code(#"i === 3 ? "bold" : "normal""#))
        #expect(root.children == [.expression("count"), .text(" items"), .text(" ")])
    }

    @Test func readsMarkupInAttributes() throws {
        let root = try MarkupParser.parse(#"<list marker={<icon name="check"/>}><list-item>A</list-item></list>"#)
        guard case .markup(let nodes)? = root["marker"] else { Issue.record("no markup"); return }
        #expect(nodes.first?.element?.canonicalName == "icon")
    }

    @Test func decodesEntities() throws {
        #expect(MarkupEntities.decode("a &amp; b &lt;c&gt; &#39;d&#x27; &mdash; &unknown;") == "a & b <c> 'd' \u{2014} &unknown;")
        let root = try MarkupParser.parse(#"<text value="Tom &amp; Jerry"/>"#)
        #expect(root["value"]?.string == "Tom & Jerry")
    }

    @Test func reportsStrictErrorsWithLocation() {
        func code(_ source: String) -> MarkupError.Code? {
            do { _ = try MarkupParser.parse(source); return nil } catch { return error.code }
        }
        #expect(code("") == .empty)
        #expect(code("hello") == .expectedElement)
        #expect(code("<box><text>a</box>") == .closeMismatch)
        #expect(code("<box>") == .unclosedElement)
        #expect(code(#"<box gap={1} gap={2}/>"#) == .duplicateAttribute)
        #expect(code("<box/> trailing") == .trailingContent)
        #expect(code("<box>a < b</box>") == .unclosedElement || code("<box>a < b</box>") == nil)
        do {
            _ = try MarkupParser.parse("<box>\n  <row>\n  </col>\n</box>")
            Issue.record("expected an error")
        } catch {
            #expect(error.code == .closeMismatch)
            #expect(error.location.line == 3)
            #expect(error.location.column == 3)
        }
    }

    @Test func boundsDepth() {
        let deep = String(repeating: "<box>", count: 80) + String(repeating: "</box>", count: 80)
        #expect(throws: MarkupError.self) { try MarkupParser.parse(deep) }
        let limits = MarkupLimits(maximumScalars: 10)
        #expect(throws: MarkupError.self) { try MarkupParser.parse("<box></box>   ", limits: limits) }
    }

    @Test func splitsMarkdownAndWidgets() {
        let text = """
        Here is a summary:

        <box padding={2}><text>Inside</text></box>
        </box>
        ```
        <box>in a fence stays code</box>
        ```
        <box>broken
        And more text.
        """
        let segments = MarkupParser.split(text)
        #expect(segments.count == 3)
        guard case .widget(let element, let source) = segments[1] else { Issue.record("no widget"); return }
        #expect(element.canonicalName == "box")
        #expect(source == "<box padding={2}><text>Inside</text></box>")
        guard case .markdown(let tail) = segments[2] else { Issue.record("no tail"); return }
        #expect(tail.contains("in a fence stays code"))
        #expect(tail.contains("<box>broken"))
        #expect(!tail.hasPrefix("\n</box>"))
    }

    @Test func readsLiterals() {
        let value = MarkupLiteral.parse("{ label: 'A', items: [1, 2.5, -3,], 'quoted key': `tmpl`, flag: true, none: null, // note\n }")
        #expect(value["label"] == .string("A"))
        #expect(value["items"] == .array([.number(1), .number(2.5), .number(-3)]))
        #expect(value["quoted key"] == .string("tmpl"))
        #expect(value["flag"] == .bool(true))
        #expect(value["none"] == .null)
        #expect(MarkupLiteral.parse("`a ${b}`") == .code("`a ${b}`"))
        #expect(MarkupLiteral.parse("{ label }")["label"] == .code("label"))
    }
}
