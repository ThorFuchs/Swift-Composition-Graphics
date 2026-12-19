# Widget engine (waves W1 to W4)

Date: 2026-12-19. Decision (Thorsten): **widget markup first, profiles as templates.** The
JSX-like widget markup that conversation exports contain, following the public ChatKit widget
vocabulary, is the engine's input language. The 29 R0 profiles become templates that produce the
same widget tree (wave W3). The 16 R0 freeform node kinds are absorbed by the widget vocabulary.

## Pipeline

```text
widget markup ──► CompositionMarkup ──► CompositionLayout ─────────────────► CompositionSVG
 (ChatKit or       strict parser or      widget tree → measure → place          static SVG
  export dialect)  Markdown splitter     → Scene (paths, text, clip groups)  ─► CompositionPDF
                                                                                 vector PDF (Apple)
```

- **CompositionMarkup** (Foundation only): `MarkupParser.parse` is strict: one root, complete
  consumption, unique attribute names, errors with line and column, bounded size, depth and node
  count. `MarkupParser.split` is the tolerant reader for Markdown answers: widgets start where a
  known root tag opens a line outside a code fence; anything that does not parse stays Markdown.
  `MarkupLiteral` reads object and array literals (`padding={{ x: 4 }}`) as data. Expressions are
  never evaluated. Ported from the chat-library reader (`WidgetMarkup`, `WidgetLiteral`).
