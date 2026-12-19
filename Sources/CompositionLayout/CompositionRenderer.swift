// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup

/// A widget laid out into a scene, with what could not be drawn as written.
public struct RenderedWidget: Hashable, Sendable {
    public let scene: Scene
    public let diagnostics: [Diagnostic]
    public let widget: Widget
}

/// Lays out widget markup natively: parse, normalize, measure, place, emit a vector scene.
///
/// ```swift
/// let renderer = CompositionRenderer(theme: .light, width: 480)
/// let result = try renderer.layout(markup: #"<Card><Title value="Hello"/></Card>"#)
/// let svg = SVGWriter().svg(result.scene)
/// ```
public struct CompositionRenderer: Sendable {
    public var theme: WidgetTheme
    public var measurer: any TextMeasurer
    /// The width available to the widget, in points.
    public var width: Double
    /// Whether the scene starts with the theme's surface color instead of a transparent background.
    public var drawsBackground: Bool

    public init(theme: WidgetTheme = .light, measurer: any TextMeasurer = UIFontMetrics(), width: Double = 480, drawsBackground: Bool = false) {
        self.theme = theme
        self.measurer = measurer
        self.width = width
        self.drawsBackground = drawsBackground
    }

    /// Parses strict markup and lays it out.
    public func layout(markup: String) throws(MarkupError) -> RenderedWidget {
        layout(try MarkupParser.parse(markup))
    }

    public func layout(_ element: MarkupElement) -> RenderedWidget {
        var builder = WidgetBuilder()
        let widget = builder.build(element, path: element.canonicalName)
        let engine = LayoutEngine(theme: theme, measurer: measurer)
        let natural = engine.measure(widget, width)
        let style = engine.style(widget)
        let sceneWidth = style.width != nil || style.maxWidth != nil || engine.isRigid(widget) ? natural.width : max(natural.width, width)
        let height = engine.measure(widget, sceneWidth).height
        let size = Size(width: sceneWidth.rounded(.up), height: height.rounded(.up))
        let items = engine.place(widget, in: Rect(x: 0, y: 0, width: sceneWidth, height: height))
        let scene = Scene(size: size, background: drawsBackground ? theme.surface : nil, items: items)
        return RenderedWidget(scene: scene, diagnostics: builder.diagnostics + engine.diagnostics, widget: widget)
    }
}
