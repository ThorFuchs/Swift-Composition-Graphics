# ``CompositionCore``

Portable native declarations, R0 profile registry and strict validated JSON transport for static composition graphics.

## Overview

Use ``ProfileRegistry/bundled()`` to load the pinned R0 profile/schema snapshot. Build a ``CompositionRequest`` with a ``ProfileDeclaration`` or decode authored JSON through ``CompositionCodec``. Do not treat an unvalidated native value or trusted Codable decode as an admitted declaration. Rendering and resource resolution are separate future modules.

## Topics

### Declaration surface
- ``CompositionRequest``
- ``CompositionInstance``
- ``ProfileDeclaration``
- ``ProfileID``
- ``FreeformNode``

### Admission and transport
- ``ProfileRegistry``
- ``CompositionCodec``
- ``ValidatedComposition``
- ``CompositionJSON``
- ``JSONValue``
- ``JSONNumber``
- ``JSONLimits``
- ``CompositionError``
- ``AssetBindings``
