# Data tables

Show typed values in rows and columns, with nested headings on both sides.

## Overview

A data table is a document of the `composition` language with a `table` in place of a `profile`. It is
not one of the 29 R0 profiles, and the R0 schemas do not describe it.

```json
{ "schemaVersion": 1,
  "table": {
    "title": "Visits",
    "columns": [
      { "key": "region", "label": "Region", "index": true },
      { "key": "house", "label": "House", "index": true },
      { "key": "a", "label": "First half", "group": ["2026"], "type": "integer" },
      { "key": "b", "label": "Second half", "group": ["2026"], "type": "integer" } ],
    "rows": [
      { "region": "North", "house": "Harbour museum", "a": 19480, "b": 22950 },
      { "region": "North", "house": "Observatory", "a": null, "b": 2890 } ] },
  "frame": { "width": 560, "height": 200, "unit": "pt", "padding": 16 } }
```

The table is as wide as its frame; the height follows from the rows. If a column has no room there, because a word is
wider than its place, the table becomes as wide as its columns need. If 16,384 points are not enough, the error is
`table.fit`. No column is cut.

### Table

| Key | Value |
| --- | --- |
| `title`, `note` | Optional text above and below the table. |
| `locale` | Optional BCP 47 tag, as in ``NumberText``. |
| `columns` | 1 to 24 columns. |
| `rows` | 1 to 500 objects with a value for every column. `null` is a missing value and drawn as a dash. |

### Columns

| Key | Value |
| --- | --- |
| `key`, `label` | The name in the rows, and the heading. |
| `type` | `text` (default), `number`, `integer`, `percent`, `currency`, `date`, `time` or `boolean`. |
| `index` | `true` for the leading columns that name the rows. |
| `group` | 1 to 4 headings above the label, from the outside in. Neighbours with equal headings share one. |
| `decimals` | Fixed fraction digits of `number` and `percent`, 0 to 6. |
| `currency` | ISO 4217 code, required for `currency`. |
| `unit` | Written after a `number` or `integer`. |
| `display` | `value` (default), `filledCircle` or `filledCircleWithValue`, for `number`, `integer` and `percent`. |
| `maximum` | The steps of a filled circle, 2 to 12. Four without it. |

Equal neighbours in index columns merge into one cell, on every level but the last, and only within the
same outer cell. Rows are never sorted, so rows of one group have to stand together.

Numbers and times stand at the end of their column. A `percent` is a fraction: `0.96` is `96%`. A `date` is
`YYYY-MM-DD`; German and French tables write day, month and year. Text is shown as supplied, without
reading Markdown in it.

### Filled circles

A column with `"display": "filledCircle"` draws each value as a circle that fills up, for ratings and
progress. A `number` or `integer` runs from 0 to `maximum`. A `percent` runs from 0 to 1. Values between two
steps go to the nearest one, but only zero is empty and only the maximum is full, so 97% never looks finished.
`filledCircleWithValue` writes the number beside the circle. A missing value stays a dash.

```json
{ "key": "speed", "label": "Speed", "type": "integer", "display": "filledCircle" }
```

A value outside of the range is an error.

A value of the wrong type, a key that is missing or unknown, and a date that does not exist are errors with
their JSON pointer.
