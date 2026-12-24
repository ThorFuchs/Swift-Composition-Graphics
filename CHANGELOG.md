# Changelog

## Unreleased

## 0.4.0 - 2026-12-24

SVG output differs from 0.3.0 for tables with `rowSpan` and for headings with `colSpan` in more than one
header row, so `CompositionDiagramEngine.engineVersion` changes.

### Changed

- Platform packages are accepted up to their next major version. An app can use Swift-Styles 0.2 with this
  package.

### Added

- `DataTable`: a document of the `composition` language with a `table` in place of a `profile`. Columns
  have a type (text, number, integer, percent, currency, date, time, boolean), rows and columns have nested
  headings, and a value that does not fit its column is an error with its JSON pointer.
  Two documents in `Examples/Tables`.
- `rowSpan` on table cells. Rules leave out the columns of a cell that goes on below them.

## 0.3.0 - 2026-12-23

An app that switches over `SceneItem` or `Widget.Kind` has to handle their new cases, and SVG output
differs from 0.2.0.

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

- `LocalAssets`: PNG images and static vector graphics that the app hands over, for
  `CompositionRenderer.assets` and `CompositionDiagramOptions.assets`, and `composition-render --asset`.
  Requests and `<Image src="asset:ID">` draw them; nothing is fetched (#18).
- `SceneItem.image`: SVG embeds the PNG once, PDF draws it (#18).
- `CompositionDiagramOptions.engineVersion`: with assets, the registered engine version holds their
  fingerprint, so that caches keyed by it stay right (#18).
- `Overlay`, `OverlayItem` and `Shape` in widget markup (#19).
- `AssetBindings.all`.
- `Reports/R0/qualification.json`: for each original, what was found in its drawings, with digests that
  Linux and Apple tests compare (#21).

### Changed

- `composition.freeform` draws overlays at their positions and lines, polygons, polylines, paths, ellipses and
  rectangles with their geometry, instead of columns and placeholders. `align` of a row is horizontal (#19).
- Every run of SVG text states its measured width (`textLength`), so that a viewer without the fonts
  does not run it past a card's edge. `SVGWriter.fitsText` turns it off (#20).
- Built-in themes: `tertiary`, `warning`, `caution` and `danger` are darker in light, and `secondary`,
  `tertiary`, `danger`, `info` and `discovery` lighter in dark, so that text in them reaches a contrast of
  4.5:1, also on a soft badge (#17).
- Text on a solid badge or button is near-black or white, whichever contrasts more (#17).

### Fixed

- A badge, button or wrapped row wider than its place is reported as `overflow` in every container (#21).
- `side-by-side` with `equalWidth` and horizontal `before-after` draw both panels equally wide (#17).
