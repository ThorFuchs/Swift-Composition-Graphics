# Integration into Swift-Diagram-Engine and its gallery

A proposal for the consumer repository. Nothing in it has been applied there: the engine, the gallery app and
the site keep showing what their own release contains until that repository changes, tests and publishes it.
Checked against [Swift-Diagram-Engine 0.6.0 (`21f6cc8`)](https://github.com/ThorFuchs/Swift-Diagram-Engine/tree/21f6cc8).

## What changes for the consumer

| | Today | With this package |
| --- | --- | --- |
| Engine dependency | `.upToNextMinor(from: "0.2.0")` | `.upToNextMinor(from: "0.3.0")`, after that release exists |
| Gallery example source | `ref` 0.1.0 | the same tag as the engine's dependency |
| Composition profiles in the gallery | 18 with 54 examples | 29 with 87 examples |
| Assets | none registered | two sample files, handed over by the gallery |
| Explanatory answers | none | seven, five of them widgets, apart from the originals |

0.3.0 is needed because `SceneItem` and `Widget.Kind` have new cases and SVG output differs from 0.2.0. Until it is
released, a branch can pin a commit of this repository with `.package(url:revision:)`; do not release the engine
with such a pin.

## 1. Import single examples, not whole profiles

`composition(repo)` in `Apps/DiagramGallery/Scripts/import-native-examples.py` skips a profile as soon as one of its three
requests contains the text `"asset"`. That drops the drawable Simple request with the Advanced one, and would
also drop a request that only talks about assets. Read the measured inventory instead:

```python
def composition(repo):
    target = fresh("composition")
    r0 = repo / "Examples/Catalog/R0"
    source = json.loads((r0 / "specimens.json").read_text(encoding="utf-8"))
    specimens = {s["id"]: s for s in source["specimens"]}
    profiles = {p["id"]: p for p in json.loads((repo / "Catalogue/R0/profiles.json").read_text(encoding="utf-8"))["profiles"]}
    inventory = json.loads((r0 / "readiness.json").read_text(encoding="utf-8"))
    types, assets = {}, set()
    for example in inventory["examples"]:                       # catalogue order: simple, advanced, showcase
        if any(r["outcome"] != "rendered" for r in example["results"]):
            print(f"skipped {example['id']}: {example['results']}")
            continue
        specimen, profile = specimens[example["id"]], profiles[example["profile"]]
        short = profile["id"].removeprefix("composition.")
        file = f"{short}/{example['tier']}.composition.json"
        (target / short).mkdir(exist_ok=True)
        (target / file).write_text(json.dumps(specimen["request"], indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        data = specimen["request"]["input"]
        assets |= {a["assetID"] for a in example["assets"]}
        types.setdefault(short, {"id": short, "title": profile["name"], "summary": profile["intent"],
                                 "symbol": FAMILY_SYMBOLS.get(profile["familyID"], "rectangle.3.group"), "examples": []})["examples"].append({
            "file": file, "tier": example["tier"], "title": data.get("title") or profile["name"],
            "summary": f"{profile['name']}: {profile['intent']}", "darkSafe": True})
    (target / "assets").mkdir()
    bindings = [b for b in source["assetBindings"] if b["assetID"] in assets]
    for binding in bindings:
        shutil.copyfile(r0 / binding["path"], target / binding["path"])
    (target / "assets.json").write_text(json.dumps(bindings, indent=2) + "\n", encoding="utf-8")
    manifest = {"schemaVersion": 1, "engine": "composition", "tiers": ["simple", "advanced", "showcase"], "types": list(types.values())}
    (target / "catalog.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return sum(len(t["examples"]) for t in types.values())
```

Run against this repository it writes 29 types with 87 examples and two assets. A host that hands over no assets
takes only entries whose `standalone` is not null, or `tier-sets.json`, which lists complete Simple, Advanced
and Showcase sets; its variants keep the original ID in `example` and name the replacement in `variant`.
A variant must be labelled as such and never be counted as an original.

## 2. Hand the two sample files to the gallery's engine

`GalleryRenderer.runtime` already replaces one standard registration, Mermaid's. Do the same for Composition:

```swift
let composition: [DiagramLanguage: DiagramRegistry.Registration] = {
    var options = CompositionDiagramOptions()
    // Read from the app's bundle; the engine itself never opens a file.
    try? options.assets.addImage("sample-image", png: bundled("composition/assets/sample-image.png"))
    try? options.assets.addGraphic("sample-graphic", svg: String(decoding: bundled("composition/assets/sample-graphic.svg"), as: UTF8.self))
    return Dictionary(uniqueKeysWithValues: CompositionDiagramEngine.registrations(options: options).map { ($0.descriptor.language, $0) })
}()
// in the map over standardRegistrations:
if let own = composition[registration.descriptor.language] { return own }
```

The engine version of these registrations holds a fingerprint of the files. `DiagramRuntime` keys its cache by engine
version, so changed files or a new renderer never show an old drawing; check that key when the cache changes.
`DiagramRegistry.standardRegistrations` stays without assets: a host decides about its own files.

## 3. Explanatory answers

`Examples/Catalog/Answers/catalog.json` lists seven explanatory answers with their sources: options, steps, a decision, a combined
answer, strengths and limits, a number comparison and before and after. Two are composition requests and can join
the Composition page under a type of their own. Five are widgets, for which the gallery has no engine yet: add
`GalleryEngine.widget` with the language `widget` and the extension `.widget`. Import the last entry of an answer's `sources`,
the widest one. Keep them apart from the 87 originals in names and
counts. The generated drawings in `rendered/` are for documentation; the gallery draws the sources itself.

## 4. Tests in the consumer

- `CatalogueTests`: 29 Composition types with three tiers each, 87 files, and `SOURCE.json` with the same ref as the
  engine's resolved dependency.
- Draw all 87 in light and dark through `GalleryRenderer.runtime` and expect no failure. `CompositionDiagramEngine.drawing(for:options:)`
  also tells `limitations` and `diagnostics`; both are empty for the originals.
- One request with an unknown asset still fails, and one with other bytes under the same ID gives another drawing.
- `Integration/Consumer/Tests/ConsumerTests/LocalAssetTests.swift` in this repository is a minimal client that does all this.

## 5. Site and overviews

1. Raise the dependency and the `ref`, run `python3 Apps/DiagramGallery/Scripts/import-native-examples.py composition` and
   `python3 Apps/DiagramGallery/Scripts/check-examples.py`.
2. Search for stale numbers and versions: `git grep -nE "1,?051|54 +requests|18 design profiles|Composition-Graphics 0\.[12]"`. The
   total grows by 33, and by 7 more with the answers. Old changelog entries stay as they are.
3. Let the *Documentation site* workflow draw everything on macOS and look at `docs-site-preview-<sha>`: the Composition page, its
   overview image in light and dark, and `composition-scorecard` on the landing page.
4. `python3 Scripts/Docs/check-site.py` checks links and drawings of the finished site.
5. Publish with an engine release. Only then does the live gallery show the new examples.
