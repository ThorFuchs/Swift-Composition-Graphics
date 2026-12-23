# ``CompositionLayout``

Lay out widget markup with a deterministic flexbox subset and describe the result as a vector scene.

## Overview

``CompositionRenderer`` takes widget markup, or an element that CompositionMarkup already parsed,
and returns a ``RenderedWidget``: the ``Scene`` to draw, the normalized ``Widget`` tree and the
``Diagnostic`` notes about anything that was not drawn as written.

```swift
import CompositionLayout

let renderer = CompositionRenderer(theme: .light, width: 480)
let result = try renderer.layout(markup: """
<Card size="sm">
  <Row gap={2}><Icon name="calendar"/><Title value="Quarterly review" size="sm"/></Row>
  <Caption value="Thursday, 10:00 · Room 4B"/>
</Card>
""")
result.scene.size          // the widget's size in points
result.diagnostics         // [] when everything was drawn as written
```

Pass the scene to CompositionSVG's `SVGWriter` or CompositionPDF's `PDFWriter` to get a file.

The module needs only Foundation and gives identical results on Linux, Apple platforms and
WebAssembly: text is measured with an injected ``TextMeasurer``, by default ``UIFontMetrics``,
which holds the advance widths of the Source Sans 3 and Cascadia Mono faces that Swift-Fonts
ships. Nothing is fetched, evaluated or run.

### How a widget is drawn

1. **Normalize.** Both dialects become one ``Widget`` tree. Tag names are canonical, text becomes
   inline Markdown runs, ChatKit container props such as a card's `confirm` become child widgets,
   and template code is reported.
2. **Measure.** Each widget reports its smallest width (the longest word or rigid child) and its
   size for an offered width. Rows shrink children towards their smallest widths and share free
   space by `flex`.
3. **Place.** Containers place children along their axis with gap, alignment and justification;
   grids and tables share column widths.
4. **Draw.** Each widget emits ``SceneItem`` values: filled and stroked ``ScenePath`` shapes,
   ``SceneText`` runs with their measured widths, pictures and clip groups.

The same markup, theme, width and measurer always give the same scene.

## Topics

### Essentials
- <doc:WidgetReference>
- <doc:StylingAndUnits>
- <doc:ChartsAndTables>
- <doc:LocalPictures>
- <doc:OverlaysAndShapes>
- ``CompositionRenderer``
- ``RenderedWidget``

### Widgets and diagnostics
- ``Widget``
- ``Diagnostic``

### Pictures
- ``LocalAssets``

### Theme
- ``WidgetTheme``
- ``Appearance``
- ``RGBA``

### Scene
- ``Scene``
- ``SceneItem``
- ``ScenePath``
- ``SceneText``
- ``Stroke``
- ``SceneImage``
- ``Point``
- ``Size``
- ``Rect``
- ``EdgeInsets``

### Text
- ``TextMeasurer``
- ``UIFontMetrics``
- ``StandardFontMetrics``
- ``FontSpec``
- ``FontWeight``
- ``InlineRun``
- ``InlineMarkdown``
- ``LineBreaker``
- ``TextBlock``
- ``LaidLine``
- ``LineFragment``

### Icons and charts
- ``IconCatalog``
- ``Ticks``
