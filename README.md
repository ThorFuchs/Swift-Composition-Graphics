# Swift-Composition-Graphics

**CP-R0 — design candidate, not an implemented or released Swift package.**

Static, offline, declarative composition graphics for documents, publications and presentations. Typed components project semantic data; composites arrange reusable profiles and externally resolved graphics; one freeform profile describes an authored scene directly. All three lower to a common composition model. This is not a UI framework, a chart engine replacement, or a runtime for executable conversation content.

## Start here

- [Architecture and ownership](Design/Architecture.md)
- [Declaration, schema and composition contracts](Design/Declarations.md)
- [Chat Library extraction and compatibility plan](Design/Import-and-Qualification.md)
- [R0 profile catalogue](Catalogue/R0/README.md) · [machine-readable catalogue](Catalogue/R0/profiles.json) — 11 semantic families, 29 profiles: 14 components, 14 composites, one freeform.
- [R0 schema registry](Schemas/R0/README.md) — 29 independent input contracts and 29 independent parameter contracts, a shared request discriminator, common types and 16 freeform node kinds.
- [R0 specimen declarations](Examples/Catalog/R0/specimens.json) — 87 original synthetic Simple, Advanced and Showcase examples covering all profiles; two tiny caller-bound asset fixtures.
- [Local qualification receipt](Reports/R0/validation.json) — schema and bounded reference semantics only.

## Reproduce the design checks

```sh
python -m pip install -r Tools/requirements.txt
python Tools/build_catalog.py
python Tools/verify_catalog.py
```

To intentionally update the evidence after a design change, use `python Tools/verify_catalog.py --write-receipt`. The deterministic generator is the authored source of the generated catalogue, schemas and examples. The verifier checks all contracts with JSON Schema Draft 2020-12 and an offline reference registry, checks semantic constraints that require cross-field evaluation and rejects explicit negative probes. No Swift compiler, graphics backend, imported conversation, font or layout/rendering verification is invoked.
