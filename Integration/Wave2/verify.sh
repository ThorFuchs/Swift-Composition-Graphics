#!/usr/bin/env bash
# Fresh, isolated resolution of Swift-Composition-Graphics with a record of what SwiftPM
# actually resolved, fetched and built. Usage:
#   Integration/Wave2/verify.sh baseline    # the root package on its own declared ranges
#   Integration/Wave2/verify.sh [candidate] # this client: the Wave 2 candidate tuple
# Writes Integration/Wave2/results/<platform>-<mode>/: resolution, dependency graph, checkouts,
# manifests, duplicate check, digests of the bundled faces, test log and, for the candidate,
# the drawn SVGs (and PDFs on Apple) and text-runs.json. Needs swift and python3 on PATH; on
# Linux pkg-config, libharfbuzz-dev and libfreetype-dev for the candidate.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
mode="${1:-candidate}"
platform="$(uname -s | tr '[:upper:]' '[:lower:]')-$(uname -m)"
out="$here/results/$platform-$mode"
scratch="$(mktemp -d)"
cache="$(mktemp -d)"
case "$mode" in
  baseline) package="$root" ;;
  candidate) package="$here" ;;
  *) echo "usage: $0 [baseline|candidate]" >&2; exit 2 ;;
esac
rm -rf "$out"; mkdir -p "$out"
trap 'rm -rf "$scratch" "$cache" "$package/Package.resolved"' EXIT
swift --version > "$out/toolchain.txt" 2>&1
rm -f "$package/Package.resolved"
spm=(--package-path "$package" --scratch-path "$scratch" --cache-path "$cache" --disable-dependency-cache)
swift package "${spm[@]}" resolve > "$out/resolve.log" 2>&1
cp "$package/Package.resolved" "$out/resolved-pins.json"
swift package "${spm[@]}" show-dependencies --format json > "$out/dependencies.json"
ls "$scratch/checkouts" | sort > "$out/checkouts.txt"
python3 - "$out" "$scratch" "$root" "$mode" <<'PY'
import json, sys, os, hashlib, collections, re
out, scratch, root, mode = sys.argv[1:5]
pins = json.load(open(f"{out}/resolved-pins.json"))["pins"]
rows = sorted((p["identity"], p["state"].get("version") or "-", p["state"]["revision"]) for p in pins)
expected = {
    "swift-fonts": "8411d3c42b4a4a24a0cdb879efcce0281dc8e20c",
    "swift-typography": "d163a6e1fe806a431aaa76297139e87ee5729997",
    "swift-designtokens": "4954e2b57a21360fd45c06bb8536d7062b1539aa",
    "swift-color": "ecd39842dc2a859a720fcafe2ed3c910b4c0d585",
    "swift-diagramkit": "31e3d56558094a4079643c2fd839eb918867f8e9",
} if mode == "candidate" else {}
problems = []
by_id = {r[0]: r for r in rows}
for identity, revision in expected.items():
    if by_id.get(identity, (None, None, None))[2] != revision:
        problems.append(f"{identity} resolved {by_id.get(identity)} instead of {revision}")
# One provider per module: no package under two URLs, no module declared twice.
names = collections.Counter(p["location"].rstrip("/").lower().removesuffix(".git").split("/")[-1] for p in pins)
problems += [f"package {n} appears {c} times" for n, c in names.items() if c > 1]
modules = collections.defaultdict(set)
manifests = [("Swift-Composition-Graphics", os.path.join(root, "Package.swift"))]
manifests += [(p, os.path.join(scratch, "checkouts", p, "Package.swift")) for p in sorted(os.listdir(f"{scratch}/checkouts"))]
with open(f"{out}/manifests.txt", "w") as f:
    for pkg, manifest in manifests:
        if not os.path.exists(manifest): continue
        text = open(manifest).read()
        tools = re.search(r"swift-tools-version:\s*([0-9.]+)", text)
        plat = re.search(r"platforms:\s*\[([^\]]*)\]", text)
        for m in re.finditer(r"\.(?:target|executableTarget|systemLibrary|binaryTarget)\(\s*name:\s*\"([^\"]+)\"", text):
            modules[m.group(1)].add(pkg)
        f.write(f"{pkg}: tools {tools.group(1) if tools else '?'}; platforms {plat.group(1).strip() if plat else '-'}\n")
dups = {m: sorted(p) for m, p in modules.items() if len(p) > 1}
problems += [f"module {m} declared by {p}" for m, p in dups.items()]
# The faces the layout tables, the PDF writer and FaceResolver read, by digest.
fonts = os.path.join(scratch, "checkouts", "Swift-Fonts", "Sources", "Fonts", "Resources", "Fonts")
with open(f"{out}/faces.txt", "w") as f:
    for family in ("SourceSans3", "CascadiaMono"):
        for name in sorted(os.listdir(os.path.join(fonts, family))):
            f.write(f"{hashlib.sha256(open(os.path.join(fonts, family, name), 'rb').read()).hexdigest()}  {family}/{name}\n")
with open(f"{out}/resolution.md", "w") as f:
    f.write("| identity | version | revision |\n|---|---|---|\n")
    for r in rows: f.write(f"| {r[0]} | {r[1]} | `{r[2]}` |\n")
    f.write("\nProblems: " + ("none" if not problems else "; ".join(problems)) + "\n")
print(open(f"{out}/resolution.md").read())
if problems: sys.exit("FAIL: " + "; ".join(problems))
PY
swift build "${spm[@]}" --build-tests -j "${JOBS:-2}" > "$out/build.log" 2>&1
status=0
WAVE2_ARTIFACTS="$out/artifacts" swift test "${spm[@]}" --skip-build > "$out/test.log" 2>&1 || status=$?
grep -E "Test run with|Executed [0-9]+ tests" "$out/test.log" | sort -u | tee "$out/summary.txt"
exit "$status"
