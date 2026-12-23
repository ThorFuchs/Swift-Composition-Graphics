#!/usr/bin/env bash
# Draws the examples again and writes what is derived from them: the measured inventory of the R0
# catalogue and the requests that need no asset.
#   Tools/update_examples.sh           # rewrite the checked-in files
#   Tools/update_examples.sh --check   # fail when a checked-in file is out of date
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-}"
swift build --product composition-render
render="$(swift build --product composition-render --show-bin-path)/composition-render"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
r0=Examples/Catalog/R0
"$render" --inventory "$r0/specimens.json" --standalone "$out/standalone" > "$out/readiness.json"
# The inventory names the checked-in folder, not the temporary one.
sed -i.bak "s#$out/standalone#$r0/standalone#g" "$out/readiness.json"

# publish FOLDER-OR-FILE TARGET
publish() {
  if [[ "$mode" == --check ]]; then
    diff -r "$1" "$2" || { echo "$2 is out of date: run Tools/update_examples.sh" >&2; exit 1; }
  else
    rm -rf "$2"; cp -R "$1" "$2"
  fi
}
publish "$out/standalone" "$r0/standalone"
publish "$out/readiness.json" "$r0/readiness.json"
echo "examples: ${mode:-updated}"
