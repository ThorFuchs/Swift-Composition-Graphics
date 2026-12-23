#!/usr/bin/env bash
# Draws the examples again and writes what is derived from them: the measured inventory of the R0
# catalogue, the requests that need no asset, the complete tier sets, the qualification report and the
# visual answers.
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
"$render" --inventory "$r0/specimens.json" --standalone "$out/standalone" --tier-sets "$out/tier-sets.json" --qualification "$out/qualification.json" > "$out/readiness.json"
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
publish "$out/tier-sets.json" "$r0/tier-sets.json"
publish "$out/qualification.json" Reports/R0/qualification.json

# Outlines, so that the pictures look the same on a page that has no Source Sans 3.
answers=Examples/Catalog/Answers
"$render" --answers "$answers/catalog.json" --outlines "$out/rendered"
publish "$out/rendered" "$answers/rendered"
# DocC finds an image by its name and `~dark` inside the module's own catalogue.
mkdir -p "$out/docc"
for id in two-options three-steps decision combined-answer; do cp "$out/rendered/$id-640"*.svg "$out/docc/"; done
publish "$out/docc" Sources/CompositionDiagrams/Documentation.docc/Resources
echo "examples: ${mode:-updated}"
