# ``CompositionTemplates``

Turn admitted R0 profile requests into widget markup that the widget engine draws.

## Overview

The 29 R0 profiles of CompositionCore, from a scalar card to a multi-panel figure, describe *what*
to show as structured JSON. ``ProfileTemplates`` lowers an admitted request to a widget tree in
ChatKit's spelling, so it is drawn by the same layout as any other widget markup.

```swift
import CompositionTemplates
import CompositionLayout

let templates = try ProfileTemplates.bundled()
let lowered = try templates.lower(json: requestData, bindings: AssetBindings())
print(lowered.markup)                       // the widget markup, for inspection or reuse
let result = CompositionRenderer(width: lowered.width).layout(lowered.element)
```

Templates only arrange what the request states. They compute only what a profile names, such as
a delta, a progress fraction or a count of completed items; they never infer a shared scale across
panels; and they draw an asset without artwork as a framed placeholder. Omitted
parameters take the registry's schema defaults. ``ProfileTemplates/Result/notes`` lists anything
that could not be shown as asked.

Pass the kinds of the renderer's local pictures as `artwork` to draw them instead of placeholders;
CompositionDiagrams does so with its options.

The request's `style.variant` picks the outer frame: `plain` (surface), `outlined` (bordered,
rounded) or `filled` (secondary surface, rounded). The frame's `padding` is kept.

Numbers are written by ``NumberText``, which implements R0's `numberFormat` values without the
platform's locale data, so the same request gives the same text everywhere.

A document with a `table` in place of a `profile` is a ``DataTable``: typed columns, nested headings
for rows and columns, and an error for every value that does not fit its column. See <doc:DataTables>.
One with a `kanban` is a ``KanbanBoard``: cards in one column for each state. See <doc:KanbanBoards>.
One with a `gantt` is a ``GanttChart``: the tasks of a plan over its days. See <doc:GanttCharts>.
One with a `journey` is a ``UserJourney``: how good each step of something felt. See <doc:UserJourneys>.
One with an `argument` is an ``ArgumentGraphic``: a strategy house, points of equal rank or steps. See
<doc:ArgumentGraphics>. One with an `outline` is an ``OutlineGraphic``: levels, rings, groups, a hub, a cycle, people,
quotes, a hierarchy, milestones, a table of statements, changes, a roadmap, a portfolio, a chain, reasons, choices, drivers, questions or a process. See <doc:OutlineGraphics>.
One with a `figure` is a ``MessageFigure``: a message with diagrams of any renderer. See <doc:MessageFigures>.

``SpecimenCatalog`` reads the 87 synthetic specimens in `Examples/Catalog/R0/specimens.json` and
admits each request; `composition-render --specimens` renders them all.

## Topics

### Lowering
- ``ProfileTemplates``
- ``NumberText``

### Tables
- <doc:DataTables>
- ``DataTable``

### Boards
- <doc:KanbanBoards>
- ``KanbanBoard``
- <doc:GanttCharts>
- ``GanttChart``
- <doc:UserJourneys>
- ``UserJourney``

### Arguments
- <doc:ArgumentGraphics>
- ``ArgumentGraphic``

### Outlines

- <doc:OutlineGraphics>
- ``OutlineGraphic``

### Figures with a message

- <doc:MessageFigures>
- ``MessageFigure``

### Examples
- ``SpecimenCatalog``
