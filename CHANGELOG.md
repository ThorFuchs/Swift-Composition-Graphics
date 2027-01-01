# Changelog

## 0.12.1 - 2027-01-01

### Fixed

- The package builds with Swift-DiagramKit 0.4, which has a `SceneTile` of its own. Drawings and the API stay the same.

## 0.12.0 - 2026-12-28

An app that switches over `Diagnostic.Code` has to handle its new case `reduced`.

### Added

- `Diagnostic.Code.reduced` notes a drawing that is shown at less than 90 percent of its size.

### Changed

- `LocalAssets.addDrawing` refuses a damaged or locked PDF, a PDF that has not exactly one page, and an SVG that is not
  well-formed, states no size, runs scripts or refers to anything outside of itself.
- `DesignTokens` comes from Swift-Style-Engine 2.0, the new name of Swift-Styles. Imports stay the same. If another
  package still asks for Swift-Styles, that one has to be 1.3.0 or newer. Xcode needs to be 27 or newer while both names
  are in one project.

### Fixed

- A table no longer cuts columns off in a narrow frame: it becomes as wide as its columns need, and a Kanban board does the
  same for a long word in a heading. Beyond 16,384 points the errors are `table.fit` and `kanban.fit`.
- In the refined finish, a long name of a phase wraps in a user journey, where it was cut with “…”, and a long name of a
  critical task stays in its column in a Gantt chart.
- `groups` and `milestones` put a long name above the points instead of refusing the document.
- The PDF of a message figure shows the page of a drawing as a reader does: its visible part, turned as it says, and never
  stretched. A damaged PDF was an empty place.

## 0.11.0 - 2026-12-26

An app that switches over `OutlineGraphic.Form`, `ArgumentGraphic.Grouping`, `ArgumentGraphic.Arrangement` or `SceneItem`
has to handle their new cases.

### Added

- Ten forms of an `outline`: `matrix` describes several things by the same aspects in words, `shifts` shows what
  changes from before to after, and `roadmap` shows plans and events in lanes over rough periods. In a narrow frame
  they stand below each other.
- `portfolio` places things by two judgements and their size, `chain` links statements with words such as “therefore”,
  `reasons` leads to one conclusion, `choices` marks what is chosen, `drivers` and `questions` are trees from left to
  right, and `process` shows steps and what carries all of them. Each form has a document in `Examples/Outline`.
- The options `columns` and `rows` of a `matrix` name all its things and aspects in order, also where a pair is missing.
- The points of `groups` can stand out and have numbers through all groups.
- An `argument` can show a `ranking`, a large `figure` and a list of `points` for each statement, the `current` and the
  `target` step, a `valley` of steps, and a house in `layers` without a roof. Five documents in `Examples/Argument`.
- `MessageFigure`: a document with a `figure` in place of a `profile`. It shows a message with one to four diagrams of any
  renderer, and beside or below them numbers, points and quotes. Two documents in `Examples/Figure`.
- `LocalAssets.addDrawing(_:pdf:svg:png:size:)` takes a drawing of another renderer as it is, with its text. A PDF shows
  its PDF page, and an SVG shows its SVG as an image of its own, in which nothing runs and nothing is loaded.
  A message figure shows a drawing at most at its own size.

## 0.10.0 - 2026-12-26

### Added

- A number, integer or percent column of a table takes `display`: `filledCircle` draws each value as a circle that
  fills up in steps, `filledCircleWithValue` writes the number beside it. `maximum` sets the steps, four without it.
- `divider={false}` on a table row leaves out the line above it.

### Changed

- **Changed look:** Kanban boards, Gantt charts, user journeys and tables follow `CompositionDiagramOptions.finish` too and are
  drawn in the refined finish. Boards and phases are soft areas without frames, a critical task is red until it is finished and
  keeps a red dot beside its name, a face is filled with the color of its score, and a table with nested headings on the left
  has a line only between its outermost groups. `.plain` is the look of 0.9.

## 0.9.0 - 2026-12-26

An app that switches over `ProfileTemplates.Limitation` has to handle its new cases `.shortWording` and
`.otherArrangement`.

### Added

- `ArgumentGraphic`: a document of the `composition` language with an `argument` in place of a `profile`. It shows a
  strategy house, points of equal rank as columns, a grid or rows, and steps as arrows, a staircase or a pyramid.
  The document states the meaning, the arrangement is a preference. Three documents in `Examples/Argument`.
- An argument graphic stays in its frame: its text gets smaller, then shows the author's short wording, then
  stands in rows. If nothing fits, that is an error. No text is cut. A point can have an `icon`.
- `OutlineGraphic`: a document with an `outline` in place of a `profile`. The same list of items is drawn as a pyramid,
  rings, four fields, groups, a hub with spokes, a cycle, two sides, people with pictures, quotes, an organization chart,
  nested blocks or milestones. Cards and levels grow with their text. If a word would break, the text gets smaller, and then
  the graphic takes a simpler arrangement. A field that the form does not show is an error. Twelve documents in
  `Examples/Outline`.
