# The widget markup language

The syntax that ``MarkupParser`` reads: elements, attributes, values, text and the two dialects.

## Overview

Widget markup is a subset of JSX. It appears in two spellings that this module reads alike:

| | ChatKit | Conversation exports |
| --- | --- | --- |
| Tag names | `PascalCase`, dotted children: `<Card>`, `<Table.Row>`, `<ListViewItem>` | lowercase, hyphenated: `<card>`, `<table-row>`, `<list-item>` |
| Text | mostly in props: `<Text value="Hello"/>` | mostly as children: `<text>Hello</text>` |
| Data | separate props: `<Chart data={[…]} series={[…]}/>` | one object: `<chart content={{ chartType: "bar", … }}/>` |

``MarkupElement/canonicalName`` maps both spellings to one name, so code that reads the tree never
has to care which dialect it came from. The mapping lowercases the name (`Card` and `card` are
both `card`) and maps the ChatKit names that differ by more than case:

| Written | Canonical |
| --- | --- |
| `Table.Row` | `table-row` |
| `Table.Cell` | `table-cell` |
| `RadioGroup` | `radio-group` |
| `DatePicker` | `date-picker` |
| `ListViewItem` | `list-item` |
| `SegmentedControl` | `segmented-control` |
| `AsyncImage`, `img` | `image` |

## Elements

An element is either self-closing, `<Name attr…/>`, or has a start tag, children and a matching end
tag, `<Name attr…>children</Name>`. The end tag repeats the name exactly as written, including
its case. Tag names are made of ASCII letters, digits, `.`, `-`, `_` and `:`; inside an element a
child tag must start with a letter, so `a < b` in text is not a tag.

`br`, `hr` and `img` are void elements as in HTML: they never have children and need no closing
slash.

Children are, in source order:

- **Elements.**
- **Text.** Runs of characters between tags. Text that is only whitespace is dropped; other text
  keeps its spacing. Character references are kept in the tree and decoded by
  ``MarkupEntities/decode(_:)`` when text is drawn: `&amp;`, `&lt;`, `&gt;`, `&quot;`, `&apos;`,
  `&nbsp;`, `&mdash;`, `&ndash;`, `&hellip;`, `&middot;`, `&times;`, `&rarr;`, `&larr;`, `&bull;`,
  `&copy;`, `&deg;`, and numeric `&#39;` or `&#x2014;`.
- **Braced children.** `{" "}` or `{'text'}` that hold one string literal become text. A JSX
  comment, `{/* … */}`, is dropped. Anything else, such as `{count}` or `{items.map(…)}`, becomes
  ``MarkupNode/expression(_:)`` and is never evaluated.

## Attributes

Attributes follow the tag name, separated by whitespace. Their names use the same characters as
tag names. A spread such as `{...props}` in a start tag is template code and is skipped. A value
takes one of these forms:

| Form | Example | Read as |
| --- | --- | --- |
| Double-quoted or single-quoted string | `size="sm"`, `label='Next'` | ``MarkupValue/string(_:)`` |
| Bare token (not JSX, but models write it) | `align=center`, `gap=2` | a string, or a number or boolean when the token is one |
| No value | `<Badge pill>` | ``MarkupValue/bool(_:)`` `true` |
| Braced number or boolean | `gap={3}`, `pill={false}` | ``MarkupValue/number(_:)``, ``MarkupValue/bool(_:)`` |
| Braced string | `value={"Hello"}`, `value={'Hello'}` | ``MarkupValue/string(_:)`` |
| Braced markup | `marker={<Icon name="check"/>}` | ``MarkupValue/markup(_:)`` |
| Any other braces | `padding={{ x: 4, y: 2 }}`, `options={[…]}` | ``MarkupValue/expression(_:)``, the source between the outer braces |

Quoted strings have no escapes; they end at the next matching quote, and their character
references are decoded while parsing. In the strict parser an attribute name may appear only
once; the tolerant reader keeps the last.

### Data literals

``MarkupValue/literal`` reads an expression value with ``MarkupLiteral/parse(_:)``. The literal
grammar is JSON with the conveniences JavaScript authors use:

- unquoted object keys (`{ x: 4 }`) and quoted keys in either quote style;
- strings in double quotes, single quotes or backticks without `${…}`, with the escapes `\n`,
  `\t`, `\r`, `\uXXXX` and a backslash before any other character;
- finite decimal numbers, including a leading `+` or `-`, `.5` and exponents;
- `true`, `false`, `null`, and `undefined` read as `null`;
- trailing commas in objects and arrays;
- `//` line comments and `/* … */` block comments.

Anything else, such as an identifier, a function call, a ternary or a template string with
`${…}`, is not data. Object shorthand, `{ label }`, names a variable: that member's value is
``MarkupLiteral/code(_:)``. The whole value becomes ``MarkupLiteral/code(_:)`` so that the reader can
fall back to a default and report it; it is never run.

```text
padding={{ x: 4, top: 2 }}            → object { x: 4, top: 2 }
options={[{ label: 'A', value: 'a' }]} → array of objects
color={{ light: "#222", dark: "#eee" }} → object
value={total.toFixed(2)}               → code("total.toFixed(2)")
```

## Markdown with widgets

Conversation exports put widgets inside Markdown answers. ``MarkupParser/split(_:limits:)`` reads
such text line by line:

- A widget starts where a line, after leading spaces or tabs, opens a tag whose canonical name is
  one of ``WidgetVocabulary/rootTags``. Inline tags in the middle of a sentence stay Markdown.
- Lines inside a fenced code block (` ``` `) are never read as widgets.
- The tolerant parser reads the candidate. A `<` that does not start a valid element is kept as
  text (`a < b`), unbalanced braces are kept as text, and a repeated attribute keeps its last
  value. If the candidate still does not form a closed element, the text stays Markdown.
- A stray closing tag of a widget name on its own line, left over when a model closed more than it
  opened, is dropped.

Each widget segment carries its exact source, so a caller can always show the original.

## Limits and errors

Work is bounded before any layout is done. ``MarkupLimits/standard`` allows 1,048,576 Unicode
scalars of source, a nesting depth of 64 and 50,000 nodes; pass other ``MarkupLimits`` to either
entry point. ``MarkupParser/split(_:limits:)`` returns source over the size limit as Markdown.

``MarkupParser/parse(_:limits:)`` throws ``MarkupError`` with a ``MarkupError/Code``, a message and
the ``SourceLocation`` (offset in Unicode scalars, line and column from 1):

| Code | Meaning |
| --- | --- |
| `empty` | The source is empty or whitespace. |
| `tooLarge`, `tooDeep`, `tooManyNodes` | A limit was exceeded. |
| `expectedElement`, `missingTagName` | The source does not start with a tag. |
| `unterminatedStartTag` | A start tag has no `>` or `/>`. |
| `badAttribute`, `badAttributeValue` | An attribute name or value cannot be read, including unbalanced braces. |
| `duplicateAttribute` | An attribute name appears twice. |
| `closeMismatch` | An end tag does not match its start tag. |
| `unclosedElement` | The source ends before an element is closed. |
| `strayText` | Text outside the root element (reserved; the parser reports such text as `trailingContent` or `expectedElement`). |
| `trailingContent` | Content after the root element. |

## What markup never does

The language describes a picture of a widget, not a program. The engine never evaluates
expressions, never runs actions (`onClickAction`, `confirm`, `cancel` are drawn as their labels
only), never fetches images or favicons, and never follows links. Template constructs such as
`{#each}` or `{#if}` stay source and are reported by the layout as `expressionNotEvaluated`.
