# Argument graphics

Show what a statement rests on: a strategy house, points of equal rank, or steps that build on each other.

## Overview

An argument graphic is a document of the `composition` language with an `argument` in place of a `profile`.
Like a data table, it is not one of the 29 R0 profiles.

```json
{ "schemaVersion": 1,
  "argument": {
    "message": "Regular guests carry the café through the winter",
    "units": [
      { "id": "goal", "text": "Half of the guests come every week" },
      { "id": "pillars", "group": "peers", "items": [
        { "id": "menu", "title": "Menu", "text": "A new soup every day" },
        { "id": "place", "title": "Place", "text": "Warm seats by the window" } ] } ],
    "relations": [ { "kind": "supports", "from": "pillars", "to": "goal" } ],
    "layout": { "prefer": "house" } },
  "frame": { "width": 640, "height": 360, "unit": "pt", "padding": 16 } }
```

The document says what the parts mean. Where they stand is a preference. So a graphic shows only what is
stated: points of equal rank look alike, an order is not drawn as a cause, and a house needs the relations
that its layers show.

### Argument

| Key | Value |
| --- | --- |
| `title` | Optional text above the graphic. |
| `message` | Optional, what the whole graphic says, in a sentence. It becomes the heading. |
| `locale` | Optional BCP 47 tag. German and French graphics name the relations in their language. |
| `units` | 1 to 6 parts from top to bottom. Exactly one of them is a group. |
| `relations` | Optional, what the units do for each other. |
| `layout` | Optional, the preferred arrangement and the size of the text. |

### Units

| Key | Value |
| --- | --- |
| `id` | The name of the unit or point, which stands in the document once. It is not drawn. |
| `title` | A few words. A point has a title, a text or both. |
| `text` | The statement. |
| `short` | Optional, a shorter wording of the text. |
| `icon` | Optional, the name of an icon above the words, or beside them in rows. |
| `figure` | Optional, a number that stands large above the words, as it should be written. |
| `points` | Optional, 1 to 6 texts that belong to the statement, such as the initiatives of a pillar. |
| `group` | Makes the unit a group: `peers` for points of equal rank, `ranking` for points with the most important first, `steps` for points in an order. |
| `items` | The 2 to 8 points of the group, with `id`, `title`, `text`, `short`, `icon`, `figure` and `points`. |
| `current`, `target` | Optional for `steps`, the IDs of the step that is reached and the one that is aimed at. |
| `turn` | The ID of the lowest step of a `valley`, which is neither the first nor the last. |

### Relations

| Key | Value |
| --- | --- |
| `kind` | `supports` if the first is a reason for the second, `enables` if it makes the second possible. |
| `from`, `to` | The IDs of two units that stand next to each other. |

### Layout

| `prefer` | Group | Drawing |
| --- | --- | --- |
| `house` | `peers` | A goal as the roof, 2 to 6 pillars that support it, and below them the units that carry each layer |
| `layers` | `peers` | The same parts as a house, without a roof |
| `columns` | `peers`, `ranking` | Side by side, the default for up to 4 points |
| `grid` | `peers`, `ranking` | Row by row, the default for more than 4 points |
| `phases` | `steps` | Arrows from left to right, the default |
| `stairs` | `steps` | A staircase that goes up to the right |
| `valley` | `steps` | Down to the step `turn`, and up again. The height is not a value. |
| `pyramid` | `steps` | Layers, with the first step at the bottom. Their width is not a value. |
| `rows` | all | Below each other |

`fontSize` has a `minimum` and a `preferred` size of the points' text: 10, 12, 14, 16, 18 or 20 points. Without
it, the text has 14 points and at least 12.

### Room

The width is the frame's, and the graphic is never higher than its frame. If the preferred drawing has no room,
these are tried in turn:

1. Smaller text, down to the minimum.
2. The short wording, for every point that has one.
3. Rows in place of the preferred arrangement.

Steps 2 and 3 are reported as ``ProfileTemplates/Limitation/shortWording`` and
``ProfileTemplates/Limitation/otherArrangement``. If nothing fits, the error is `argument.fit`. A text is never
cut, and a word is never broken.

``ProfileTemplates`` does not measure text. Its result has the other drawings as
``ProfileTemplates/Result/alternatives``, and the engine of CompositionDiagrams picks the first that fits.
