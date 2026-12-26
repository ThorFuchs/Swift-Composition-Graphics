// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup

/// A widget laid out into a scene, with what could not be drawn as written.
public struct RenderedWidget: Hashable, Sendable {
    /// The drawing.
    public let scene: Scene
    /// What could not be drawn as written, from building and from layout.
    public let diagnostics: [Diagnostic]
    /// The normalized widget tree that was laid out.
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
    /// Colors, type and size scales.
    public var theme: WidgetTheme
    /// Text widths and vertical metrics; use the faces the writer draws. `UIFontMetrics()` follows
    /// the family that ``theme`` names.
    public var measurer: any TextMeasurer
    /// The width available to the widget, in points.
    public var width: Double
    /// Whether the scene starts with the theme's surface color instead of a transparent background.
    public var drawsBackground: Bool
    /// The pictures that `<Image src="asset:ID">` may name. Any other image is drawn as a frame.
    public var assets = LocalAssets()

    /// A renderer with the built-in light theme, the metrics of the theme's family and 480 points of width by default.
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

    /// Lays out a parsed element, such as one from `MarkupParser` or a template.
    public func layout(_ element: MarkupElement) -> RenderedWidget {
        layout(element, checkingWords: false).rendered
    }

    /// Lays out `element` if it has room: no higher than `maximumHeight`, no wider than ``width``, without an
    /// overflow and without a word that is broken because its place is too narrow. Otherwise the result is nil.
    public func layout(_ element: MarkupElement, maximumHeight: Double) -> RenderedWidget? {
        let (rendered, breaksWord) = layout(element, checkingWords: true)
        let fits = rendered.scene.size.height <= maximumHeight.rounded(.up) && rendered.scene.size.width <= width.rounded(.up)
        return fits && !breaksWord && !rendered.diagnostics.contains { $0.code == .overflow } ? rendered : nil
    }

    private func layout(_ element: MarkupElement, checkingWords: Bool) -> (rendered: RenderedWidget, breaksWord: Bool) {
        var builder = WidgetBuilder(assets: assets)
        let widget = builder.build(element, path: element.canonicalName)
        var measurer = measurer, family = UIFontMetrics.Family.sourceSans3
        if let metrics = measurer as? UIFontMetrics {
            family = metrics.family ?? UIFontMetrics.Family(rawValue: theme.fontFamily) ?? .sourceSans3
            measurer = UIFontMetrics(family: family)
        }
        let engine = LayoutEngine(theme: theme, measurer: measurer, assets: assets)
        engine.checksWords = checkingWords
        let natural = engine.measure(widget, width)
        let style = engine.style(widget)
        let sceneWidth = style.width != nil || style.maxWidth != nil || engine.isRigid(widget) ? natural.width : max(natural.width, width)
        let height = engine.measure(widget, sceneWidth).height
        let size = Size(width: sceneWidth.rounded(.up), height: height.rounded(.up))
        let items = engine.place(widget, in: Rect(x: 0, y: 0, width: sceneWidth, height: height))
        var scene = Scene(size: size, background: drawsBackground ? theme.surface : nil, items: items)
        scene.sansFamily = family
        return (RenderedWidget(scene: scene, diagnostics: builder.diagnostics + engine.diagnostics, widget: widget), engine.breaksWord)
    }
}
