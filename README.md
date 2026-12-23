# Swift-Composition-Graphics

A native engine for **widget markup**: the JSX-like cards, rows, badges and icons that appear in
conversation exports, following the public ChatKit widget vocabulary. Markup is parsed (never
executed), laid out with a deterministic flexbox subset and drawn as static SVG or vector PDF, with
no WebKit and no JavaScript.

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
Swift-Styles with Swift-Color (`CompositionTokens`). Swift-Styles provides the `DesignTokens`
module; this package requests its trait `FontResolution`, which `DesignTokens.Theme` needs, and
through it Swift-Typography. On Linux that takes `pkg-config`, `libharfbuzz-dev` and
`libfreetype-dev`. A package graph can hold only one provider of `DesignTokens`: move from
Swift-DesignTokens to Swift-Styles in the same step.

`Integration/verify.sh styles` and `Integration/verify.sh consumer` build two isolated clients
and check the resolved graph.

## Documentation

Every module has a DocC catalogue under `Sources/<Module>/Documentation.docc`, and every public
symbol has a documentation comment. The reference for the language the engine reads:

- [The widget markup language](Sources/CompositionMarkup/Documentation.docc/WidgetMarkupLanguage.md): syntax, attribute values, data literals, Markdown with widgets, limits and errors.
- [Widget reference](Sources/CompositionLayout/Documentation.docc/WidgetReference.md): every tag, its attributes and the diagnostics.
- [Styling and units](Sources/CompositionLayout/Documentation.docc/StylingAndUnits.md): spacing, sizes, flex layout, borders, colors and themes.
- [Charts and tables](Sources/CompositionLayout/Documentation.docc/ChartsAndTables.md): both chart spellings, series, axes, stacking and table layout.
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
- [What each example draws](Examples/Catalog/R0/README.md) — [measured inventory](Examples/Catalog/R0/readiness.json) per example and appearance, and the requests that need no asset as [separate files](Examples/Catalog/R0/standalone). `Tools/update_examples.sh` writes both.
- [Local qualification receipt](Reports/R0/validation.json) — schema and bounded reference semantics only.

### Reproduce the design checks

```sh
python -m pip install -r Tools/requirements.txt
python Tools/build_catalog.py
python Tools/verify_catalog.py
```

To intentionally update the evidence after a design change, use `python Tools/verify_catalog.py --write-receipt`. The deterministic generator is the authored source of the generated catalogue, schemas and examples. The verifier checks all contracts with JSON Schema Draft 2020-12 and an offline reference registry, checks semantic constraints that require cross-field evaluation and rejects explicit negative probes. No Swift compiler, graphics backend, imported conversation, font or layout/rendering verification is invoked.
