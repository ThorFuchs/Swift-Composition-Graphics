# Styling and units

The box attributes every widget reads, the units they use, and how colors resolve against the theme.

## Overview

Widget markup follows ChatKit's conventions: spacing counts in units of 4 points, sizes are
points, and colors are semantic names that the theme resolves for light or dark appearance.

## Units

| Kind of value | Written as | Means |
| --- | --- | --- |
| Spacing: `gap`, `rowGap`, `columnGap`, `padding`, `margin`, divider `spacing` | a number, `"N"` or `"Npx"` | `gap={3}` is 12 pt; `"12px"` is 12 pt |
| Length: `width`, `height`, `minWidth`, `maxWidth`, `minHeight`, `maxHeight`, `size`, `minSize`, `maxSize` | a number, `"Npx"` or `"N%"` | points, or a fraction of the space the parent offers; `"auto"` is ignored |
| Radius: `radius` | a token or a number | `none` 0, `2xs` 2, `xs` 4, `sm` 6, `md` 8, `lg` 12, `xl` 16, `2xl` 20, `3xl` 24, `4xl` 32 pt; `full` (or `"50%"`, `"100%"`) rounds fully |
| Aspect ratio: `aspectRatio` | a number or `"16 / 9"` | width divided by height |

`padding` and `margin` take one spacing value for all sides, or an object with any of `x`, `y`,
`top`, `bottom`, `left` or `start`, and `right` or `end`: `padding={{ x: 4, top: 2 }}`.

`size` sets both `width` and `height`; `minSize` and `maxSize` set both minimums or both maximums.
On a chart, `height` is the height of the plot, not of the whole widget. On a card, `size` is a
token (see <doc:WidgetReference>).

## Flex layout

| Attribute | Values | Effect |
| --- | --- | --- |
| `direction` | `row`, `col` | The axis of a `Box` (vertical by default). |
| `gap` | spacing | Space between children; `rowGap` and `columnGap` override it per axis. |
| `align` | `start`, `center`, `end`, `stretch`, `baseline` | Placement across the axis. Rows center by default; columns stretch. |
| `justify` | `start`, `center`, `end`, `between` (or `space-between`), `around`, `evenly`, `stretch` | Free space along the axis. |
| `wrap` | `wrap`, `wrap-reverse` (drawn as `wrap`), or a boolean | Rows break onto further lines. |
| `flex` | a number, `auto`, `1 1 auto` | Share of the free space along the parent's axis. `grow` does the same. |

Children of a row first take their natural widths. When they do not fit, each shrinks in
proportion to how much it can give, down to its smallest width (its longest word, or the sum of
its rigid parts). Content that still does not fit is noted as `overflow`. Free space goes to
children with `flex`, else is spread by `justify`.

## Fill, border and radius

| Attribute | Values |
| --- | --- |
| `background` | a surface name or any color |
| `border` | a width in points; `{ size, color, style }`; or per edge, `{ top, right, bottom, left, x, y }`, each a width or such an object. `style` is `solid`, `dashed` or `dotted`; `double`, `groove`, `ridge`, `inset` and `outset` are drawn solid. Widths are clamped to 0.5 … 8 pt. |
| `radius` | see Units |

## Colors

A color attribute (`color`, `background`, a border's `color`, a chart series' `color`) takes:

| Written | Resolves to |
| --- | --- |
| `prose`, `primary`, `emphasis`, `default` | primary text |
| `secondary`, `tertiary` | secondary and tertiary text |
| `success`, `warning`, `caution`, `danger` (`error`), `info`, `discovery` | status colors |
| `subtle`, `border`, `strong` (also `border-subtle`, `border-default`, `border-strong`) | border colors |
| `surface`, `surface-secondary`, `surface-tertiary`, `surface-elevated`, `surface-elevated-secondary` | surfaces (for `background`) |
| `blue`, `purple`, `orange`, `green`, `red`, `yellow`, `pink` | the chart palette |
| `blue-500`, `gray-100`, … `-50` to `-950` | a hue's primitive shade; 500 is the hue itself |
| `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb(…)`, `rgba(…)`, `transparent` | that color |
| `{ light: …, dark: … }` | the value for the theme's appearance |
| `white`, `black` | white, black |

Names are case-insensitive. A value that does not resolve keeps the widget's default color.

## Themes

``WidgetTheme/light`` and ``WidgetTheme/dark`` are the built-in themes. A theme holds the text,
status, surface, border and chart colors, the primitive hues, and the font family names. The
CompositionTokens module reads a theme from W3C design tokens, so a design system can restyle
every widget without touching the markup.

## Fonts and text measurement

Text is set in Source Sans 3 (seven weights and italics) and code in Cascadia Mono. The default
``UIFontMetrics`` measures with their advance widths, without kerning, so the layout is the same
on every platform. ``StandardFontMetrics`` measures with Helvetica and Courier widths instead.
Any other ``TextMeasurer`` can be injected; the PDF writer must then draw with the same faces.
