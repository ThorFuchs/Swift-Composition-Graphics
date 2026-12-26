# Outline graphics

Show points in words as levels, rings, groups, a hub, a cycle, people, quotes, a hierarchy, milestones, a table of
statements, changes, a roadmap, a portfolio, a chain of statements, reasons, choices, drivers, questions or a process.

## Overview

An outline graphic is a document of the `composition` language with an `outline` in place of a `profile`.
Like a data table, it is not one of the 29 R0 profiles.

```json
{ "schemaVersion": 1,
  "outline": {
    "message": "Daily habits carry the rare occasions",
    "form": "pyramid",
    "items": [
      { "title": "Feast", "text": "Once a month" },
      { "title": "Dinner with friends", "text": "Every weekend" },
      { "title": "Bread, soup, salad", "text": "Every day" } ] },
  "frame": { "width": 640, "height": 360, "unit": "pt", "padding": 16 } }
```

Every form reads a list of items, one per row, in the order they are read. A tree is the same list with a `parent`
in its rows, and groups are the same list with a `group`. For steps that build on each other, a strategy house or
points of equal rank, use an <doc:ArgumentGraphics>.

### Outline

| Key | Value |
| --- | --- |
| `title` | Optional text above the graphic. |
| `message` | Optional, what the whole graphic says, in a sentence. It becomes the heading. |
| `locale` | Optional BCP 47 tag for the graphic's own words: English, German or French. |
| `form` | What the picture says. |
| `items` | The items in the order they are read. |
| `layout` | Optional, the preferred arrangement `prefer`, and `fontSize` with `minimum` and `preferred`. |

### Forms

| `form` | Shows | Items | Fields besides `title` and `text` | Options |
| --- | --- | --- | --- | --- |
| `pyramid` | Levels from top to bottom | 2 to 8 | | `direction`: `up` (tip at the top) or `down` |
| `rings` | Layers around a core, the core first | 2 to 5 | | |
| `fields` | Four groups in two columns and two rows | up to 60 | `group` | `columns` and `rows`, two names each; `center`, the subject; `headings` |
| `groups` | 2 to 8 groups with their points | up to 60 | `group`, `stressed` | `headings`, `numbers` |
| `hub` | Points around their subject, more than six in a column on each side | 3 to 10 | `icon` | `center` (required), `arrows`: `none`, `in` or `out`; `headings` |
| `cycle` | Steps that begin again after the last | 3 to 8 | | `center`, `headings` |
| `sides` | Two groups against each other | up to 60 | `group` | `marks`: `none` or `plus-minus`; `headings` |
| `people` | People or things with a picture | 1 to 24 | `role`, `picture` | `crop`: `round` or `square` |
| `quotes` | What several people say | 2 to 12 | `role`, `picture` | `crop`: `round` or `square` |
| `organization` | Who reports to whom | up to 60 | `role`, `parent`, `picture`, `assistant`, but no `text` | `crop`: `round` or `square`; `levels`, a name for each level |
| `blocks` | A hierarchy in which a part is as wide as what stands on or below it | up to 60 | `parent` | `direction`: `down` (root at the top) or `up` |
| `milestones` | Events in their order | 2 to 16 | `period` (required), as it should be written | |
| `matrix` | Up to 7 things described by the same aspects, up to 16 | 2 to 80 | `column`, the thing, and `row`, the aspect (both required), but no `title` | `highlight`, the column that stands out; `columns` and `rows`, all things and aspects in their order |
| `shifts` | What changes | 1 to 10 | `before` and `after` (required), but no `text` | `columns`, two names in place of “From” and “To” |
| `roadmap` | Plans in up to 10 lanes over rough periods | up to 60 | `group`, the lane, and `start` (required), `end`, `milestone` | `periods` (required), 2 to 12 names from the first to the last |
| `portfolio` | Things placed by two judgements | 1 to 20 | `x` and `y` (required), from 0 at the low end to 100 at the high end; `size` | `axes` (required), `zones`, `highlight`, `size` |
| `chain` | Statements, each leading to the next | 2 to 6 | `link`, such as “therefore” | |
| `reasons` | Reasons that carry one conclusion together | 2 to 8 | | `conclusion` (required) |
| `choices` | Up to 16 questions with 2 to 6 options each | 2 to 80 | `row`, the question (required), and `chosen`, but no `title` | |
| `drivers` | A quantity and what it comes from | 2 to 40 | `value`, `parent`, `combine`, but no `text` | |
| `questions` | A question and the smaller ones that answer it | 2 to 40 | `parent`, `answer`: `yes`, `no` or `open` | |
| `process` | 2 to 7 steps, and below them 1 to 6 things that carry all of them | 3 to 13 | `part`: `step` or `support` | |