- **CompositionLayout** (Foundation only): normalizes both spellings to one widget tree, resolves
  the theme (semantic colors, primitives, CSS colors, `{ light, dark }`, type, radius and control
  scales), lays out with a deterministic flexbox subset (gap, padding, margin, align incl. baseline,
  justify, wrap, flex growth, shrink to the longest word, fixed, fractional, min and max sizes,
  aspect ratio, equal-column grids with spans), breaks lines over inline Markdown runs with
  `truncate` and `maxLines`, and emits a `Scene`. Text widths always come from an injected
  `TextMeasurer`; the default `UIFontMetrics` holds the advance widths of Source Sans 3 (seven
  faces) and Cascadia Mono from Swift-Fonts, generated from the font files by
  `Tools/build_ui_metrics.py`, so layout is identical on Linux, Apple platforms and WebAssembly.
  `StandardFontMetrics` (Adobe's Helvetica widths) remains available.
- **CompositionSVG**: static SVG, no scripts or links, deterministic bytes, content-derived clip ids.
- **CompositionPDF**: one vector PDF page with CoreGraphics and CoreText, real text in the faces
  the layout measured, kerning and ligatures off so advances match: by default the Swift-Fonts
  files themselves (embedded in the PDF), or Helvetica and Courier with `PDFWriter(faces: .standard)`.
- **CompositionTokens**: the widget theme as W3C design tokens (DTCG 2025.10), read with
  Swift-DesignTokens' resolver. Paths `widget.text.*`, `widget.status.*`, `widget.surface.*`,
  `widget.border.*`, `widget.chart.*`, `widget.hue.*` and `widget.font.{sans,mono}`; an
  `appearance` modifier with contexts `light` and `dark` selects the appearance; absent paths keep
  the built-in values. `Themes/widget.resolver.json` is the built-in theme in this form and
  resolves back to it exactly (tested), so a designer can start from it. `widget.font.*` is
  carried on the theme only: layout and output use the faces whose metrics the engine has.
- **composition-render**: command-line tool, `composition-render [--width N] [--dark]
  [--tokens RESOLVER.json] [--background] [--pdf OUT] [--diagnostics] FILE`; `--export-tokens`
  prints the built-in theme as a resolver document. `--corpus PATH…` lays out every widget in
  Markdown, text and JSON files (such as an export's `conversations.json`) and prints counts only:
  tags, diagnostic codes, placeholders, unknown tags and icons, layout time. No content is printed.

## Swift-Diagrams adapter (W4)

`CompositionDiagrams` makes the engine a Swift-DiagramKit `DiagramEngine` in two languages:
`widget` (fence `widget`, files `*.widget`, one widget; `chartSize` width sets the layout width,
default 480 pt) and `composition` (fence `composition`, files `*.composition.json`, an R0 request
laid out in its frame's width). `CompositionDiagramEngine.registrations` registers both. Artwork
is the PDF of CompositionPDF and the SVG of CompositionSVG, drawn off the main actor and cached
like the Plot engine; `drawing(for:options:)` gives the SVG on every platform. Parse and
admission errors become `DiagramError.parse` with line, column and UTF-16 offset. Swift-Diagrams
adds both registrations to `standardRegistrations` once a tag of this package exists.

## Reference

The language and every tag and attribute are documented in the DocC catalogues:
[the widget markup language](../Sources/CompositionMarkup/Documentation.docc/WidgetMarkupLanguage.md),
[widget reference](../Sources/CompositionLayout/Documentation.docc/WidgetReference.md),
[styling and units](../Sources/CompositionLayout/Documentation.docc/StylingAndUnits.md) and
[charts and tables](../Sources/CompositionLayout/Documentation.docc/ChartsAndTables.md).

## Coverage (W1, W2a and W2d)

| Group | Drawn natively |
| --- | --- |
| Layout | `box`, `row`, `col`, `card`, `listview`, `list-item`, `form`, `grid`, `grid-item`, `list` (bullets or a `marker`), `spacer`, `divider`, `transition` |
| Text | `text`, `title`, `caption`, `label`, `markdown`, inline `**bold**`, `*italic*`, `` `code` ``, `~~strike~~`, links (drawn, never followed), `-` bullets, `#` headings |
| Content | `badge` (soft, solid, outline, pill), `icon` (all 63 ChatKit names plus the Lucide names seen in exports, 218 shapes), `image` (a neutral frame: images are never fetched) |
| Tables (W2a) | `table` with `table-row`/`Table.Row` and `table-cell`/`Table.Cell` (also `thead`, `tbody`, `tfoot`, `tr`, `td`, `th`): shared column widths (natural widths grown to fill, shrunk towards each column's minimum), `header` rows, `align`, `vAlign`, `colSpan`, rules between rows |
| Charts (W2a) | `chart` in both forms (export `content={{…}}` and ChatKit props): bar (grouped and stacked by `stack`, negative values), line (monotone curve with points) and area; nice y ticks with a shared `valueSuffix`, thinned x labels, `xAxisLabel`, `yAxisMin`/`yAxisMax`, legend, `meta` title, description and footer |
| ChatKit props (W2d) | `Basic` root; card `size` (sm 360, md 480, lg 640 pt as largest width, `full`), `status` (icon or favicon frame and text above the card), `confirm`/`cancel` as a footer row of buttons, `collapsed` (only the status); list view `limit` (first items and a "Show more" line) and `status`; `ListViewItem` as a centered row; `flush` dividers reaching the card's edges; `minLines`; button `iconSize`; `lucide:<name>` icons; borders on single edges (`top`, `right`, `bottom`, `left`, `x`, `y`); border styles `double`, `groove`, `ridge`, `inset`, `outset` drawn solid; `wrap-reverse` as `wrap`; `inputType="password"` masked; disabled radio options |
| Charts (W2d) | `curveType` (d3's `linear`, `natural`, `step`, `stepBefore`, `stepAfter`, `basis`, `basisOpen`, `bumpX`, `bumpY`, `monotone`; closed types drawn open), stacked lines and areas by `stack`, `xAxis.hide`, `xAxis.labels`, `barGap`, `barCategoryGap` |
| Archived controls | `button`, `checkbox`, `select`, `input`, `textarea`, `date-picker`, `radio-group` (from `options` or `<radio>` children) and `segmented-control` in their saved state |
| Placeholders | inline `svg`, `Entity` |

Not drawn yet, with a diagnostic: table `rowSpan` and `colSize`, flush images, per-subtree
`theme`. The reference for ChatKit's props is the SDK source: `chatkit/widgets.py` in
openai/chatkit-python and `packages/chatkit/types/widgets.d.ts` in openai/chatkit-js.

Nothing is dropped silently: unknown tags, template expressions, unknown icons, images, overflow
and truncation produce `Diagnostic` values with the widget's path.

## Profiles as templates (W3)

`CompositionTemplates` lowers an admitted R0 request (`CompositionCore`) to a widget tree in
ChatKit's spelling, so a profile is a recipe on the same engine that draws chat widgets:

- `ProfileTemplates.lower(_:)` returns the `MarkupElement`, the same tree written as widget markup,
  the frame width and notes on what the template could not show as asked. Effective parameters come
  from the registry's schema defaults.
- Components draw as framed panels inside composites; slots nest up to 8 levels. The frame's
  `padding` and the style `variant` (`plain`, `outlined`, `filled`) shape the outer box.
- Templates compute only what a profile names: delta (absolute or relative), difference, progress
  fraction, checklist summary, scorecard delta. Small multiples pass the explicit domain to every
  panel. Assets are placeholder frames with their alternative text; images are never fetched.
- `NumberText` formats `decimal`, `integer`, `percent`, `scientific`, `compact` and `currency`
  deterministically, without platform locale data (`de`, `fr` and similar locales use a decimal comma).
- Freeform rows, columns, grids, text, dividers, spacers, rectangles, ellipses, images, graphics and
  components are drawn; overlays draw as a column and lines, polygons, polylines and paths as
  placeholders, with a note.
- `composition-render --request FILE` draws one request (`--markup` prints its widget markup);
  `composition-render --specimens Examples/Catalog/R0/specimens.json OUTDIR` writes the gallery.
- `SpecimenTests`: all 87 specimens lower and lay out without warnings, their markup round-trips
  to the same drawing, and the advanced tier of every profile is compared with `Golden/Specimens/`.

## Qualification

- `Tests/CompositionLayoutTests/Widgets`: synthetic widgets in both spellings, drawn at 480 pt in
  light and dark and compared byte for byte with `Golden/` (`UPDATE_GOLDEN=1 swift test` rewrites).
- Parser, literal, layout, color and icon unit tests; on Apple platforms a PDF test and a check
  that CoreText's advances for the bundled Source Sans 3 and Cascadia Mono files (and for
  Helvetica) match the layout's metrics.
- CI: Linux debug and release, macOS tests, iOS Simulator build, WebAssembly build, and checks
  that the generated icons (`Tools/build_icons.py`) and metrics (`Tools/build_metrics.py`) are current.

## Next waves

- **W2**: ~~tables, charts, radio groups, segmented controls~~ (done in W2a); ~~theme from DTCG tokens~~ (W2b: `CompositionTokens`); ~~fonts from Swift-Fonts~~ (W2c: Source Sans 3 and Cascadia Mono); a local run over the private export corpus counting diagnostics
  (`composition-render --corpus`, run where the exports are). ~~ChatKit props from the SDK schema~~ (W2d).
- **W3**: ~~the 29 profiles as templates producing widget trees; the 87 specimens as a gallery~~
  (`CompositionTemplates`; see below).
- **W5**: ChatGPT's Intelligent UI (GPT-6 and later exports): DIL markup with `{#if}`, `{#each}` and
  `{@body}` drawn in its initial state, bindings from the `model_dil_v2` message metadata
  (`constants`, `modelDataBindings`, `componentResults`), and its own components.
- **W4**: `DiagramEngine` adapter (`chatkit-widget`, fences `widget` and `chatkit`), Swift-Diagrams
  and gallery integration, chat-library reader on this engine, Liquid templates.
