# Qualification of the documents

What each kind of `composition` document takes, how it treats text that is too long, which released version draws it, and
which outputs are not proved yet. State of 2026-12-26: 0.11.0 is the latest release, and `Unreleased` stands for the
changes after it. The 29 R0 profiles have [their own report](../R0/Qualification.md).

## Tables, boards, plans and journeys

They follow `CompositionDiagramOptions.finish`: `.refined` since 0.10.0, `.plain` is the look of 0.9.

| Document | Public entry | Limits | Text that is too long | Released |
| --- | --- | --- | --- | --- |
| `table` | `DataTable` | 24 columns, 500 rows, 4 heading levels | wraps; the table gets wider than its frame, then `table.fit` | 0.10.0; up to 0.11.0 it cuts columns off in a narrow frame, wider: Unreleased |
| `table` with `display` and `maximum` | `DataTable` | 2 to 12 steps; a value outside is an error | as above | 0.10.0 |
| `kanban` | `KanbanBoard` | 24 columns, 500 cards | wraps; a word wider than a card is broken; the board gets wider for a heading, then `kanban.fit` | 0.10.0; up to 0.11.0 it cuts a long heading, wider: Unreleased |
| `gantt` | `GanttChart` | 300 tasks, whole days | wraps; a word wider than the names' column is broken | 0.10.0; long critical names: Unreleased |
| `journey` | `UserJourney` | 200 steps, 12 actors a step | wraps, more steps go to a further band; a word wider than its place is broken | 0.10.0; up to 0.11.0 it cuts the name of a phase with “…”, wraps: Unreleased |

## Argument diagrams

They have one look: `finish` does not change them.

| Document | Public entry | Limits | Text that is too long | Released |
| --- | --- | --- | --- | --- |
| `argument` with `peers` or `steps`: house, columns, grid, phases, stairs, pyramid, rows; `icon` | `ArgumentGraphic` | 6 units, 8 points | smaller text, short wording, rows, then `argument.fit` | 0.9.0 |
| `argument` with `ranking`, `figure`, `points`, `current`, `target`, `valley`, `layers` | `ArgumentGraphic` | 6 `points` a statement | as above | 0.11.0 |
| `outline` as pyramid, rings, fields, groups, hub, cycle, sides, people, quotes, organization, blocks, milestones | `OutlineGraphic` | per form, in its documentation | smaller text, next arrangement, then `outline.fit` | 0.9.0 |
| `outline` as matrix, shifts, roadmap, portfolio, chain, reasons, choices, drivers, questions, process; `stressed` and `numbers` of groups | `OutlineGraphic` | per form, in its documentation | as above | 0.11.0 |
| `figure` with 1 to 4 diagrams and up to 8 words | `MessageFigure`, `LocalAssets.addDrawing` | one page a PDF, 8 MB a file | next arrangement, then `figure.fit`; a diagram below 90 percent of its size is noted as `reduced` | 0.11.0; the check of the files and `reduced`: Unreleased |

Missing values are a dash in a table, an empty column stays on a board, an empty place stays in a matrix, and the initials
stand in for a missing portrait. A diagram without its asset is a frame with its `alt` text and the note `assetPlaceholder`.

## What was looked at

`DocumentQualificationTests` draws every document of `Examples` 320, 480, 680 and 1,000 points wide, in light and dark,
plain and refined, as written, with long German words and with Greek, Cyrillic, Japanese and accented text. Every word is
on the page, none is cut or overlaps another, and it is readable on its background, or there is an error with a code.

`DrawingFileTests`, `MessageFigureTests` and, on macOS, `PDFTests` hand over damaged, locked, empty and several-page PDF
files and SVG files with scripts, events, references and broken markup, leave one of several diagrams out, and check that
an embedded PDF page keeps its text, its fonts and its size.

## Outputs

| Output | Tables, boards, plans, journeys | Argument diagrams | Embedded diagrams |
| --- | --- | --- | --- |
| SVG, Linux | proved | proved | proved; the text of an embedded SVG uses the fonts of the reader |
| SVG, macOS | proved | proved | proved |
| PDF, macOS | proved for the examples | proved for the examples | proved, PDF page in PDF page |
| PDF, Linux and WebAssembly | not supported | not supported | not supported |
| Outlined text (`CompositionOutlines`) | proved for the R0 profiles only | open | an embedded SVG keeps its text |
| WebAssembly | the package builds, nothing is drawn there | the same | the same |
| iOS | open: no run on a device or simulator | open | open |
| A reader for people who can't see, in the written PDF | open | open | open |

## Which published products can draw it

A type of Swift-Diagram-Catalog says what can be asked for. It is no proof that something draws it: that takes a released
version of this package and a route in a released Swift-Diagram-Engine. Seen in the public tags and main branches on
2026-12-26: Catalog 1.5.0 and `e74cd78`, Engine 0.11.0 and `d8412d3`.

| Type or option of the catalogue | Composition Graphics | Engine 0.11.0 | Still missing |
| --- | --- | --- | --- |
| typed and hierarchical table, Kanban, Gantt, journey | 0.10.0 | draws it | |
| `display` and `maximum` of `typed-data-table` | 0.10.0 | no: the recipe does not pass them on | Engine route |
| `strategy-house`, `equal-points`, `argument-steps` | 0.9.0 | no | Engine release; the route is on its main branch |
| their `icon` | 0.9.0 | no | Engine route and release |
| the twelve types drawn by the outlines of 0.9.0, such as `level-pyramid`, `people-cards` and `organization-chart` | 0.9.0 | no | Engine route and release |
| `details`, `layers`, `rows` of `strategy-house`; `figure`, `ranked` of `equal-points`; `details`, `currentStep`, `targetStep`, `valley`, `turnStep` of `argument-steps`; `stressed`, `numbered` of `grouped-points` | 0.11.0 | no | Engine route and release, Catalog release |
| `statement-matrix`, `shifts`, `lane-roadmap`, `portfolio-map`, `linked-statements`, `reasons-and-conclusion`, `choice-grid`, `driver-tree`, `question-tree`, `steps-and-support` | 0.11.0 | no | the same |
| `composition.message-figure` | 0.11.0 | no | the same, and an Engine that draws the partial diagrams at `diagramWidths(in:)` |

The package depends on neither of the two. A client that switches over `OutlineGraphic.Form`, `ArgumentGraphic.Grouping`,
`ArgumentGraphic.Arrangement` or `SceneItem` without a default had to add new cases for 0.11.0. After it, `Diagnostic.Code`
has one more, `reduced`: `Integration/api-changes-since-0.11.0.txt`.