An item has a `title`, a `text` or both; people, positions, plans, drivers, questions and the things of a portfolio need the `title`, and a quote needs both. A `parent` is the `id` of another
item, or its title if it has no `id`. An item without a `parent` stands at the top, and there can be several.
An `assistant` is `true` for a position that assists its `parent`, such as an office or a legal adviser. It stands
beside the line, belongs to no level, and nobody can report to it.

The columns and rows of a `matrix` stand in the order in which they come up. A place can have several statements, which
become a list, or none, which stays empty. In a `roadmap`, `start` and `end` are names of `periods`, and without an
`end` a plan stays within its `start`. A `milestone` is `true` for an event, which has no `end`. Plans of a lane that
overlap stand below each other. For days and dates, use a Gantt chart: a roadmap shows no exact dates.

The `axes` of a `portfolio` are `x` and `y`, each with a `title` and the names of its `low` and `high` end. `zones` names its
four fields: top left, top right, bottom left, bottom right. `highlight` is the one that stands out. If the items have a
`size`, all have one, and the option `size` says what it is. The area of a circle shows it, down to a radius of 2.5 points.

A `chosen` option has a sign, so it doesn't depend on its color. `combine` says how the drivers below an item give its
value: `add`, `subtract`, `multiply` or `divide`. The first driver stands before the sign. The graphic writes the values as
they are and doesn't calculate, so whoever writes the document checks that they fit together.

In `groups`, `numbers` counts the points through all groups, and a `stressed` point stands out.

`headings` says how the names of groups, fields, sides, points and steps stand in their cards: `plain`, in bold above
the words, or `bar`, in a tinted bar of their own.

The `text` of a quote has no quotation marks: the graphic adds those of its `locale`. An `icon` is the name of an
icon; an unknown one is a diagnostic. A `picture` is the ID of an asset. Without the asset, the initials stand in, and the result notes it.
A field or an option that the form does not show is an error, so nothing in the data is dropped in silence.

### Room

The width of the frame is kept, and the height follows from the content. The height of the frame is not a limit.
Cards and levels grow with their text. If a word would break, the text gets smaller, down to `minimum`.
If that is not enough, or the text would stand in long, narrow columns, the graphic takes its next arrangement:

| `form` | Arrangements, the preferred one first |
| --- | --- |
| `pyramid` | `inside` (only items with a title or a text, not both), `beside`, `rows` |
| `rings` | `beside`, `rows` |
| `portfolio` | `inside` (names at the circles, only without a `text`), `beside`, `rows`; the last two have numbers and a list |
| `hub`, `cycle` | `radial`, `rows` |
| `organization` | `columns`, `hanging`, `rows` |
| `milestones` | `columns`, `alternating`, `rows`; from five events on, `alternating` first |
| every other | `columns`, `rows` |

`alternating` puts the events by turns above and below the line, so that each text has the room of two. Where an
`organization` has no place for the names of its levels beside them, they stand above each list.

Another arrangement than the preferred one is noted as ``ProfileTemplates/Limitation/otherArrangement``. If a word is
wider than a row in the smallest size, the error is `outline.fit`. No text is cut.

### Color

A graphic uses one color, the first of the series, in steps. The steps are the backgrounds `accent-1` to `accent-100`,
which widget markup can use as well. A style of the request changes the color of all steps at once.
