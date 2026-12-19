# ``CompositionSVG``

Write a laid-out widget scene as a static, deterministic SVG document.

## Overview

``SVGWriter`` turns the `Scene` that CompositionLayout produced into SVG text. The document holds
paths, text and clip groups only: no scripts, links, external references or embedded images, so
it is safe to show anywhere SVG is shown.

```swift
import CompositionLayout
import CompositionSVG

let result = try CompositionRenderer(width: 480).layout(markup: #"<Card><Text value="Hi"/></Card>"#)
let svg = SVGWriter().svg(result.scene)
```

Output is deterministic: equal scenes give equal bytes. Numbers are written with at most two
fraction digits, and clip ids are derived from the document's content, so several SVGs can share
one HTML page without clashing ids.

Text keeps the widths the layout measured. The writer names the measured faces in CSS font stacks
(Source Sans 3 and Cascadia Mono by default); a viewer that lacks them falls back to another face
whose widths differ. For pixel-exact output, use CompositionPDF, which embeds the faces, or set
``SVGWriter/sansFamily`` and ``SVGWriter/monoFamily`` to faces the viewer has.

## Topics

### Writing SVG
- ``SVGWriter``
