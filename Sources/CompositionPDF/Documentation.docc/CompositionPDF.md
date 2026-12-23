# ``CompositionPDF``

Draw a laid-out widget scene as a one-page vector PDF with CoreGraphics and CoreText.

## Overview

``PDFWriter`` is available on Apple platforms. It draws the `Scene` that CompositionLayout
produced into a PDF page of the scene's size, in points. Text stays text, searchable and
selectable, and is drawn without kerning or ligatures so that every glyph lands where the layout
measured it.

```swift
import CompositionLayout
import CompositionPDF

let result = try CompositionRenderer(width: 480).layout(markup: #"<Card><Text value="Hi"/></Card>"#)
let pdf = try PDFWriter().pdf(result.scene)          // Data
```

Use the faces the layout measured:

| Layout measurer | Writer |
| --- | --- |
| `UIFontMetrics` (default) | `PDFWriter(faces: .ui)` (default): Source Sans 3 and Cascadia Mono from Swift-Fonts, embedded in the PDF |
| `StandardFontMetrics` | `PDFWriter(faces: .standard)`: Helvetica and Courier, which every PDF viewer has |

Pictures keep their pixels, and their alternative text is the text of a tagged figure.

To draw into an existing context, for example a multi-page document, call
``PDFWriter/draw(_:in:)``; the scene's top-left corner is placed at the context's origin with y
pointing down.

## Topics

### Writing PDF
- ``PDFWriter``
