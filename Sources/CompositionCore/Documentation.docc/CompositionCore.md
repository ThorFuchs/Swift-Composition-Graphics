# ``CompositionCore``

The R0 declaration surface: 29 composition profiles, their typed Swift declarations and strict, validated JSON transport.

## Overview

A *composition request* states what a static card, panel or figure shows, as structured data:
a profile such as `composition.scalar-card`, its input, its parameters, a frame and a style. This
module holds the bundled R0 catalogue and schemas, one native Swift type for every input and
parameter object, and ``CompositionCodec``, the only way a request becomes an admitted
``ValidatedComposition``.

```swift
import CompositionCore

let codec = CompositionCodec(registry: try ProfileRegistry.bundled(), bindings: try AssetBindings())
let admitted = try codec.decode(requestJSON)          // throws CompositionError
admitted.request.profile                              // .scalarCard
```

Requests can also be built natively and admitted with ``CompositionCodec/validate(_:)``:

```swift
let request = CompositionRequest(
    instance: CompositionInstance(declaration: .scalarCard(
        input: ScalarCardInput(title: "Employees", value: JSONNumber(1280)),
        parameters: ScalarCardParameters(numberFormat: .integer))),
    frame: CompositionFrame(width: JSONNumber(320), height: JSONNumber(200), unit: .pt, padding: JSONNumber(12)))
let admitted = try codec.validate(request)
```

A Swift value that has not passed the codec is not admitted: typed values guarantee the shape,
but only the codec runs the cross-field rules, the asset bindings and the budgets.

Admitted requests are drawn by CompositionTemplates, which lowers each profile to widget markup,
and then by CompositionLayout with CompositionSVG or CompositionPDF.

## Topics

### Essentials
- <doc:RequestFormat>
- <doc:ProfileCatalog>

### Declaration surface
- ``CompositionRequest``
- ``CompositionInstance``
- ``CompositionFrame``
- ``CompositionStyle``
- ``ProfileDeclaration``
- ``ProfileID``
- ``FreeformNode``

### Admission and transport
- ``ProfileRegistry``
- ``CompositionCodec``
- ``ValidatedComposition``
- ``AssetBindings``
- ``AssetBinding``
- ``CompositionError``

### JSON
- ``CompositionJSON``
- ``JSONValue``
- ``JSONNumber``
- ``JSONLimits``

### Catalogue metadata
- ``ProfileDescriptor``
- ``ProfileFamily``
- ``ProfileKind``
