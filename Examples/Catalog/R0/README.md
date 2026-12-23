# R0 examples

| File | What it is |
| --- | --- |
| `specimens.json` | The 87 original synthetic requests: Simple, Advanced and Showcase for each of the 29 profiles. Authored in `Tools/build_catalog.py`. |
| `assets/` | The two synthetic assets some requests name. |
| `readiness.json` | What each request really draws, measured by drawing it in light and dark. |
| `standalone/<profile>/<tier>.composition.json` | The requests that draw completely with an engine that has no assets, one file each. |
| `variants.json`, `variants/` | Requests that stand in for an original one when a consumer selects them by name. |
| `tier-sets.json` | The profiles whose Simple, Advanced and Showcase requests all draw without an asset. |

`readiness.json`, `standalone/` and `tier-sets.json` are generated. `Tools/update_examples.sh` writes them again and
`Tools/update_examples.sh --check` fails when they are out of date. `Reports/R0/readiness-0.2.0.json`
keeps the state of release 0.2.0 for comparison, and a test makes sure no example falls behind it.

## Reading the inventory

Each example has its ID, profile and tier, a JSON pointer to its request in `specimens.json`, the
assets it names, and one result per output and appearance.

| `outcome` | Meaning |
| --- | --- |
| `rendered` | Everything the request asks for is drawn. |
| `approximated` | Something is drawn differently from what the request asks for; `diagnostics` says what. |
| `placeholder` | A neutral frame stands in for artwork. It never counts as drawn. |
| `rejected` | The request was not admitted. |

`diagnostics` holds layout codes and, with the prefix `template.`, what the profile's template
could not show. `intended` holds codes of an intended state, such as a control drawn as archived.
`results` are drawn with the catalogue's assets, `unconfigured` with an engine without any
options. `standalone` is the path of the exported request, or null.

To pick examples, filter single entries on `standalone`, not whole profiles: a profile's Simple
and Showcase requests stay usable when only its Advanced request needs an asset.

## Complete tier sets

A page that shows Simple, Advanced and Showcase together reads `tier-sets.json`. Each entry of `sets` has
one request per tier; `incomplete` lists the other profiles with the tiers they lack.

The original Advanced requests of `side-by-side` and `before-after` name a graphic. The selection
`asset-free` puts a variant with components in the same slots in their place. Such an entry keeps the
original ID in `example` and names the variant in `variant`. Variants are not part of the 87 originals and
do not appear in the counts of `readiness.json`.
