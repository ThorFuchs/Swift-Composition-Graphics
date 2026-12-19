# ``CompositionMarkup``

Read widget markup, the JSX-like language of ChatKit widgets and conversation exports, as data.

## Overview

Widget markup describes a static card or list in tags: `<Card><Title value="Hello"/></Card>`. This
module turns such source into a tree of ``MarkupElement`` values. It needs only Foundation, runs on
Linux, Apple platforms and WebAssembly, and never executes anything: braced values are read as
data literals, and template code is kept as source.

There are two entry points:

- ``MarkupParser/parse(_:limits:)`` is strict. The source is exactly one widget; any error throws a
  ``MarkupError`` with a code and a line and column.
- ``MarkupParser/split(_:limits:)`` is tolerant. It reads a Markdown answer and returns the
  Markdown between widgets and each widget it found, with its exact source. Nothing is lost: a
  candidate that does not parse stays Markdown.

```swift
import CompositionMarkup

let card = try MarkupParser.parse(#"<Card size="sm"><Text value="Saved" color="success"/></Card>"#)
card.canonicalName            // "card"
card["size"]?.string          // "sm"

for segment in MarkupParser.split(answer) {
    switch segment {
    case .markdown(let text): print("markdown", text.count)
    case .widget(let element, _): print("widget", element.canonicalName)
    }
}
```

The language itself, from lexical rules to the forms an attribute value can take, is described in
<doc:WidgetMarkupLanguage>. The tags and attributes that the layout draws are described in the
CompositionLayout documentation, in its article "Widget reference".

## Topics

### Essentials
- <doc:WidgetMarkupLanguage>
- ``MarkupParser``
- ``MarkupSegment``

### The tree
- ``MarkupElement``
- ``MarkupNode``
- ``MarkupAttribute``
- ``MarkupValue``
- ``MarkupLiteral``
- ``SourceLocation``

### Vocabulary and text
- ``WidgetVocabulary``
- ``MarkupEntities``

### Errors and limits
- ``MarkupError``
- ``MarkupLimits``
