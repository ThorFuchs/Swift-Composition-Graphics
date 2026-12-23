# ``CompositionOutlines``

Draw the text of a scene as glyph paths, for an SVG that looks the same in every viewer.

## Overview

An SVG from CompositionSVG names its fonts but does not embed them. ``TextOutliner`` replaces the
text of a scene with the outlines of the faces the layout measured, Source Sans 3 and Cascadia
Mono from Swift-Fonts.

```swift
import CompositionLayout
import CompositionOutlines
import CompositionSVG

let result = try CompositionRenderer(width: 480).layout(markup: #"<Card><Text value="Hi"/></Card>"#)
let svg = SVGWriter().svg(TextOutliner().outlined(result.scene))
```

With the diagram engine, set `CompositionDiagramOptions.svgTextOutliner`; its PDF keeps text.

Outlines have a price. The text can no longer be selected or searched, although each run keeps its
words as an `aria-label`, and the file grows: the example in `Tests/TextFit` grows from 7 to 107 KB,
or 35 KB compressed. Characters the faces do not have, such as emoji or Chinese, stay text;
``TextOutliner/uncovered(in:)`` lists them.

The module needs Swift-Typography and is empty on WebAssembly.

## Topics

### Outlining text
- ``TextOutliner``
