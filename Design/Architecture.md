# CP-R0 — Architecture and scope

Date: 2026-12-16. Design decision candidate. Swift 6.4 toolchain; macOS 15, iOS 18 and Linux platform floors, WASI where portable. There is no Package.swift or Swift runtime in CP-R0; the platform statement is a design constraint, not tested support. The independent Swift-VectorKit backend currently describes macOS/iOS, so Linux/WASI vector PDF and raster export remain separate qualification lanes.

## 1. Three engines? No: one engine, three declaration kinds

| Kind | Semantic contract | Lowering |
| --- | --- | --- |
| Component | Typed scalar, relation, ordered series, record, status, text, or bound asset | Expand a named, versioned semantic recipe into a composition tree |
| Composite | Homogeneous records or heterogeneous role-bound children | Expand child profiles, allocate bounded slots, preserve identity and declared order |
| Freeform | Authored tree of static geometry, text, layout and bound graphics | Validate the tree and lower it directly |

A profile always has an engine-independent semantic input contract and a separate projection parameter contract. Style, frame, resource bindings and provenance are separate from data. No style variant creates a new profile merely because the surface changes. The model/family/profile taxonomy is three levels. `kind` is an orthogonal execution classification (component, composite or freeform), not a fourth taxonomy level. Names are provisional but exact within revision R0. Example tier (simple, advanced, showcase) is not taxonomy or feature admission.

## 2. Scope boundaries and catalogue decisions

- A scalar card differs from a delta card by its data, not a decorative arrow; a progress card needs a real domain, a range card needs a real interval. Source labels and units survive the projection.
- Fact Sheet is a grouped **record** component. Fact Board is an editorial **composite** that adds supplied evidence to a fact sheet. Scorecard is a group of explicitly paired actual/target values, not a computed score or grade.
- Metric Strip and Metric Grid share labeled-scalar input, but the first guarantees a single unwrapped axis and the latter a row-major rectangular topology. Card Collection admits only local atomic cards. Side-by-side is a two-panel comparison; Before & After adds explicit temporal roles and subject, not a guessed chronology.
- Figure Grid is a collection of bound external graphic artifacts; Multi-panel Figure supports heterogeneous local/external panels plus panel labels and shared caption. Small Multiples requires same profile, matching ordered x labels, units and a shared numeric domain; R0 admits the trend-card recipe only. It must not be used to assert comparability of independently auto-scaled charts. Widen only through explicit per-engine shared-scale adapters. Dashboard Board is sectioned static presentation, not a live dashboard; Executive Summary has explicit metrics, evidence and conclusion roles.
- Trend Card is a bounded sparkline recipe (ordered observation index, not chronological time inferred from labels), not a new general chart engine. General charts, cartography, temporal and color graphics retain ownership of their source schemas. They supply a bound, already resolved graphic artifact. A future host adapter may arrange separately validated engine requests and bind returned artwork; there is no arbitrary embedded foreign engine code or generic foreign-engine request schema in R0.
- Freeform is one profile (16 closed node kinds), not one specimen per layout primitive. New display-only primitives extend its versioned vocabulary after review. User-authored markup imports can target the same tree; unsupported constructs never silently become false graphics.
- No UI state, forms, actions, subscriptions, navigation, remote lookups, interactive widgets, arbitrary JavaScript/HTML execution, arbitrary text-to-SVG interpolation or untrusted embedding. Static accessibility metadata and fallbacks remain explicit.

## 3. Ownership and future targets

```text
Caller / Chat Library
   | (typed declarative JSON; alternatively inert external markup importer)
   v
CompositionCore (Codable value model, diagnostics, schema/profile registry)
   | validate and bind
CompositionRecipes (named profiles -> Composition IR)
   | resolve children and styles, then measure/place
CompositionLayout (portable deterministic measurement/geometry contract)
   | explicit resolved scene, source identity and semantic roles
CompositionSVG (static SVG emitter)
   | optional backend adapter
CompositionVectorKit (Apple PDF/PNG via Swift-VectorKit)
```

Proposed names only. `CompositionImport` is optional and depends on Core, not the other way round. `Swift-Graphics-Design` owns shared token and resource identities; Composition binds them via an explicit versioned mapping/admission receipt. `Swift-Diagrams` owns unified diagram dispatch, so a future `DiagramEngine` adapter is a consumer, never a dependency of core layout. The application owns the external resource resolver, actual rendering of other engine requests, text/font selection and caller locale. Core must not depend on SwiftUI, AppKit, WebKit, CoreGraphics, an OS font registry or network. A text measurer with exact resolved font identity and locale is injected. Platform-specific output and native previews remain adapters. Use the same scene and metrics per declared output family; do not promise byte-identical platform rendering before qualification.

## 4. Lowering and identity

Parse losslessly or diagnose; validate exact version and profile, schema and semantic predicates; resolve all references and style aliases for a fixed snapshot; expand deterministic named recipes; measure then place; emit static vector scene; render/export where qualified. Reject any unadmitted resource, unknown field or active content in strict mode. An archive reader may preserve unsupported original source and show a labeled placeholder, not a fabricated rendering.

A local instance has profile/input/parameters/optional style; a parent assigns its frame. Freeform embedded instances declare their own requested width/height in the node, within parent constraints. Root frame uses pt or px; never convert implicitly between them. Compute one effective parameter/default and style snapshot before layout. Instance identity is scoped path + slot ID; freeform explicit node IDs are unique in their authored tree, independently nested instances have independent local IDs. Identical asset references may repeat with different placement/alt metadata. Duplicate sibling slot IDs fail. Section-local slot IDs and group-local field keys are scoped, not globally unique. Data are immutable; output formatting never mutates numeric input. Do not silently drop, duplicate, sort or invent observations.

## 5. Design resource binding and rendering

R0 profile `styleRoles` are **proposed composition semantic roles** and are not declarations that token aliases are available today. For example `label`, `value`, `surface`, `border`, `delta`, `status`, `track`, `interval`, `trend`, `geometry`, `caption` map to portable role bindings for paint, font, width, spacing and text decoration, with expected token types per adapter. R0 `style.tokens` separates color, typography and dimension maps and uses resource selector identifiers rather than arbitrary token values. Resolve using exact GraphicsDesign catalog version, explicit theme and declared type; reject unresolved references, wrong kind, unsupported fills, fonts or styles, cycles. Role bindings are local; inheritance is only an explicitly defined parent default, then child override; no global cascading selector engine. Specify defaults in a future admitted renderer profile (theme selection in R0 only a syntactically valid reference, not a real theme admission). Preserve input color semantics where the source graphics already encode meaning. Pattern/gradient/sticker resources may be admitted separately for appropriate roles; no invented assets or OS sticker lookup.

A component is static even if a visual resembles a control. Use visible labels for status and change, not hue alone. Preserve text and alt labels; clipped content is not successful full fidelity. Default overflow is failure, intentional clipping reports a diagnostic. Nothing in R0 measures actual text bounds, evaluates print contrast, certifies accessibility, accepts third-party assets, or verifies cross-platform export.
