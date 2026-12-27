# Kanban boards

Show which pieces of work are in which state, and where work piles up.

## Overview

A Kanban board is a document of the `composition` language with a `kanban` in place of a `profile`. Like a
data table, it is not one of the 29 R0 profiles.

```json
{ "schemaVersion": 1,
  "kanban": {
    "columns": ["Ideas", "Research", "Recording", "Published"],
    "cards": [
      { "column": "Ideas", "card": "Night trains" },
      { "column": "Recording", "card": "Ferry captains", "assignee": "Mia", "ticket": "POD-6", "priority": "high" },
      { "column": "Published", "card": "Street musicians" } ] },
  "frame": { "width": 640, "height": 320, "unit": "pt", "padding": 16 } }
```

The height follows from the cards. The width is the frame's, unless a column would become narrower than 132
points. Then the board is wider than its frame. It also becomes wider if a word of a heading has no room in its column. If 16,384
points are not enough, the error is `kanban.fit`.

### Board

| Key | Value |
| --- | --- |
| `title` | Optional text above the board. |
| `locale` | Optional BCP 47 tag. German and French boards name the priority in their language. |
| `columns` | Optional, 1 to 24 names from left to right, including empty columns. Without it, the columns follow the cards. |
| `cards` | 1 to 500 cards, from top to bottom in each column. |

### Cards

| Key | Value |
| --- | --- |
| `column` | The state the work is in. |
| `card` | The piece of work. Each stands on the board once. |
| `assignee` | Optional, who works on it. |
| `ticket` | Optional, its number elsewhere. |
| `priority` | Optional: `veryHigh`, `high`, `low` or `veryLow`, drawn as an arrow with a word. |

The number beside a heading counts the cards of the column. Text is shown as supplied, without reading
Markdown in it. A card that appears twice, a column that is not in the list and an unknown key are errors
with their JSON pointer.
