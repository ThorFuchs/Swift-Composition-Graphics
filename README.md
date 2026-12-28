# Swift-Composition-Graphics

Draw an explanation instead of writing it: options side by side, steps, decisions, before and after,
numbers with their chart. Swift-Composition-Graphics turns a few lines of markup or JSON into a static
SVG or a vector PDF, without WebKit, JavaScript or a network.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Examples/Catalog/Answers/rendered/two-options-640~dark.svg">
  <img src="Examples/Catalog/Answers/rendered/two-options-640.svg" width="640" alt="Two cards side by side: files on the device, with two gains and one cost, and files in a shared folder, with two gains and one cost">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Examples/Catalog/Answers/rendered/three-steps-640~dark.svg">
  <img src="Examples/Catalog/Answers/rendered/three-steps-640.svg" width="640" alt="Three numbered cards connected by arrows: collect, decide, schedule">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Examples/Catalog/Answers/rendered/combined-answer-640~dark.svg">
  <img src="Examples/Catalog/Answers/rendered/combined-answer-640.svg" width="640" alt="78 percent completed forms, a bar chart from January to June and the conclusion that the shorter form helped">
</picture>

[All visual answers with their sources](Examples/Catalog/Answers/README.md), at 320 and 640 points, in light
and dark. The engine draws a composition that you write; for a graph that has to be laid out
automatically, use Mermaid or Graphviz.

| Language | Source | Use it for |
| --- | --- | --- |
| `widget` | JSX-like markup, one widget | Layouts of your own: rows, grids, cards, arrows, charts, tables |
| `composition` | A JSON request | 29 checked profiles, such as `comparison-card`, `before-after` or `executive-summary` |
| `composition` | A JSON table | [Typed values](Sources/CompositionTemplates/Documentation.docc/DataTables.md) with nested row and column headings |
| `composition` | A JSON board | [Kanban](Sources/CompositionTemplates/Documentation.docc/KanbanBoards.md): cards in one column for each state |
| `composition` | A JSON chart | [Gantt](Sources/CompositionTemplates/Documentation.docc/GanttCharts.md): tasks as bars from their first to their last day |
| `composition` | A JSON journey | [User journey](Sources/CompositionTemplates/Documentation.docc/UserJourneys.md): how good each step felt |
| `composition` | A JSON argument | [Argument graphic](Sources/CompositionTemplates/Documentation.docc/ArgumentGraphics.md): a strategy house, points of equal rank, or steps |
| `composition` | A JSON outline | [Outline graphic](Sources/CompositionTemplates/Documentation.docc/OutlineGraphics.md): a pyramid, rings, four fields, groups, a hub, a cycle, two sides, people, quotes, an organization chart, blocks, milestones, a table of statements, changes, a roadmap, a portfolio, a chain of statements, reasons, choices, drivers, questions, or a process |
| `composition` | A JSON figure | [Message figure](Sources/CompositionTemplates/Documentation.docc/MessageFigures.md): a message with diagrams of any renderer, numbers, points and quotes |

## Widget markup

The markup follows the public ChatKit widget vocabulary and the cards, rows, badges and icons that appear
in conversation exports. It is parsed, never executed, and laid out with a deterministic flexbox subset.
Controls are drawn in their saved state; no action runs.

```swift
import CompositionLayout
import CompositionSVG

let renderer = CompositionRenderer(theme: .light, width: 480)
let result = try renderer.layout(markup: #"<Card><Title value="Hello"/><Badge label="New" color="info"/></Card>"#)
let svg = SVGWriter().svg(result.scene)          // CompositionPDF: PDFWriter().pdf(result.scene)
```

