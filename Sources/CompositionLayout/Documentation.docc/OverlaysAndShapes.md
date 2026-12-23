# Overlays and shapes

Place widgets at exact positions, and draw lines, polygons and paths.

## Overview

`Overlay`, `OverlayItem` and `Shape` belong to this engine; ChatKit has no such tags. The profile
`composition.freeform` is drawn with them.

```html
<Overlay width={200} height={120}>
  <OverlayItem x={10} y={20}><Shape kind="ellipse" width={80} height={80}/></OverlayItem>
  <OverlayItem x={60} y={20}><Shape kind="ellipse" width={80} height={80}/></OverlayItem>
  <OverlayItem x={30} y={104}><Text value="Shared context" size="sm"/></OverlayItem>
</Overlay>
```

| Tag | Attributes and behavior |
| --- | --- |
| `Overlay` | `width` and `height`. Children are drawn in order, later ones on top. What reaches past the edge is still drawn and noted as `overflow`; `clip` cuts it. |
| `OverlayItem` | `x` and `y` from the overlay's top-left corner, and one child. A child without a position is at 0, 0. |
| `Shape` | `kind`, its geometry, `color` (outline, default secondary), `strokeWidth` (default 1.5, 0 for none), `fill` (default none), `alt`. |

| `kind` | Geometry |
| --- | --- |
| `line`, `polyline` | `points="0,0 40,30"` |
| `polygon` | `points`, at least three; closed |
| `path` | `d`: SVG path data, all commands, absolute and relative |
| `ellipse` | `width`, `height`; the outline stays inside |
| `rectangle` | `width`, `height`, `cornerRadius`; the outline stays inside |

Coordinates are points. In an overlay they count from the item's position, also when they are negative.
In a row, column or grid a shape takes the room from its origin to its farthest point, and more on the
other side when it has negative coordinates. An outline is centered on its line, so half its width may
lie outside that room. A shape whose geometry cannot be read is a placeholder, noted as
`notYetSupported`.
