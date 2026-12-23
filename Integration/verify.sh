#!/usr/bin/env bash
# Resolves one client fresh, checks the graph SwiftPM resolved, then builds and tests it.
#   Integration/verify.sh styles     # next to released Swift-Styles, Color, Typography and Fonts
#   Integration/verify.sh consumer   # a client that declares only this package
# Writes Integration/results/<platform>-<client>/ (not checked in); `styles` adds the drawn SVGs
# (and PDFs on Apple) and text-runs.json. Needs swift and python3; on Linux also pkg-config,
# libharfbuzz-dev and libfreetype-dev. Leaves the user's git configuration and SwiftPM state alone.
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
global="${GIT_CONFIG_GLOBAL:-$HOME/.gitconfig}"
if [ -e "$global" ]; then cp "$global" "$work/gitconfig"; else touch "$work/gitconfig"; fi
export GIT_CONFIG_GLOBAL="$work/gitconfig"
"$here/use-diagramkit-candidate.sh" | tee "$out/diagramkit.txt"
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
        if d["identity"] == "swift-styles": styles.append(d)
        if d["identity"] == "swift-diagramkit" and d["dependencies"]: problems.append("DiagramKit has dependencies")
        walk(d)
problems = []
walk(json.load(open(f"{out}/dependencies.json")))
if "swift-designtokens" in pins: problems.append("a second DesignTokens provider: swift-designtokens")
if not styles: problems.append("no Swift-Styles")
for name, minor in {"swift-styles": "0.1.", "swift-color": "0.2.", "swift-typography": "0.3.", "swift-fonts": "0.3.",
                    "swift-diagramkit": "0.3."}.items():
    if not pins.get(name, {}).get("version", "").startswith(minor): problems.append(f"{name} is not {minor}x")
if any("FontResolution" not in s.get("traits", []) for s in styles): problems.append("Swift-Styles without FontResolution")
if problems: sys.exit("FAIL: " + "; ".join(problems))
PY
run build swift build "${spm[@]}" --build-tests --jobs "${JOBS:-2}"
export STYLES_ARTIFACTS="$out/artifacts"
run test swift test "${spm[@]}" --skip-build
grep -E "Test run with" "$out/test.log" | tee "$out/summary.txt"
