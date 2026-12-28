#!/usr/bin/env bash
# Resolves one client fresh, checks the graph SwiftPM resolved, then builds and tests it.
#   Integration/verify.sh styles     # next to released Swift-Style-Engine, Color, Typography and Fonts
#   Integration/verify.sh consumer   # a client that declares only this package
# Writes Integration/results/<platform>-<client>/ (not checked in); `styles` adds the drawn SVGs
# (and PDFs on Apple) and text-runs.json. Needs swift and python3; on Linux also pkg-config,
# libharfbuzz-dev and libfreetype-dev. Uses its own SwiftPM caches, so it sees published tags only.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
client="${1:-}"
case "$client" in
  styles) package="$here/Styles" ;;
  consumer) package="$here/Consumer" ;;
  *) echo "usage: $0 styles|consumer" >&2; exit 2 ;;
esac
out="$here/results/$(uname -s | tr '[:upper:]' '[:lower:]')-$(uname -m)-$client"
work="$(mktemp -d)"
trap 'rm -rf "$work" "$package/Package.resolved"' EXIT
rm -rf "$out" "$package/Package.resolved"; mkdir -p "$out"
spm=(--package-path "$package" --scratch-path "$work/build" --cache-path "$work/cache"
     --security-path "$work/security" --disable-dependency-cache)
# On failure the log is all there is to go by, so print it.
run() { local log="$out/$1.log"; shift; "$@" > "$log" 2>&1 || { tail -n 60 "$log"; exit 1; }; }

swift --version > "$out/toolchain.txt" 2>&1
run resolve swift package "${spm[@]}" resolve
cp "$package/Package.resolved" "$out/resolved-pins.json"
swift package "${spm[@]}" show-dependencies --format json > "$out/dependencies.json"
python3 -I - "$out" <<'PY'
import json, sys
out = sys.argv[1]
pins = {p["identity"]: p["state"] for p in json.load(open(f"{out}/resolved-pins.json"))["pins"]}
for name, state in sorted(pins.items()): print(f"{name} {state.get('version', '-')} {state['revision']}")
styles = []
def walk(node):
    for d in node["dependencies"]:
        if d["identity"] == "swift-style-engine": styles.append(d)
        if d["identity"] == "swift-diagramkit" and d["dependencies"]: problems.append("DiagramKit has dependencies")
        walk(d)
problems = []
walk(json.load(open(f"{out}/dependencies.json")))
if "swift-designtokens" in pins: problems.append("a second DesignTokens provider: swift-designtokens")
if not styles: problems.append("no Swift-Style-Engine")
# Package.swift accepts these versions up to the next major one, so the newest release of each has to work.
for name, least in {"swift-style-engine": (2, 0, 0), "swift-color": (0, 2, 1), "swift-typography": (0, 3, 1),
                    "swift-fonts": (0, 3, 1), "swift-diagramkit": (0, 3, 5)}.items():
    version = pins.get(name, {}).get("version")
    if version is None: problems.append(f"no released version of {name}")
    elif not least <= tuple(int(part) for part in version.split("-")[0].split(".")) < (least[0] + 1, 0, 0):
        problems.append(f"{name} {version} is outside {'.'.join(map(str, least))}..<{least[0] + 1}.0.0")
if any("FontResolution" not in s.get("traits", []) for s in styles): problems.append("Swift-Style-Engine without FontResolution")
if problems: sys.exit("FAIL: " + "; ".join(problems))
PY
run build swift build "${spm[@]}" --build-tests --jobs "${JOBS:-2}"
export STYLES_ARTIFACTS="$out/artifacts"
run test swift test "${spm[@]}" --skip-build
grep -E "Test run with" "$out/test.log" | tee "$out/summary.txt"
