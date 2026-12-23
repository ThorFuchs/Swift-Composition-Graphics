# Visual answers

Explanatory graphics written in both languages of the engine, with original synthetic content. They are
examples of layout, not new profiles: the two that use an R0 profile name it.

`catalog.json` lists each answer with its question, sources and reading order. `sources/` holds what you
edit; `rendered/` holds the drawings with outlined text, at 320 and 640 points in light and `~dark`.

```sh
Tools/update_examples.sh            # draw everything again
Tools/update_examples.sh --check    # fail when a drawing is out of date
composition-render --width 640 --outlines Examples/Catalog/Answers/sources/two-options.wide.widget > answer.svg
```

Layout never reflows by itself. An answer whose columns need more room than a narrow column has comes with
a `.narrow` and a `.wide` source; `maxWidth` in the catalogue says which one to take. Tests draw every
answer at both widths and in both appearances, and measure that no text is cut or overlapped, that text has
a contrast of at least 4.5:1 and icons 3:1, and that long labels wrap.

## Two options with their trade-offs

*Should I keep files on my device or in a shared folder?* A grid of two cards, gains and costs with icons, and when to choose each.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/two-options-640~dark.svg">
  <img src="rendered/two-options-640.svg" width="640" alt="Two cards side by side: files on the device, with two gains and one cost, and files in a shared folder, with two gains and one cost">
</picture>

Source: [`two-options.narrow.widget`](sources/two-options.narrow.widget), [`two-options.wide.widget`](sources/two-options.wide.widget)

## A process in three steps

*How do I plan my week?* Numbered cards with arrows, in a row or stacked in a narrow column.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/three-steps-640~dark.svg">
  <img src="rendered/three-steps-640.svg" width="640" alt="Three numbered cards connected by arrows: collect, decide, schedule">
</picture>

Source: [`three-steps.narrow.widget`](sources/three-steps.narrow.widget), [`three-steps.wide.widget`](sources/three-steps.wide.widget)

## A question with two branches

*Should I send a link or a PDF?* A decision with two labeled branches; larger graphs belong to Mermaid or Graphviz.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/decision-640~dark.svg">
  <img src="rendered/decision-640.svg" width="640" alt="A question with two branches: yes leads to sharing a link, no leads to sending a PDF">
</picture>

Source: [`decision.narrow.widget`](sources/decision.narrow.widget), [`decision.wide.widget`](sources/decision.wide.widget)

## A figure, a chart and the conclusion

*Did the shorter form help?* One metric, a bar chart and a takeaway; also the same drawing in the ChatKit and the export spelling.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/combined-answer-640~dark.svg">
  <img src="rendered/combined-answer-640.svg" width="640" alt="78 percent completed forms, a bar chart from January to June and the conclusion that the shorter form helped">
</picture>

Source: [`combined-answer.narrow.widget`](sources/combined-answer.narrow.widget), [`combined-answer.wide.widget`](sources/combined-answer.wide.widget), and in the export spelling [`combined-answer.wide.export.widget`](sources/combined-answer.wide.export.widget)

## Strengths and limitations

*Is a cargo bike a good way to commute?* Two tinted lists that differ by heading and icon, not by color alone.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/strengths-limitations-640~dark.svg">
  <img src="rendered/strengths-limitations-640.svg" width="640" alt="Two lists: three strengths with check marks and three limitations with warning signs">
</picture>

Source: [`strengths-limitations.narrow.widget`](sources/strengths-limitations.narrow.widget), [`strengths-limitations.wide.widget`](sources/strengths-limitations.wide.widget)

## Two numbers and their difference

*How much faster is the online form?* The R0 profile comparison-card with its difference. Profile: `composition.comparison-card`.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/numeric-comparison-640~dark.svg">
  <img src="rendered/numeric-comparison-640.svg" width="640" alt="Paper form 14 minutes, online form 5 minutes, difference 9 minutes">
</picture>

Source: [`numeric-comparison.composition.json`](sources/numeric-comparison.composition.json)

## Before and after

*What changed at the reception desk?* The R0 profile before-after with a component in each slot. Profile: `composition.before-after`.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="rendered/before-after-640~dark.svg">
  <img src="rendered/before-after-640.svg" width="640" alt="Two panels: with two queues the longest wait was 18 minutes, with one queue 7 minutes">
</picture>

Source: [`before-after.composition.json`](sources/before-after.composition.json)
