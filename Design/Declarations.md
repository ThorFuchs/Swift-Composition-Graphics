# CP-R0 — Declaration surface

## Root request

The canonical wire proposal follows the Color Graphics request pattern (`schemaVersion`, `profile`, `input`, `frame`, `parameters`), with optional `style` referencing the separate Graphics Design resource layer. All root envelopes are closed; known profile IDs resolve exactly to one input and parameter schema. A data schema is not a substitute for precise semantics; a second reference checker implements the bounded cross-field rules below.

```json
{
  "schemaVersion": 1,
  "profile": "composition.scalar-card",
  "input": { "title": "Employees", "value": 1280 },
  "frame": { "width": 240, "height": 120, "unit": "pt", "padding": 12 },
  "parameters": { "alignment": "leading", "titlePosition": "above", "numberFormat": "integer", "locale": "en-US" },
  "style": { "variant": "outlined" }
}
```

The 29 input and 29 parameter definitions can each be validated independently by the URI in the catalogue. The full request schema additionally binds the correct pair to the profile discriminator, and a nested instance schema omits root version/frame because its parent supplies the version and geometry. JSON Schema `default` is an annotation, not a mutating validator; an eventual resolver must materialize exact defaults. Preserve explicit locale, units, currency and absent vs null. Unknown fields and profile IDs rejected. JSON Schema structural validation comes before semantic checking; never claim it checks layout or actual resource availability. Local check assumes provided fixture asset bindings. The production resolver must validate asset type, provenance, immutable byte hash, allowed codec and bounded geometry separately.

## Component data and arithmetic semantics

- `labeledScalar` is title + finite numeric value, optional unit OR currency. A numeric scalar is distinct from a string formatted like a number. All examples are synthetic. Currency format requires an explicit source currency; syntactic three-uppercase-letter format does not admit a specific ISO currency or guarantee formatting capability. `percent` uses fraction input. No currency conversion. Locale tags are syntactically constrained; the later named formatter and locale data must be qualified. `compact` and `scientific` remain presentation policies.
- Delta = current − baseline; relative delta = (current − baseline) / baseline with strictly positive baseline, displayed as a fraction in percent representation. Absolute delta retains unit. Unknown desirability is neutral; explicit benefit direction is not implied by sign. Comparisons require equal units/currencies (including missingness). No implicit unit conversion or time inference.
- Progress fraction = (value − minimum)/(maximum − minimum), increasing nonzero domain, in-domain value; out-of-domain rejected rather than clipped. Range has increasing domain, lower ≤ upper, optional in-domain reference; zero-width intervals are valid.
- Trend preserves order and labels. It uses ordinal positions with a shared explicit internal domain only for small multiples; standalone trends choose an explicit resolved data-bound scale, flat series with a deterministic nonzero padded domain (future layout contract). No time/date interpretation, extrapolation or interpolation across missing values. R0 admits only finite observations, not missing points.
- Ordered records retain order, scoped keys; null means explicitly unavailable. A missing optional field is not null or zero. Status enums and caller labels are distinct, no inferred state. Checklist is read-only and optional progress counts only explicit complete items; not-applicable is excluded from active denominator (zero active items implies unavailable fraction).
- Scorecard delta is actual − target; higher/lower determines whether sign is favorable; equality is on target; neutral never infers success. There is no aggregate and no implicit normalization across unlike units.

## Composition binding

The heterogeneous slot stores a local profile instance (`kind: component`, historic wire name includes composite/freeform local requests where allowed) OR a caller-bound graphic (`kind: graphic`). Slot ID is independent of profile or asset identity. A graphic asset is already produced by another admitted engine; its semantic declaration stays with its host, not copied into Composition. Card Collection restricts all slots to atomic local components. Other generic composites permit nesting subject to depth/resource budgets. Dedicated semantic composites use fixed required or optional named roles; do not assign roles from child array index unless the profile explicitly specifies that order. Each panel's frame is assigned by the parent. Profile-specific topology/position belongs to parameters. Format and style are not put into input records.

```json
{
  "schemaVersion": 1,
  "profile": "composition.multi-panel-figure",
  "input": { "title": "Overview", "panels": [
    { "id": "employees", "content": { "kind": "component", "request": { "profile": "composition.scalar-card", "input": { "title": "Employees", "value": 1280 }, "parameters": {} } } },
    { "id": "trend", "content": { "kind": "graphic", "asset": { "assetID": "sample-graphic", "kind": "graphic", "alt": "Two blue bars" } } }
  ] },
  "frame": { "width": 640, "height": 360, "unit": "pt" },
  "parameters": { "columns": 2, "panelLabels": "alphabetic" }
}
```

Small multiples are intentionally narrower than a figure grid: the shared domain is a *data comparison declaration* and must be applied at every panel, not just displayed in a legend. The shared x labels match exactly in count and order, units match, every observation lies in the shared numeric domain. R0 only the trend-card recipe is modeled. Independent external graphics can be placed in a figure grid without falsely claiming a shared scale. Optional missing roles stay absent; empty required collections rejected. Child overflow is diagnosed; no automatic conversion to another layout profile.

## Freeform, the explicit authored scene

The input is one recursive, discriminated JSON node, not an embedded arbitrary source string. The 16 R0 node kinds are row, column, grid, overlay (relative coordinates and bounds), text, divider, spacer, rectangle, ellipse, line, polygon, polyline, path, image, graphic, component. Each has a closed per-kind property set in `freeform.schema.json`. Paths use structured commands M/L/Q/C/Z instead of arbitrary SVG/XML strings. The first command and command after close must be M; coordinates are bounded. Images/graphics are bound assets only; an inline component node explicitly provides requested width and height. Node roles/styleRefs are proposed selectors, pending resolver qualification. No implicit scripts/actions, external href, untrusted arbitrary SVG element, arbitrary expressions or active control. Import of unsupported syntax must preserve original source separately and diagnose missing capability.

R0 reference budget: max 25,000 JSON items, nesting ≤48, composition/freeform depth ≤16, freeform node count ≤2,048 per authored tree, node children ≤128, path commands ≤1,024; bounded individual coordinates, frame dimensions, arrays and strings via schemas. These are conservative **design defaults** for the local reference checker, not hardened production security promises. Future native import/parse must bound source bytes before decoding, enforce duplicate key rejection, depth and aggregate nested work before allocation/layout, require finite numbers in native representation, and enforce stricter resource/back-end-specific limits. Valid schema alone does not guarantee fit in the requested frame. Overflow must fail or explicitly clip with a diagnostic; no silent layout degradation. A versioned resolved render receipt will preserve inputs/profile revision, pane/child identity, effective properties, resource hashes, measured text, output format and diagnostics.
