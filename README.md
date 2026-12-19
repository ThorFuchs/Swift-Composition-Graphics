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

Status: wave W1 of the [widget engine](Design/Widget-Engine.md) (markup to PDF for the common
tags). The R0 profile catalogue below stays and becomes templates for the same widget tree in W3.
Third-party material: [ThirdPartyNotices.md](ThirdPartyNotices.md).

## R0 design catalogue

### Start here

- [Architecture and ownership](Design/Architecture.md)
- [Declaration, schema and composition contracts](Design/Declarations.md)
- [Chat Library extraction and compatibility plan](Design/Import-and-Qualification.md)
- [R0 profile catalogue](Catalogue/R0/README.md) · [machine-readable catalogue](Catalogue/R0/profiles.json) — 11 semantic families, 29 profiles: 14 components, 14 composites, one freeform.
- [R0 schema registry](Schemas/R0/README.md) — 29 independent input contracts and 29 independent parameter contracts, a shared request discriminator, common types and 16 freeform node kinds.
- [R0 specimen declarations](Examples/Catalog/R0/specimens.json) — 87 original synthetic Simple, Advanced and Showcase examples covering all profiles; two tiny caller-bound asset fixtures.
- [Local qualification receipt](Reports/R0/validation.json) — schema and bounded reference semantics only.

### Reproduce the design checks

```sh
python -m pip install -r Tools/requirements.txt
python Tools/build_catalog.py
python Tools/verify_catalog.py
```

To intentionally update the evidence after a design change, use `python Tools/verify_catalog.py --write-receipt`. The deterministic generator is the authored source of the generated catalogue, schemas and examples. The verifier checks all contracts with JSON Schema Draft 2020-12 and an offline reference registry, checks semantic constraints that require cross-field evaluation and rejects explicit negative probes. No Swift compiler, graphics backend, imported conversation, font or layout/rendering verification is invoked.
