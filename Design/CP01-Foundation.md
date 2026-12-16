# CP01 — Native Composition Foundation and Registry

Implementation candidate; admission depends on actual CI logs. CP-R0 remains unchanged, including its SHA256SUMS. Native module `CompositionCore`, toolchain Swift 6.4; minimum Apple deployments macOS 15/iOS 18; Linux primary; WASI build lane. No external Swift package dependencies. The underlying R0 contracts remain design-profile-not-admitted for rendering.

## Native value surface

- `ProfileID` enumerates exactly the 29 R0 identities. `ProfileDeclaration` is an indirect sum whose cases each carry the corresponding generated native input and parameter types. Structural common records, enums, freeform nodes and path commands are also native types. `CompositionInstance` binds optional style; `CompositionRequest` binds frame and version. Typed constructors model data, not a claim of semantic admission.
- `ProfileRegistry.bundled()` reads exact copied schemas and catalogue metadata, audits supported schema keywords and local references, and checks catalogue coverage. Generated copies and types are checked against the unchanged R0 source. The offline closed-subset validator is intentionally **not** a general JSON Schema 2020-12 implementation. Unknown schema keywords/patterns fail registry admission. Only supported literal, structural, numeric, string and conditional checks are accepted; no remote refs, third-party schemas or code evaluation.
- `CompositionCodec` decodes strict JSON, applies the root contract, evaluates reference semantics, then constructs the typed value. `ValidatedComposition` is the output boundary; encoding rechecks against caller asset bindings. `AssetBindings` verifies identifier/kind only; asset bytes/hash/codec/resource resolution, actual style token binding and rendering remain future waves.
- `JSONNumber` retains lexemes and exact normalized decimal comparisons; no implicit `Double` geometry conversion. Reject nonfinite or nonzero binary64-underflow values, overlong numeric lexemes, exponent magnitude >400, mathematical integer magnitude >10^100 (deliberate native tightening relative to R0's token-kind-dependent reference budget). Preserve array order, explicit null, absent optional fields and numeric token lexemes. Deterministic sorted-key serialization is not a claim of full RFC canonicalization or byte-preservation of input whitespace/escape spelling. Canonically equivalent Swift object keys are rejected as collisions; the schema vocabulary uses ASCII keys. Swift String equality follows Swift Unicode canonical equivalence for scalar values; no normalization is emitted by the strict codec.
- `JSONLimits` is bounded by 1 MiB, depth 48, 25,000 values; decode detects trailing content, duplicates (including escaped aliases), invalid UTF-8/surrogates, invalid numbers and controls. Object-key count is bounded by number of values and byte ceiling. Strict trust boundary is `CompositionJSON`/`CompositionCodec`, not Foundation `JSONDecoder`, which can coalesce duplicates and convert numbers. Codable is a convenience for trusted values and rejects encoding numbers not exactly representable through the offered numeric path. Use the strict codec for untrusted input and lexical precision. Public value constructors are unadmitted until codec validation.
- `effectiveParameters` returns top-level effective defaults (nonmutating), not nested resolved style/layout. Explicit nested defaults and shared design token mapping remain CP03. The frame, geometry and reference semantic limits are tested, but not a general hardened security proof. Programmatic recursive declarations are checked at serialization; constructing a pathological object graph before admission is the caller's responsibility.

```swift
import CompositionCore

let registry = try ProfileRegistry.bundled()
let codec = CompositionCodec(registry: registry, bindings: try AssetBindings())
let request = CompositionRequest(
    instance: .init(declaration: .scalarCard(
        input: .init(title: "Employees", value: JSONNumber(1280)),
        parameters: .init(numberFormat: .integer))),
    frame: .init(width: JSONNumber(240), height: JSONNumber(120), unit: .pt))
let admitted = try codec.validate(request)
let bytes = try codec.encode(admitted)
let restored = try codec.decode(bytes)
```

## Qualification

`Tools/generate_cp01.py --check` checks the native projection and bundled exact bytes; `Tools/cp01_negative_fixtures.py --check` checks all 29 reference witness IDs. The native test pack loops 87 authored requests, exact deterministic strict round-trip, 29 profiles across all families, individually checks input and parameter contracts, materializes top-level defaults, rejects all 29 R0 negatives and mutates the input/parameters of all 87 cases to test closed fields. Extra parser and typed construction tests exercise lexical precision, malformed JSON, limits, Codable trusted convenience, duplicate bindings. CI separately exercises Linux debug/release, macOS tests + iOS simulator build, WASI build. A built WASI library is not a WASI runtime test; iOS build is not simulator execution; status is admitted only after inspecting the actual run.

No import, recipe expansion, text measurement, layout, font/palette/style resolver, rendering or export in CP01. No claim of production admission or released API.