An SVG names its fonts but does not embed them. For a drawing that looks the same in every viewer,
write `SVGWriter().svg(TextOutliner().outlined(result.scene))` with `CompositionOutlines`, or
`composition-render --outlines`. [Text and fonts](Sources/CompositionSVG/Documentation.docc/CompositionSVG.md#text-and-fonts)
compares the two.

Status: waves W1 to W4 of the [widget engine](Design/Widget-Engine.md) are done: widget markup in
both dialects, tables, charts, the remaining ChatKit props, a DTCG theme, and the 29 R0 profiles
as templates, and `CompositionDiagrams`, the engine adapter for Swift-Diagrams (languages `widget`
and `composition`). Third-party material: [ThirdPartyNotices.md](ThirdPartyNotices.md).

## Releases

`VERSION` holds the package version. A pull request that changes it creates the tag and the
GitHub release when it is merged (`.github/workflows/release.yml`). [CHANGELOG.md](CHANGELOG.md) lists
what changed.

## Dependencies

Swift-DiagramKit (`CompositionDiagrams`), Swift-Fonts (`CompositionPDF` on Apple platforms), and
Swift-Style-Engine with Swift-Color (`CompositionTokens`). Swift-Style-Engine was called Swift-Styles before 2.0. It provides the `DesignTokens`
module; this package requests its trait `FontResolution`, which `DesignTokens.Theme` needs, and
through it Swift-Typography. On Linux that takes `pkg-config`, `libharfbuzz-dev` and
`libfreetype-dev`. A package graph can hold only one provider of `DesignTokens`: move from
Swift-DesignTokens to Swift-Style-Engine in the same step.

`Integration/verify.sh styles` and `Integration/verify.sh consumer` build two isolated clients
and check the resolved graph.

## Documentation

Every module has a DocC catalogue under `Sources/<Module>/Documentation.docc`, and every public
symbol has a documentation comment. The reference for the language the engine reads:

- [The widget markup language](Sources/CompositionMarkup/Documentation.docc/WidgetMarkupLanguage.md): syntax, attribute values, data literals, Markdown with widgets, limits and errors.
- [Widget reference](Sources/CompositionLayout/Documentation.docc/WidgetReference.md): every tag, its attributes and the diagnostics.
- [Styling and units](Sources/CompositionLayout/Documentation.docc/StylingAndUnits.md): spacing, sizes, flex layout, borders, colors and themes.
- [Charts and tables](Sources/CompositionLayout/Documentation.docc/ChartsAndTables.md): both chart spellings, series, axes, stacking and table layout.
- [Local pictures](Sources/CompositionLayout/Documentation.docc/LocalPictures.md) and [overlays and shapes](Sources/CompositionLayout/Documentation.docc/OverlaysAndShapes.md): images and graphics the app hands over, exact positions, lines, polygons and paths.
- [The request format](Sources/CompositionCore/Documentation.docc/RequestFormat.md) and the [profile catalogue](Sources/CompositionCore/Documentation.docc/ProfileCatalog.md) (generated) for R0 profile requests.
- [Swift-Diagrams adapter](Sources/CompositionDiagrams/Documentation.docc/CompositionDiagrams.md): the `widget` and `composition` languages.
- [Theme tokens](Sources/CompositionTokens/Documentation.docc/CompositionTokens.md) and [profile templates](Sources/CompositionTemplates/Documentation.docc/CompositionTemplates.md).

`Tools/check_docs.sh` builds every catalogue with DocC, fails on any warning and on any public
symbol without documentation; CI runs it on Linux and, with CompositionPDF, on macOS. To browse
the documentation, open the archives it writes to `$TMPDIR/composition-docs/archives` with
`docc preview`, or in Xcode use Product › Build Documentation.

## R0 design catalogue

### Start here

- [Architecture and ownership](Design/Architecture.md)
- [Declaration, schema and composition contracts](Design/Declarations.md)
- [Chat Library extraction and compatibility plan](Design/Import-and-Qualification.md)
- [R0 profile catalogue](Catalogue/R0/README.md) · [machine-readable catalogue](Catalogue/R0/profiles.json) — 11 semantic families, 29 profiles: 14 components, 14 composites, one freeform.
- [R0 schema registry](Schemas/R0/README.md) — 29 independent input contracts and 29 independent parameter contracts, a shared request discriminator, common types and 16 freeform node kinds.
- [R0 specimen declarations](Examples/Catalog/R0/specimens.json) — 87 original synthetic Simple, Advanced and Showcase examples covering all profiles; two tiny caller-bound asset fixtures.
- [Complete tier sets](Examples/Catalog/R0/tier-sets.json) — Simple, Advanced and Showcase without assets for 20 profiles; [variants](Examples/Catalog/R0/variants.json) stand in for the asset-bearing Advanced requests of side-by-side and before-after.
- [What each example draws](Examples/Catalog/R0/README.md) — [measured inventory](Examples/Catalog/R0/readiness.json) per example and appearance, and the requests that need no asset as [separate files](Examples/Catalog/R0/standalone). `Tools/update_examples.sh` writes both.
- [Qualification of the 87 originals](Reports/R0/Qualification.md) — what is proved for SVG and PDF, how, and the limits.
- [Integration proposal](Design/Gallery-Integration.md) for Swift-Diagram-Engine and its gallery.
- [Local qualification receipt](Reports/R0/validation.json) — schema and bounded reference semantics only.

### Reproduce the design checks

```sh
python -m pip install -r Tools/requirements.txt
python Tools/build_catalog.py
python Tools/verify_catalog.py
```

To intentionally update the evidence after a design change, use `python Tools/verify_catalog.py --write-receipt`. The deterministic generator is the authored source of the generated catalogue, schemas and examples. The verifier checks all contracts with JSON Schema Draft 2020-12 and an offline reference registry, checks semantic constraints that require cross-field evaluation and rejects explicit negative probes. No Swift compiler, graphics backend, imported conversation, font or layout/rendering verification is invoked.
