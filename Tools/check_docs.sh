#!/usr/bin/env bash
# Builds the DocC documentation of every library module and fails on any DocC warning
# (unresolved links, unknown symbols) or on a public symbol without documentation.
# CompositionPDF needs CoreGraphics and is checked only on Apple platforms.
set -euo pipefail
cd "$(dirname "$0")/.."
work="${TMPDIR:-/tmp}/composition-docs"
rm -rf "$work"
mkdir -p "$work/graphs" "$work/archives"
# SwiftPM writes the symbol graphs of every module, dependencies included, and prints where.
out="$(swift package dump-symbol-graph | sed -n 's/^Files written to //p' | tail -1)"
[[ -d "$out" ]] || { echo "no symbol graphs were written"; exit 1; }
cp "$out"/*.symbols.json "$work/graphs/"
docc=(docc)
if [[ "$(uname)" == "Darwin" ]]; then docc=(xcrun docc); fi
modules=(CompositionCore CompositionMarkup CompositionLayout CompositionSVG CompositionOutlines CompositionTokens CompositionTemplates CompositionDiagrams)
if [[ "$(uname)" == "Darwin" ]]; then modules+=(CompositionPDF); fi
status=0
for module in "${modules[@]}"; do
  graphs="$work/graphs/$module"
  mkdir -p "$graphs"
  cp "$work/graphs/$module.symbols.json" "$graphs/"
  cp "$work/graphs/$module"@*.symbols.json "$graphs/" 2>/dev/null || true
  if ! "${docc[@]}" convert "Sources/$module/Documentation.docc" \
      --additional-symbol-graph-dir "$graphs" \
      --fallback-display-name "$module" \
      --fallback-bundle-identifier "org.swift-composition-graphics.$module" \
      --output-path "$work/archives/$module.doccarchive" \
      --warnings-as-errors \
      >"$work/$module.log" 2>&1; then
    echo "DocC failed for $module:"; cat "$work/$module.log"; status=1; continue
  fi
  python3 Tools/check_doc_coverage.py "$graphs" "$module" || status=1
done
exit $status
