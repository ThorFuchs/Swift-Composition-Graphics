# Offline schema registry (Draft 2020-12)

Five schema documents with fixed URN identities under `urn:swift-composition-graphics:r0:`. IDs are offline registry keys, not network retrieval URLs. Load all five into the validator registry; resolve `$ref` locally. Catalogue profile entries point at each exact `$defs` fragment. No network resolution is necessary or allowed in the reference tool.

| Document | Contains |
| --- | --- |
| common.schema.json | shared scalar, field, slot, frame, asset, style and geometry definitions |
| inputs.schema.json | 29 distinct profile input schemas, accessed by profile ID suffix |
| parameters.schema.json | 29 distinct profile parameter schemas |
| freeform.schema.json | recursive authored node schema, 16 discriminated node types |
| request.schema.json | complete root envelope; 29 per-profile local-instance definitions; profile-discriminated nested instance |

Input and parameters can be independently validated against their exact `$defs` URIs from `Catalogue/R0/profiles.json`, or a complete request against the request schema root. A closed discriminator + disjoint conditional branches prevents recursive evaluation of unrelated profiles. All examples validate the full root and the paired individual schemas. Semantic checks (increasing domain, comparison unit, uniqueness, depth, bound assets, etc.) are separate. Schema defaults are annotations; runtime resolution is not implemented. See `Design/Declarations.md`.
