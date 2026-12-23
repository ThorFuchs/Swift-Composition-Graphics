# Qualification of the 87 originals

What was checked of the drawings of all 29 profiles in Simple, Advanced and Showcase, how, and what stays open.
[`qualification.json`](qualification.json) holds the result for each original in light and dark;
`Tools/update_examples.sh` writes it and `Tools/update_examples.sh --check` compares it.

## Result

| | 0.2.0 | 0.3.0 |
| --- | --- | --- |
| Originals drawn completely | 66 of 87 | 87 of 87 |
| With a placeholder frame | 20 | 0 |
| Approximated | 1 | 0 |
| Drawable without any asset | 66 | 67 |

The 87 requests are distinct and unchanged; the report holds the SHA-256 of each. Variants without assets and the widget
answers have their own catalogues and are not counted.

## Targets

| Target | What is proved | Where |
| --- | --- | --- |
| SVG on Linux | 174 drawings with every authored text, value, series and picture, nothing cut or overlapping, contrast of text at least 4.5:1 (lowest 4.58:1) | `QualificationTests` |
| SVG on Apple | the same tests, and the same bytes: the digests in the report were written on Linux | `QualificationTests` on macOS |
| PDF on Apple | 174 one-page files of the scene's size, all text extractable, only Source Sans 3 and Cascadia Mono embedded, pictures painted | `everyOriginalIsAVectorPDF` on macOS |
| WebAssembly | the package builds | the `wasi` job |

The macOS job of *CP01 native foundation* uploads all SVG and PDF files as `qualification-apple`.

## What the tests look at

- **Content.** Every text and number in a request's input must be in the drawing, as text or as an alternative text. What the
  request switches off itself, such as `showDetail: false`, is left out. For a series, a line with that many points must be there. Of
  the 87 originals these are 378 texts and values and 29 pictures.
- **Reading.** Text and icons inside their clip and the canvas, no text over other text, contrast against what is painted behind it.
- **Room.** All originals at widths of 240, 320, 480 and 1,200 pt, and at 320 and 640 pt with every text six times as long. When a
  drawing runs out of room, the engine must say so with `overflow` or `truncated`.
- **Fonts.** Each run of SVG text states its measured width. `Tools/check_text_fit.py` measures it in a browser without the fonts.
- **Repeatability.** A second drawing has the same bytes. No script, link, event attribute or outside reference is in any SVG.
- **Assets.** `AssetTests` for what is admitted and refused, `FreeformTests` for geometry, order and clipping, `PDFTests` for orientation and
  color in PDF. `Integration/Consumer` is a separate package that hands over the two files and draws all 87, and shows that a cache misses
  after an asset changed.

## Commands

```sh
swift test
swift test -c release
Tools/update_examples.sh --check
python3 Tools/verify_catalog.py
python3 Tools/generate_cp01.py --check
Tools/check_docs.sh
Integration/verify.sh consumer
Integration/verify.sh styles
python3 Tools/check_text_fit.py --render "$(swift build --show-bin-path)/composition-render" --browser chromium
swift package diagnose-api-breaking-changes 0.2.0 --breakage-allowlist-path Integration/api-changes-since-0.2.0.txt
```

## Limits

- Trend cards label the points of their line only with `showEndpoints`; small multiples never do.
- librsvg up to 2.58 ignores `textLength`. For such viewers there is `CompositionDiagramOptions.svgTextOutliner`.
- Images are PNG. A graphic with text, gradients, clips, group opacity or `evenodd` is refused, not simplified.
- Pictures keep their own colors in dark appearance.
- A freeform row or overlay larger than its frame is drawn as authored and reported as `overflow`; nothing is rearranged.
- `rowSpan`, `colSize`, `svg` and `entity` in widget markup are still reported as `notYetSupported`.
- The two sample pictures are plain test shapes. They prove placement, proportion and color, not the look of a photograph.
- Not checked here: the consumer's importer, app and site. See [the integration proposal](../../Design/Gallery-Integration.md).

## Compatibility and release

Requests, schemas and profile IDs are unchanged. Two things can affect a consumer: `SceneItem` has the new cases `labeled` and
`image` and `Widget.Kind` has `overlay` and `shape`, so an exhaustive `switch` needs them; and SVG output differs from 0.2.0 in text widths,
some theme colors and the drawings that had placeholders. No declaration was removed or changed.

So this is a minor version, **0.3.0**. Its notes are in `CHANGELOG.md`. `Integration/api-changes-since-0.2.0.txt` lists the accepted
changes for the comparison with 0.2.0 and has no effect once the tag 0.3.0 exists.

The macOS run for the merged state drew all 87 originals in both appearances as SVG and PDF; the light SVG files were also compared byte by byte
with those from Linux.
