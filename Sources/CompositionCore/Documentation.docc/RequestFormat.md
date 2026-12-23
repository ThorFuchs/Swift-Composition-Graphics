# The request format

How an R0 composition request is written in JSON, and what the codec checks before admitting it.

## Overview

A request is one JSON object. Every object in it is closed: unknown fields are rejected, and so
are unknown profile IDs.

```json
{
  "schemaVersion": 1,
  "profile": "composition.scalar-card",
  "input": { "title": "Employees", "value": 1280 },
  "parameters": { "numberFormat": "integer", "locale": "en-US" },
  "frame": { "width": 320, "height": 200, "unit": "pt", "padding": 12 },
  "style": { "variant": "outlined" }
}
```

| Field | Required | Meaning |
| --- | --- | --- |
| `schemaVersion` | yes | Always `1`. |
| `profile` | yes | One of the 29 profile IDs in <doc:ProfileCatalog>. |
| `input` | yes | The data the profile shows; its schema is chosen by `profile`. |
| `parameters` | yes | Presentation choices of the profile; may be `{}`. Omitted parameters take their schema defaults (``ProfileRegistry/effectiveParameters(_:)``). |
| `frame` | yes | `width`, `height` (greater than 0, at most 16384), `unit` (`pt`, or `px` counted as points), optional `padding`. |
| `style` | no | `variant` (`plain`, `outlined`, `filled`), `theme` (a name), and `tokens` mapping `color`, `typography` and `dimension` roles to named tokens. |

In Swift the fields map to ``CompositionRequest``: `instance` holds the profile, input,
parameters and style as one ``ProfileDeclaration`` case, so the profile and its input cannot
disagree; `frame` is a ``CompositionFrame``.

## Values

- **Numbers** are finite JSON numbers. ``JSONNumber`` keeps the exact lexeme, so `1280` and
  `1280.0` round-trip as written. `NaN` and infinities do not exist in JSON and are rejected.
- **Absent and null differ.** An absent optional field is not the same as `null`; record fields
  use `null` to say "explicitly unavailable".
- **Units and currencies** are explicit. Nothing is converted or inferred: comparisons need equal
  units, and a `currency` number format needs a currency code.
- **Locales** are BCP 47 tags such as `de-DE`.

## Composite profiles and slots

Composite profiles hold other content in *slots*. A slot has an `id` and a `content` that is
either a local component request or a graphic that another engine already produced:

```json
{
  "schemaVersion": 1,
  "profile": "composition.multi-panel-figure",
  "input": { "title": "Overview", "panels": [
    { "id": "employees", "content": { "kind": "component", "request": {
        "profile": "composition.scalar-card",
        "input": { "title": "Employees", "value": 1280 }, "parameters": {} } } },
    { "id": "trend", "content": { "kind": "graphic", "asset": {
        "assetID": "sample-graphic", "kind": "graphic", "alt": "Two blue bars" } } }
  ] },
  "parameters": { "columns": 2, "panelLabels": "alphabetic" },
  "frame": { "width": 640, "height": 360, "unit": "pt" }
}
```

A nested request has no `schemaVersion` or `frame`: its parent supplies both. Assets are named by
`assetID` and must be bound by the caller in ``AssetBindings`` with the right kind; nothing is
fetched. Card collections hold components only; other composites may nest within the depth budget.

## Freeform

`composition.freeform` takes one authored scene tree instead of data. Each ``FreeformNode`` has a
`kind`, an optional `id`, `role` and `styleRef`, and these properties (`?` marks optional ones):

| Kind | Properties |
| --- | --- |
| `row`, `column` | `children`, `gap`?, `align`? |
| `grid` | `children`, `columns`, `gap`? |
| `overlay` | `children` (each with `x`, `y` and a node), `width`, `height` |
| `text` | `value`, `align`? |
| `divider` | `length`, `orientation`? |
| `spacer` | `size` |
| `rectangle` | `width`, `height`, `cornerRadius`? |
| `ellipse` | `width`, `height` |
| `line` | `from`, `to` |
| `polygon`, `polyline` | `points` |
| `path` | `commands`: `M`, `L`, `Q`, `C` and `Z` objects; the first command, and the one after each `Z`, is `M` |
| `image`, `graphic` | `asset`, `width`, `height`, `fit`? (image) |
| `component` | `request` (a nested component request), `width`, `height` |

An overlay draws its children in order, later ones on top, each at its `x` and `y`. Coordinates are
points and may be negative. `overflow: "clip"` cuts what reaches past an overlay's edge; otherwise it is
drawn and reported. In a `row`, `align` is the horizontal position of the children.

Freeform has no scripts, actions, links, raw SVG or expressions.

## Admission

``CompositionCodec/decode(_:)`` admits request bytes in three stages and throws a
``CompositionError`` with the stage, a stable code and a JSON pointer:

1. **Decoding** (`decoding`): strict JSON. Duplicate keys, invalid UTF-8, non-finite numbers and
   trailing content are rejected, and so is anything over ``JSONLimits/r0``: 1 MiB, nesting depth
   48 and 25,000 items.
2. **Schema** (`schema`): the request, input and parameter shapes, including closed objects,
   enumerations, string patterns and numeric bounds.
3. **Semantics** (`semantic`): the cross-field rules of each profile, such as an increasing
   progress domain with the value inside it, comparable units, a currency for currency
   formatting, and asset IDs that are bound with the right kind.

``CompositionCodec/encode(_:)`` writes canonical JSON of an admitted request and checks it again
on the way out.

## Specimens

`Examples/Catalog/R0/specimens.json` in the repository holds 87 synthetic requests, a simple, an
advanced and a showcase example for each profile, which the tests admit and render. `readiness.json` next to it lists what
each one really draws, and `standalone/` holds the requests that need no asset, one file each.
