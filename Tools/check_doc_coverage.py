#!/usr/bin/env python3
"""Fails when a module declares a public symbol without a documentation comment.

Usage: check_doc_coverage.py SYMBOL_GRAPH_DIR MODULE. Reads the symbol graph that
`swift build -Xswiftc -emit-symbol-graph` wrote. Only symbols declared in this package's sources
count: members that the compiler synthesizes (`hashValue`, `init(rawValue:)`, `!=`) or that come
from protocol extensions in other modules have no source location here and are skipped.
"""
import json
import pathlib
import sys

graphs, module = pathlib.Path(sys.argv[1]), sys.argv[2]
sources = (pathlib.Path(__file__).resolve().parent.parent / "Sources" / module).as_uri()
total, missing = 0, []
for path in sorted(graphs.glob(f"{module}*.symbols.json")):
    for symbol in json.loads(path.read_text())["symbols"]:
        location = symbol.get("location", {}).get("uri", "")
        if not location.startswith(sources) or symbol.get("accessLevel") not in ("public", "open") \
                or symbol["kind"]["identifier"] == "swift.extension":
            continue
        total += 1
        if not symbol.get("docComment", {}).get("lines"):
            missing.append(f"{'.'.join(symbol['pathComponents'])} ({location.rsplit('/', 1)[-1]}:{symbol['location']['position']['line'] + 1})")
print(f"{module}: {total - len(missing)} of {total} public symbols documented")
for item in sorted(missing):
    print("  undocumented:", item)
sys.exit(1 if missing else 0)