- In an outline, an organization chart can have assistants beside the line and names for its levels, four fields can
  have their subject in the middle, the points of a hub can have icons, and milestones stand by turns above and below
  the line from five events on. The names of groups, fields, sides, points and steps can
  stand in a tinted bar.
- The backgrounds and fills `accent-1` to `accent-100`: the first series color at that many percent.
- `CompositionRenderer.layout(_:maximumHeight:)` lays out an element only if it has room, and
  `CompositionRenderer.layout(_:)` of `CompositionDiagrams` takes the first of a result's `alternatives` that does.

## 0.8.0 - 2026-12-26

### Changed

- **Changed look:** cards, boards and figures of the `composition` language are drawn in the refined finish.
  `CompositionDiagramOptions.finish`, `ProfileTemplates(registry:finish:)` and `composition-render --plain` take
  `.plain`, the look of 0.7. Kanban boards, Gantt charts, user journeys, tables and widget markup have one look only.
- The word on a soft badge moves towards the text color until it has 4.5 to 1 on every surface. In the built-in
  themes this changes the green slightly.

## 0.7.0 - 2026-12-26

An app that switches over `SceneItem` has to handle its new case `.filled`. Drawings of requests
without a style are the same as in 0.6.0, byte for byte.

### Added

- `DiagramRequest.style` changes the widgets, tables and charts of both languages: background, ink, line color,
  accent, palette, and the font when it is Source Sans 3 or Inter. Surfaces, borders and quiet texts are mixed
  from these colors; words stay at 4.5 to 1 or more. A color that the markup names keeps its meaning.
- `WidgetTheme.styled(surface:prose:border:accent:series:fontFamily:)` does the same for a renderer of your own,
  `WidgetTheme.seriesColors` sets the colors of series, and `WidgetTheme.readable(_:)` moves a word's color
  towards the text color until it can be read.
- `WidgetTheme.seriesFills` gives the bars and areas of a chart series, and their legend, a gradient or a pattern
  (`SceneFill`, `SceneTile`), as vectors in SVG and PDF. `DiagramRequest.style` sets them: a series takes the fill at the place of its
  palette color.
- `ProfileTemplates(finish: .refined)`: a quieter look for all profiles. The number of a card is as large as the
  card allows and never wraps, with a smaller, grey unit beside it. Parts are soft areas without a border, long
  names wrap instead of being cut off, and helper words follow the locale (English, German, French, Spanish,
  Italian, Dutch, Portuguese). `.plain` stays the default and draws as before.
- `Chart` takes `sparkline`: only the line from edge to edge, a dot on the last value and the names of both ends.
- `accent-soft` is a background and fill: the first series color, see-through. A background also takes one color
  for light and one for dark, such as `{"light": "surface", "dark": "surface-tertiary"}`.
- `composition-render --refined` also works with `--specimens`.

### Changed

- Swift-Styles is accepted up to 2.0.0, so an app can move to Swift-Styles 1.0 with this package.

## 0.6.0 - 2026-12-25

Existing drawings are the same as in 0.5.0, byte for byte.

### Added

- `KanbanBoard`: a document of the `composition` language with a `kanban` in place of a `profile`. Cards stand
  in one column for each state, with an optional person, ticket and priority. One document in `Examples/Kanban`.
- `GanttChart`: a document with a `gantt`. Tasks are bars from their first to their last day, milestones are
  diamonds. Sections, the state of a task and critical tasks are marked. One document in `Examples/Gantt`.
- `UserJourney`: a document with a `journey`. Every step has a face at the height of its score, below its phase.
  Steps that do not fit beside each other continue in a further band. One document in `Examples/Journey`.

## 0.5.0 - 2026-12-25

An app that switches over `SceneItem` or `PDFWriter.Failure` has to handle their new cases. Drawings in the
built-in themes are the same as in 0.4.0, byte for byte.

### Added

- `WidgetThemeTokens.rounded(_:)`: a second look for widgets, light and dark, from the diagram profile
  `diagram-rounded-v1` of Swift-Styles. Bars have round corners, small gaps in stacks and a light gradient;
  colors are Apple's system colors, the font is Inter. All 87 R0 examples are complete and readable in it.
  An app links `FontPackSans` of Swift-Fonts for the font (about 18 MB); without it a PDF fails with a
  message that names the pack. `composition-render --rounded` draws it.
- `WidgetTheme.markRadius`, `markGap`, `markGradient` and `seriesOrder` for the bars and areas of charts.
- Metrics of Inter in `UIFontMetrics`, and `SceneItem.shaded` for vertical gradients in SVG and PDF.

### Changed

- A theme whose `fontFamily` is `Inter` is now measured and drawn in Inter. The name had no effect before.
- Needs Swift-Styles 0.2.1 or later.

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
