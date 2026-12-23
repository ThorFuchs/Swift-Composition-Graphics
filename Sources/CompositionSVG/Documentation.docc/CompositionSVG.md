# ``CompositionSVG``

Write a laid-out widget scene as a static, deterministic SVG document.

## Overview

``SVGWriter`` turns the `Scene` that CompositionLayout produced into SVG text. The document holds
paths, text, clip groups and embedded PNG images only: no scripts, links or external references, so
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

## Text and fonts

The writer names the measured faces in CSS font stacks, Source Sans 3 and Cascadia Mono by
default, and embeds no font. Each run of text also states the width the layout measured
(`textLength`). A viewer without the faces fits its own font into that width, so the text looks
narrower or wider but does not run past a card's edge. ``SVGWriter/fitsText`` turns this off.

| Viewer without the faces | Result |
| --- | --- |
| Chromium, Inkscape 1.2 | Fits the replacement font into the measured width |
| librsvg 2.58 | Ignores `textLength`; a wider replacement font can still be clipped |

Choose by where the drawing goes:

| Need | Use |
| --- | --- |
| Selectable text, small files | The default |
| The same picture in every viewer | `TextOutliner` from CompositionOutlines, which draws the glyphs as paths |
| Print, or selectable text with the right font | CompositionPDF on Apple platforms, which embeds the faces |

Set ``SVGWriter/sansFamily`` and ``SVGWriter/monoFamily`` when the viewer has the faces under
another name.

## Topics

### Writing SVG
- ``SVGWriter``
- ``TextOutlining``
