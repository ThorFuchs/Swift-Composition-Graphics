# CP-R0 profile catalogue

29 design profiles in 11 semantic families. Kind is orthogonal to the model/family/profile taxonomy. Each exact input and parameter contract is referenced in [profiles.json](profiles.json). All profiles have Simple, Advanced and Showcase [declarations](../../Examples/Catalog/R0/specimens.json). No renderer admission.

## Components

| Family | Profile | Semantic input |
| --- | --- | --- |
| Scalar | `scalar-card` | One labeled numeric scalar. |
| Scalar | `delta-card` | A current scalar and an explicit comparable baseline. |
| Scalar | `progress-card` | Value in an explicit increasing progress domain. |
| Scalar | `range-card` | A closed interval in an explicit domain, with optional reference marker. |
| Series | `trend-card` | Ordered observations, no implicit interpolation or gap imputation. |
| Comparison | `comparison-card` | Exactly two explicitly labeled comparable scalars. |
| Record | `key-value-card` | Ordered labeled fields with explicit null values. |
| Record | `fact-sheet` | A record partitioned into named sections; no arbitrary child graphics. |
| Status | `status-card` | One explicitly supplied status, never inferred. |
| Status | `checklist-card` | Ordered distinct items with explicit states; no editable controls. |
| Text | `quotation-card` | Text quoted by the caller and optional attribution. |
| Text | `definition-card` | Term and definition; optionally context. |
| Text | `callout-card` | A message with explicit semantic emphasis. |
| Media | `figure-card` | A caller-bound image or graphic with caption; no remote fetching. |

## Composites

| Family | Profile | Semantic input |
| --- | --- | --- |
| Collection | `metric-strip` | Ordered same-kind labeled scalars in one unwrapped row or column. |
| Collection | `metric-grid` | Ordered same-kind labeled scalars in a rectangular grid. |
| Collection | `card-collection` | Ordered heterogeneous local component instances (no externally rendered graphics). |
| Comparison | `side-by-side` | Exactly two labeled panels, aligned for visual comparison. |
| Comparison | `before-after` | Two caller-designated temporal states of one subject; not an inferred difference. |
| Comparison | `scorecard` | Ordered actual/target pairs with declared direction; no aggregate invented. |
| Editorial | `fact-board` | Grouped factual record plus optional independent graphic evidence. |
| Editorial | `executive-summary` | Title, prioritized metrics, optional evidence and explicit conclusion. |
| Editorial | `profile-sheet` | Named subject with identity metadata and optional figure and supporting panels. |
| Editorial | `explanatory-figure` | Primary graphic with explicit ordered explanatory panels and caption. |
| Multi-Figure | `figure-grid` | Ordered collection of caller-bound graphic panels of independent semantics. |
| Multi-Figure | `small-multiples` | Repeated comparable panel declarations with exact shared profile and declared comparison contract. |
| Multi-Figure | `multi-panel-figure` | Named ordered independently declared panels and shared caption. |
| Multi-Figure | `dashboard-board` | Static named sections carrying independent local compositions or external artifacts. |

## Freeform

| Family | Profile | Semantic input |
| --- | --- | --- |
| Authored Composition | `freeform` | One fully authored static scene tree; not a data projection. |

