# CP-R0 — Import & qualification plan

## Prior work (read-only source assessment)

Source: ThorFuchs/chat-library commit `36648f0a56c3be22da460ff95ef17b7f80685c76`. The prior reader implementation and corpus report are the extraction reference, not dependencies or public protocol specifications. Reference links:

- [Reader reference](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/Documentation/Reference/chatkit-widgets.md) documents a static widget import and native reader renderer. Historical report: 11,643 widgets laid out without runtime failure, one zero-height; not a current CP-R0 result.
- [WidgetMarkup](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/App/ChatLibrary/LibraryUI/Sources/LibraryUI/WidgetMarkup.swift) — extract tolerant syntax tree and source preservation; strict standalone profile requires complete consumption rather than reader stream heuristics. Original reader skips some stray closing tags, unsuitable for strict source identity.
- [WidgetLiteral](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/App/ChatLibrary/LibraryUI/Sources/LibraryUI/WidgetLiteral.swift) — extract inert literal parsing; unsupported nonliteral expressions stay unexecuted and produce diagnostics.
- [WidgetView](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/App/ChatLibrary/LibraryUI/Sources/LibraryUI/WidgetView.swift) — behavior/reference only; presently has a free-vector placeholder, does not implement full vector rendering.
- [WidgetTokens](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/App/ChatLibrary/LibraryUI/Sources/LibraryUI/WidgetTokens.swift), [WidgetChart](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/App/ChatLibrary/LibraryUI/Sources/LibraryUI/WidgetChart.swift) — compatibility mapping reference; rely on shared style and existing diagram engines instead of duplicating native OS-specific rendering.
- [WidgetSpecTests](https://github.com/ThorFuchs/chat-library/blob/36648f0a56c3be22da460ff95ef17b7f80685c76/App/ChatLibrary/LibraryUI/Tests/LibraryUITests/WidgetSpecTests.swift) — synthetic behavior witnesses. Port only authorized original source/test fixtures after checking distribution rights; do not import private conversations, exported content, third-party branding, or copied UI appearance into a public repo.

The importer is a compatibility frontend for an observed static subset, not a guarantee of official format compatibility. Its scope is broad declarative static rendering subject to feature and resource admission, not execution of arbitrary interactive source. Unknown geometry or source expressions are preserved outside the scene with a typed diagnostic. The public freeform format is our own versioned JSON declaration, not a reproduction of a proprietary app UI.

## Work waves and evidence gates

| Wave | Deliverable | Admission gate |
| --- | --- | --- |
| CP-R0 | Catalogue, schemas, specimens and local verifier | all profile IDs and families covered, all three tiers validated, explicit negative cases, no rendering claimed |
| CP01 | Portable value models/codec, registry, strict diagnostic model | Codable round-trip + exact source/version identity, bounds/duplicate keys/non-finite values/unknown selectors; Linux/macOS and WASI compile gates |
| CP02 | Optional importer and static IR | synthetic import fixtures, complete source consumption, no evaluation, closed lowering/unsupported diagnostics; source preservation and compatibility crosswalk |
| CP03 | Design adapter and measurement | exact typed resource selectors, font identity, text measurement, locale, missing aliases, token/frame separation, accessibility text |
| CP04 | Atomic component recipes | 14 profiles, layout/geometry and semantics witnesses, three tiers each |
| CP05 | Composite layout and external asset binding | 14 profiles, stable nested identity, no duplicate/silent fallback, shared-domain witnesses, overflow and budgets |
| CP06 | Freeform static SVG | each node kind, nested scene and path semantics, escaped strings, resource bounds, no active/remote content |
| CP07 | Native output adapters | vector PDF and PNG via qualified backend, matched declared font geometry, print/light/dark review; Linux/WASI separately admitted |
| CP08 | Golden visual atlas & integration | 87+ actual output reviews; narrow/long/localized labels, missing state, high contrast, clipping, caller assets, deterministic replay; unified diagram registry adapter |

R0 does not qualify output visuals or Swift runtime. Keep synthetic declarations, actual renderer results, visual review and admission receipts distinct. A later complete visual gallery needs fonts/paint/resources qualified in Graphics Design and actual backend evidence; scope expansion must not be represented as already admitted.
