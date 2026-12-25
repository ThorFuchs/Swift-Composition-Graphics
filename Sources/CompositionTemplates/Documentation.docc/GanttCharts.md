# Gantt charts

Show when the tasks of a plan begin and end, and which of them overlap.

## Overview

A Gantt chart is a document of the `composition` language with a `gantt` in place of a `profile`. Like a data
table, it is not one of the 29 R0 profiles.

```json
{ "schemaVersion": 1,
  "gantt": {
    "title": "Spring exhibition",
    "tasks": [
      { "section": "Plan", "task": "Collect wishes", "start": "2027-03-01", "end": "2027-03-05", "state": "done" },
      { "section": "Plan", "task": "Write the plan", "start": "2027-03-08", "end": "2027-03-10", "state": "done" },
      { "section": "Plan", "task": "Plan approved", "start": "2027-03-11" },
      { "section": "Build", "task": "Hall", "start": "2027-03-12", "end": "2027-03-24", "state": "active", "critical": true },
      { "section": "Build", "task": "Texts", "start": "2027-03-15", "end": "2027-03-22", "state": "open" },
      { "section": "Open", "task": "Trial day", "start": "2027-03-25", "end": "2027-03-26", "critical": true },
      { "section": "Open", "task": "Opening", "start": "2027-03-27" } ] },
  "frame": { "width": 720, "height": 360, "unit": "pt", "padding": 16 } }
```

Every task has a row, in the given order. Its bar covers all its days, the first and the last included. The
lines mark days, weeks, months, quarters or years, whichever fit the plan and the frame. Weeks begin on Monday.

The height follows from the tasks. The width is the frame's, but at least 360 points without the padding.

### Chart

| Key | Value |
| --- | --- |
| `title` | Optional text above the chart. |
| `locale` | Optional BCP 47 tag. German and French charts write months and the legend in their language. |
| `tasks` | 1 to 300 tasks, from top to bottom. |

### Tasks

| Key | Value |
| --- | --- |
| `section` | Optional, the part of the plan. Either every task has one or none has, and the tasks of a section follow one another. |
| `task` | What is done. A section has each task once. |
| `start` | The first day, as `YYYY-MM-DD`. |
| `end` | Optional, the last day. Without it, the task is a milestone: a diamond with its day beside it. |
| `state` | Optional: `done`, `active` or `open`. |
| `critical` | Optional: whether a delay would delay the whole plan. Such a task has a red outline and a bold name. |

A legend explains the marks when a task has a state or is critical. When only some tasks have a state, the
bars of the others are empty and the legend says that their state is not stated. A bar is at least 3 points
wide, so in a plan over many years a short task looks longer than it is.

A day that does not exist, a task that ends before it starts, a section in two places and an unknown key are
errors with their JSON pointer.
