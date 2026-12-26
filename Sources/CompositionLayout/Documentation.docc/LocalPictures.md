# Local pictures

Hand images and vector graphics to the renderer, and draw them by ID.

## Overview

Nothing is ever loaded by the renderer. The caller reads the bytes and adds them to ``LocalAssets``;
markup names them as `src="asset:ID"`.

```swift
var assets = LocalAssets()
try assets.addImage("portrait", png: portraitData)
try assets.addGraphic("chart", svg: chartSource)

var renderer = CompositionRenderer(width: 480)
renderer.assets = assets
let result = try renderer.layout(markup: """
<Row><Image src="asset:portrait" alt="Ada at her desk" width={72} height={72} fit="cover" radius="full"/>
<Image src="asset:chart" alt="Sales by quarter"/></Row>
""")
```

An image keeps its proportions. With one of `width` and `height` the other follows, and with neither it
has its natural size: a point per pixel, or the units of the graphic. With both, `fit="contain"` (the
default) shows it whole and centered and `fit="cover"` fills the frame and cuts what is outside.
`alt` becomes the accessible name in SVG and the alternative text of a tagged figure in PDF.

A drawing of another renderer, such as a chart with its text, goes in with
``LocalAssets/addDrawing(_:pdf:svg:png:size:)``. It is not converted: a PDF shows its PDF page, and an SVG shows its SVG
as an image of its own, in which nothing runs and nothing is loaded. It counts as a `graphic`.

The files are checked, not changed. A PDF has to open without a password and to have exactly one page; its visible part is
drawn the way a reader shows it. Off Apple platforms only its beginning and end are checked. An SVG has to be well-formed
and to state its size with a `viewBox` or with `width` and `height`. Scripts, event attributes and any reference
to another file or address are refused. Links in an `a` stay, because nothing follows them on its own.

The text of an SVG is drawn with the fonts of whoever opens it. Give the font as a `data:` URL in the SVG, or use the PDF
where the text has to look the same everywhere. A `foreignObject` is shown by browsers only.

An ID without an asset, or a `kind` (`image` or `graphic`) that does not match, leaves a neutral frame
and the note `imageNotLoaded`. An address on the network or a `data:` URL is always such a frame.

### What is admitted

| | Admitted | Refused |
| --- | --- | --- |
| Images | PNG in every color type and depth, interlaced or not. Structure, checksums, size and pixel data are checked. | other formats, animation, damaged or cut files |
| Graphics | a ``Scene``, or a static SVG of `svg`, `g`, `rect`, `circle`, `ellipse`, `line`, `polyline`, `polygon` and `path` with plain fills, strokes, opacities and transforms | text, images, `use`, styles, gradients, patterns, clips, `evenodd`, opacity on a group, scripts, event attributes and any reference |

Text, times and camera data in a PNG are left out of the drawing. An SVG is converted to shapes, so
none of its markup reaches the output. What the converter cannot draw it refuses with
``LocalAssets/Failure``; it never leaves out a part in silence.

The defaults of ``LocalAssets/Limits`` are 256 assets, 8 MB each and 32 MB together, 8 megapixels an
image and 4,096 items a graphic. Graphics may add 65,536 items to one drawing, however often it repeats
them; further ones are frames with the note `imageNotLoaded`. An image is embedded once per drawing.

### Caches

Two sets of assets can draw the same source differently. ``LocalAssets/fingerprint`` identifies the
content, whatever the order of adding; put it in every cache key. The DiagramKit adapter in
CompositionDiagrams does that in its engine version.

## Topics

- ``LocalAssets``
- ``SceneImage``
- ``SceneDrawing``
