# ``CompositionDiagrams``

Widget markup and R0 composition requests as Swift-DiagramKit engines, for Swift-Diagrams.

![Two cards side by side with the gains and costs of two options](two-options-640)

## Overview

Explain something with a picture: options side by side, steps, decisions, numbers with their chart. See
<doc:VisualAnswers> for complete examples.

Swift-Diagrams draws every diagram language through one protocol, `DiagramEngine`, and one
registry. This module adapts the composition engine to it, in two languages:

| Language | Fence | Files | Source |
| --- | --- | --- | --- |
| ``DiagramKit/DiagramLanguage/widget`` | `widget` | `*.widget` | one widget in ChatKit or export spelling |
| ``DiagramKit/DiagramLanguage/composition`` | `composition` | `*.composition.json` | an R0 composition request |

```swift
import CompositionDiagrams
import DiagramKit

let registry = try DiagramRegistry(CompositionDiagramEngine.registrations)
let artwork = try await registry.render(DiagramRequest(
    language: .widget,
    source: #"<Card size="sm"><Title value="Quarterly review"/><Badge label="Confirmed" color="success"/></Card>"#,
    appearance: .dark))
artwork.pdf      // one vector PDF page with embedded Source Sans 3
artwork.svg      // the same drawing as static SVG
```

### How requests are read

- **Widget markup** is parsed strictly: the source is exactly one widget. The request's
  `chartSize` width sets the width it is laid out in, else
  ``CompositionDiagramOptions/defaultWidth`` (480 points). The widget takes the height it needs.
- **Composition requests** are admitted by the strict codec, lowered by their profile template
  and laid out in the width of their frame. Assets come from
  ``CompositionDiagramOptions/assets``. One that is only bound in
  ``CompositionDiagramOptions/bindings`` is a framed placeholder, and an unknown one is an error.
- **Appearance** picks ``CompositionDiagramOptions/lightTheme`` or
  ``CompositionDiagramOptions/darkTheme``; a theme can come from design tokens with
  CompositionTokens.
- **`idPrefix`** starts every id in the SVG; it must be 1 to 64 ASCII letters, digits, `-` or
  `_`, starting with a letter.

### Pictures

The app reads the files; the engine never opens or fetches anything.

```swift
var options = CompositionDiagramOptions()
try options.assets.addImage("portrait", png: portraitData)
try options.assets.addGraphic("trend", svg: trendSource)
let registry = try DiagramRegistry(CompositionDiagramEngine.registrations(options: options))
```

A request names them by `assetID` and `kind`, a widget as `<Image src="asset:portrait"/>`. The engine
version of these registrations holds a fingerprint of the content, so a cache does not show an old
picture after an ID got a new one. ``CompositionDrawing/limitations`` says whether a frame stands in.

### Errors

A source that does not parse or is not admitted throws `DiagramError.parse` with a message and,
where known, the line, column and UTF-16 offset. Request errors name their stage, code and JSON
pointer, such as `schema required at /input/title`. A source over the limit throws
`DiagramError.tooLong`.

### Platforms

``CompositionDiagramEngine/drawing(for:options:)`` lays out and writes SVG on every platform,
including Linux and WebAssembly. Artwork needs a PDF, which CompositionPDF draws with
CoreGraphics, so ``CompositionDiagramEngine/artwork(for:options:)`` and the engine's `render`
produce artwork on Apple platforms only.

## Topics

### Examples
- <doc:VisualAnswers>

### Engine
- ``CompositionDiagramEngine``
- ``CompositionDiagramOptions``
- ``CompositionDrawing``
