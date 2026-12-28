# ``CompositionTokens``

Read the widget theme from W3C design tokens, and write the built-in theme as tokens.

## Overview

A `WidgetTheme` decides every color and font family the widgets use. This module reads one from a
DTCG 2025.10 resolver document with Swift-Style-Engine, so a design system can restyle widgets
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

Text widths must match the faces that are drawn, so `widget.font.sans` takes effect for the families
whose metrics the engine has: `Source Sans 3` and `Inter`. Any other name is drawn in Source Sans 3.
Code is always Cascadia Mono. An app that uses Inter links the product `FontPackSans` of Swift-Fonts
(about 18 MB).

### The rounded theme

``WidgetThemeTokens/rounded(_:)`` is a second built-in look, light and dark, read from the diagram
profile `diagram-rounded-v1` of Swift-Style-Engine: rounded bars with small gaps and a light gradient,
Apple's system colors, and Inter. The built-in themes stay the default and draw as before.

```swift
let options = CompositionDiagramOptions(lightTheme: try WidgetThemeTokens.rounded(.light),
                                        darkTheme: try WidgetThemeTokens.rounded(.dark))
```

### Starting from the built-in theme

``WidgetThemeTokens/builtInResolverDocument()`` returns the built-in light and dark themes as a
resolver document; `Themes/widget.resolver.json` in the repository is that document. It resolves
back to the built-in themes exactly, so a designer can copy it and change only what they need.
The `composition-render --export-tokens` command prints it.

## Topics

### Themes from tokens
- ``WidgetThemeTokens``
