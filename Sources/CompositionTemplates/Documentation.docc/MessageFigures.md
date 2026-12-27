# Message figures

Show a message with the diagrams that carry it, and beside them numbers, points and quotes.

## Overview

A message figure is a document of the `composition` language with a `figure` in place of a `profile`. The diagrams can
come from any renderer. The document names them, and the caller hands them over as assets.

```json
{ "schemaVersion": 1,
  "figure": {
    "message": "Saturday carries the week",
    "items": [
      { "kind": "diagram", "asset": "loans", "alt": "Loans per day", "title": "Loans per day" },
      { "kind": "number", "value": "731", "text": "loans on Saturday" },
      { "kind": "point", "title": "Families", "text": "They come when both parents are free" },
      { "kind": "quote", "text": "On Saturday I need two more hands.", "by": "Head of the lending desk" } ],
    "source": "Loan system, April" },
  "frame": { "width": 680, "height": 360, "unit": "pt", "padding": 16 } }
```

### Figure

| Key | Value |
| --- | --- |
| `message` | What the figure says, in a sentence. It is the heading. |
| `title` | Optional text above the message. |
| `locale` | Optional BCP 47 tag for the quotation marks and the word “Source”: English, German or French. |
| `items` | 1 to 4 diagrams and up to 8 numbers, points and quotes. |
| `source` | Optional, where the data comes from. |
| `layout` | Optional: `prefer`, `emphasis`, and `fontSize` with `minimum` and `preferred`. |

| `kind` | Fields |
| --- | --- |
| `diagram` | `asset`, its ID; `alt`, what it shows for people who can't see it; optional `title` |
| `number` | `value`, as it should be written; `text`, what it counts |
| `point` | `text`; optional `title` |
| `quote` | `text`, without quotation marks; optional `by` |

### Drawing the diagrams

``MessageFigure/diagramWidths(in:)`` says how wide each diagram will be. A diagram drawn at that width is shown at its own
size, so its text is as large as it should be. A wider one is made smaller, and a smaller one keeps its size. Below 90
percent of its size, the note `reduced` says that its text may be too small to read. Hand the drawing over with
`addDrawing(_:pdf:svg:png:size:)` of `LocalAssets`, best with a transparent background.

The widths are those of the preferred arrangement. If the figure is noted as taking another one, a diagram can have another
width there. The caller keeps the record of where a drawing comes from: the figure knows only its ID.

`addDrawing` throws if a file is damaged, so a drawing that failed never becomes an empty place without a word. Leave its
asset out, and the other diagrams are drawn as they would be.

Without its asset, a frame with the `alt` text stands in, noted as ``ProfileTemplates/Limitation/assetPlaceholder``.

### Room

| `prefer` | Arrangement |
| --- | --- |
| `beside` | The words to the right of the diagrams. The first choice for one diagram with words. |
| `below` | The diagrams side by side and the words below them. The first choice for everything else. |
| `rows` | Everything below each other. |

With the `emphasis` `first`, the first diagram is larger and the others stand at its side. It counts only for `below`.

The width of the frame is kept, and the height follows from the content. Where an arrangement has no room, the next one
of the table is taken and noted as ``ProfileTemplates/Limitation/otherArrangement``. If a word is wider than its place
in the smallest size, the error is `figure.fit`. No text is cut.
