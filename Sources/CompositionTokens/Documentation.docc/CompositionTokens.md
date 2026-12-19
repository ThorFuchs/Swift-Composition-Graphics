# ``CompositionTokens``

Read the widget theme from W3C design tokens, and write the built-in theme as tokens.

## Overview

A `WidgetTheme` decides every color and font family the widgets use. This module reads one from a
DTCG 2025.10 resolver document with Swift-DesignTokens, so a design system can restyle widgets
without changing their markup.

```swift
import CompositionTokens
import CompositionLayout
import DesignTokens

let resolver = try DTCGResolver(data: data)
let dark = try WidgetThemeTokens.theme(resolver: resolver, appearance: .dark)
let renderer = CompositionRenderer(theme: dark, width: 480)
```

### Token paths

| Path | Type | Theme value |
| --- | --- | --- |
| `widget.text.prose`, `.secondary`, `.tertiary` | color | text colors (`color="secondary"` …) |
| `widget.status.success`, `.warning`, `.danger`, `.info`, `.discovery`, `.caution` | color | status colors |
| `widget.surface.default`, `.secondary`, `.tertiary`, `.elevated`, `.elevatedSecondary` | color | surfaces (`background="surface-elevated"` …) |
| `widget.border.default`, `.subtle`, `.strong` | color | border colors |
| `widget.chart.blue`, `.purple`, `.orange`, `.green`, `.red`, `.yellow`, `.pink` | color | the chart palette, in series order |
| `widget.hue.<name>` | color | the 500 shade of a primitive hue (`blue-500`); other shades are mixed from it |
| `widget.font.sans`, `widget.font.mono` | fontFamily | family names carried on the theme |

The resolver's `appearance` modifier, with contexts `light` and `dark`, picks the appearance;
``WidgetThemeTokens/theme(resolver:appearance:context:)`` sets it for you. Any path the document
leaves out keeps the built-in value.

`widget.font.*` is carried on the theme only. Layout and output use the faces whose metrics the
engine has (Source Sans 3 and Cascadia Mono, or Helvetica and Courier), because text widths must
match the faces that are drawn.

### Starting from the built-in theme

``WidgetThemeTokens/builtInResolverDocument()`` returns the built-in light and dark themes as a
resolver document; `Themes/widget.resolver.json` in the repository is that document. It resolves
back to the built-in themes exactly, so a designer can copy it and change only what they need.
The `composition-render --export-tokens` command prints it.

## Topics

### Themes from tokens
- ``WidgetThemeTokens``
