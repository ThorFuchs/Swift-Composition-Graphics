# Changelog

## Unreleased

These changes need a new minor version: an app that switches over `SceneItem` has to handle its new
case, and SVG output differs from 0.2.0.

### Added

- `Examples/Catalog/R0/readiness.json`, a measured inventory of what each of the 87 R0 examples
  draws, and the examples that need no asset as separate requests (#16).
- `CompositionDrawing.limitations` and `ProfileTemplates.Result.limitations`: the parts of a request
  that were drawn as a placeholder or approximated (#16).
- `CompositionOutlines` with `TextOutliner`, `CompositionDiagramOptions.svgTextOutliner` and
  `composition-render --outlines`: SVG text as glyph paths (#20).
- `SceneItem.labeled`, a group with an accessible name (#20).
- Visual answers in `Examples/Catalog/Answers`: seven explanatory graphics with sources and drawings (#17).
- `Examples/Catalog/R0/tier-sets.json` and asset-free variants of the Advanced requests of
  `side-by-side` and `before-after` (#17).
- `RGBA.contrast(with:)`.

### Changed

- Every run of SVG text states its measured width (`textLength`), so that a viewer without the fonts
  does not run it past a card's edge. `SVGWriter.fitsText` turns it off (#20).
- Built-in themes: `tertiary`, `warning`, `caution` and `danger` are darker in light, and `secondary`,
  `tertiary`, `danger`, `info` and `discovery` lighter in dark, so that text in them reaches a contrast of
  4.5:1, also on a soft badge (#17).
- Text on a solid badge or button is near-black or white, whichever contrasts more (#17).

### Fixed

- `side-by-side` with `equalWidth` and horizontal `before-after` draw both panels equally wide (#17).
