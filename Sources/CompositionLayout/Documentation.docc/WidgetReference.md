# Widget reference

Every tag the layout knows, the attributes it reads, and what it draws.

## Overview

Tags are matched by their canonical name (see CompositionMarkup's article "The widget markup
language"), so `<Card>` and `<card>`, `<Table.Row>` and `<table-row>` are the same widget. In the
tables below, the ChatKit spelling comes first and the export spelling follows when it differs.

Every widget also reads the box attributes described in <doc:StylingAndUnits>: spacing, size,
flex, background, border and radius. The attributes listed here are the ones specific to a tag.

Interactive widgets are drawn in their saved state. Actions such as `onClickAction` never run,
and the layout notes `archivedControl` for each control.

## Containers

| Tag | Axis | Attributes and behavior |
| --- | --- | --- |
| `Basic` | vertical | A root without chrome. |
| `Box` | vertical, or horizontal with `direction="row"` | A plain flex container. |
| `Row` | horizontal | Children are centered across the row unless `align` says otherwise. |
| `Col` | vertical | |
| `Card` | vertical | Defaults: padding 16, gap 8, radius 16, 1 pt border, elevated surface. `size`: `sm` 360, `md` 480, `lg` 640 pt as the largest width, `full` for the whole width. `status`: a string or `{ text, icon, favicon, frame }`, drawn as a line above the card. `confirm`, `cancel`: a string or `{ label, action }`, drawn as a footer row of buttons. `collapsed`: only the status is drawn. |
| `ListView` / `listview` | vertical | Gap 4. `limit`: the first items and a "Show more (N)" line. `status` as on a card. |
| `ListViewItem` | horizontal | A row of its children, centered. |
| `list-item`, `grid-item` (export) | vertical | |
| `Form` | vertical | Drawn as a box; submission never runs. |
| `Transition`, `pressable` | vertical | Drawn as a box of their children. |
| `Grid` | grid | `columns`: a number or `"repeat(N, …)"` (default 2, at most 24). Children fill rows left to right; a child's `colSpan` or `span` takes several columns. `gap`, `rowGap`, `columnGap`. |
| `list` (export) | vertical | Each child becomes a row of a marker and the child. `marker={<Icon …/>}` replaces the bullet. |

HTML-like tags in exports, `span`, `p`, `div`, `section`, `article`, `main`, `nav`, `kbd`, `math`
and `escape`, are drawn as vertical boxes without a diagnostic. Any other unknown tag is drawn as
a vertical box of its children and noted as `unknownTag`.

## Text

| Tag | Type scale | Default weight and color |
| --- | --- | --- |
| `Text` / `text` | `3xs` 9, `2xs` 10, `xs` 12, `sm` 14, `md` 16 (default), `lg` 18, `xl` 20 pt | regular, primary text |
| `Title` / `title` | `sm` 16, `md` 20 (default), `lg` 24, `xl` 28, `2xl` 32, `3xl` 36, `4xl` 40, `5xl` 48 pt | semibold, primary text |
| `Caption` / `caption` | `sm` 12, `md` 13 (default), `lg` 14 pt | regular, secondary text |
| `Label` / `label` | `xs` 12, `sm` 13 (default), `md` 14, `lg` 16 pt | medium, secondary text |
| `Markdown` / `markdown` | as `Text` | as `Text` |
| `link`, `a` | as `Text` | drawn as a link, never followed |
| `b`, `strong`, `em`, `i` | as `Text` | bold or italic |
| `codeblock` | 14 pt monospaced on a tinted panel | |

The text is the `value` attribute (`code` for a code block), or else the element's text children.
It is read as inline Markdown: `**bold**`, `*italic*`, code in backticks, `~~strike~~`, `[links](…)`,
lines starting with `- ` as bullets and `#` headings. Character references are decoded.

| Attribute | Values |
| --- | --- |
| `size` | a token from the scale above |
| `weight` | `normal` or `regular`, `medium`, `semibold`, `bold` |
| `color` | any color (see <doc:StylingAndUnits>) |
| `italic`, `lineThrough` | booleans |
| `textAlign` or `align` | `start` (default), `center`, `end` |
| `truncate` | cut to one line with an ellipsis |
| `maxLines` | cut after that many lines with an ellipsis |
| `minLines` | reserve the height of that many lines |

Text that has to be cut without `truncate` or `maxLines` is noted as `truncated`.

## Content

| Tag | Attributes and behavior |
| --- | --- |
| `Badge` / `badge` | `label` or text children. `color` (default secondary), `variant`: `soft` (default), `solid`, `outline`, `ghost`. `size`: `sm` (20 pt high), `md` 22, `lg` 26. `pill` (default true). |
| `Icon` / `icon` | `name`: one of the 63 ChatKit icon names, a Lucide name, or `lucide:<name>`; unknown names draw a neutral symbol and note `unknownIcon`. `size`: `3xs` 10, `2xs` 11, `xs` 12, `sm` 14, `md` 16 (default), `lg` 20, `xl` 24, `2xl` 28, `3xl` 32 pt. `color` (default primary text). |
| `Image` / `image`, `img`, `AsyncImage` | `src="asset:ID"` draws a picture the caller handed over, with `fit`, `alt` and `radius`: see <doc:LocalPictures>. Images are never fetched: any other source is a neutral frame, 64 pt high unless sized, noted as `imageNotLoaded`. `flush` images stay inside the padding. |
| `Divider` / `divider`, `hr` | A rule across the parent: horizontal in a column, vertical in a row. `size` (thickness, default 1), `spacing` (space on both sides), `color` (default subtle border), `flush` (reaches a card's edges through its padding). |
| `Spacer` / `spacer` | Takes free space along the parent's axis (`flex` 1 by default). `minSize` keeps at least that much. |
| `br` | A 4 pt spacer. |
| `cite`, `filecite` (export) | Citation markers; they take no space. |

## Overlays and shapes

`Overlay`, `OverlayItem` and `Shape` are additions of this engine: see <doc:OverlaysAndShapes>.

## Controls

| Tag | Attributes and behavior |
| --- | --- |
| `Button` / `button` | `label` or text children. `style`: `primary` (solid, default) or `secondary` (outline). `color`, `variant` (`solid`, `soft`, `outline`, `ghost`). `size`: control heights `3xs` 22 … `3xl` 48 pt, default 32. `iconStart`, `iconEnd`, `iconSize`. `pill` (default true), `block` (full width), `uniform` (square, for an icon only), `disabled` (half opacity). |
| `Checkbox` / `checkbox` | `label` or text children; `checked` or `defaultChecked`. |
| `Input` / `input` | `value` or `defaultValue`, else `placeholder`. `inputType="password"` masks the value. `size`, `pill`. |
| `Textarea` / `textarea` | As input; `rows` (default 3) sets the height. |
| `Select` / `select` | As input; the selected option's label from `options` is shown, with a chevron. |
| `DatePicker` / `date-picker` | As input, with a calendar symbol. |
| `RadioGroup` / `radio-group` | Options from `options={[{ label, value, disabled }]}` (ChatKit) or `<radio>` children (exports); `defaultValue` or `value` selects one. `direction="row"` lays the options out in a row. Disabled options are dimmed. |
| `SegmentedControl` / `segmented-control` | `options={[{ label, value }]}`; `defaultValue` or `value` selects one. `size`, `block` (full width). Without options it is drawn as a placeholder. |

## Data

| Tag | Reference |
| --- | --- |
| `Table` / `table` | See <doc:ChartsAndTables>. |
| `Chart` / `chart` | See <doc:ChartsAndTables>. |

## Placeholders

`svg` and `entity` are known but not drawn in this version: a labeled frame stands in and the
layout notes `notYetSupported`. A chart whose data, series or x key cannot be read is drawn the
same way.

## Diagnostics

``CompositionRenderer/layout(markup:)`` returns every note in ``RenderedWidget/diagnostics``. A
note has a ``Diagnostic/Severity``, a ``Diagnostic/Code``, a message and the path of the widget
it concerns, such as `card/row[0]/badge[2]`.

| Code | Severity | Meaning |
| --- | --- | --- |
| `unknownTag` | warning | A tag outside the vocabulary; drawn as a vertical box of its children. |
| `notYetSupported` | warning or info | A known tag or prop that is not drawn yet; a placeholder or an approximation stands in. Table `rowSpan` and `colSize` are noted this way. |
| `expressionNotEvaluated` | info | An attribute or child holds template code; the default is used. |
| `unknownIcon` | info | An icon name outside the catalogue. |
| `imageNotLoaded` | info | An image without a local asset, or a favicon; a frame stands in. |
| `overflow` | warning | Content needs more room than it has. |
| `truncated` | info | Text or axis labels were cut or thinned to fit. |
| `archivedControl` | info | An interactive control drawn in its saved state. |

A widget with no warnings is drawn as written; info notes only record what the static picture
leaves out.
