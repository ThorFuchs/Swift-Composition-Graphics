#!/usr/bin/env python3
"""Generates Sources/CompositionLayout/GeneratedIcons.swift from lucide-static.

Usage: python Tools/build_icons.py PATH/TO/lucide-static/package [--check]

Icon names come from Tools/icons/names.json: ChatKit's own names and the names seen in
conversation exports, each mapped to a Lucide icon, plus prefix fallbacks. Every shape is
converted to an absolute path of M, L, C and Z commands on Lucide's 24 x 24 grid, so the
renderers need no arc or shape support. Lucide is ISC-licensed; see ThirdPartyNotices.md.
"""
import json, math, re, sys, xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Sources/CompositionLayout/GeneratedIcons.swift"


def fmt(v):
    v = round(v, 3)
    if v == 0:
        v = 0.0
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return "0" if s in ("", "-0") else s


def tokens(d):
    for m in re.finditer(r"[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?", d):
        yield m.group(0)


def arc_to_cubics(x1, y1, rx, ry, phi, fa, fs, x2, y2):
    if (x1, y1) == (x2, y2):
        return []
    if rx == 0 or ry == 0:
        return [(x1, y1, x2, y2, x2, y2)]
    rx, ry = abs(rx), abs(ry)
    cp, sp = math.cos(math.radians(phi)), math.sin(math.radians(phi))
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
    lam = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
    if lam > 1:
        s = math.sqrt(lam)
        rx, ry = rx * s, ry * s
    num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
    den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
    co = math.sqrt(max(0.0, num / den)) if den else 0.0
    if fa == fs:
        co = -co
    cxp, cyp = co * rx * y1p / ry, -co * ry * x1p / rx
    cx = cp * cxp - sp * cyp + (x1 + x2) / 2
    cy = sp * cxp + cp * cyp + (y1 + y2) / 2

    def ang(ux, uy, vx, vy):
        a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a

    t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
    dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
    if not fs and dt > 0:
        dt -= 2 * math.pi
    elif fs and dt < 0:
        dt += 2 * math.pi
    n = max(1, math.ceil(abs(dt) / (math.pi / 2) - 1e-9))
    step = dt / n
    k = 4 / 3 * math.tan(step / 4)
    out = []
    t = t1
    for _ in range(n):
        c1, s1 = math.cos(t), math.sin(t)
        c2, s2 = math.cos(t + step), math.sin(t + step)
        p1 = (c1 - k * s1, s1 + k * c1)
        p2 = (c2 + k * s2, s2 - k * c2)
        p3 = (c2, s2)
        pts = []
        for (px, py) in (p1, p2, p3):
            px, py = px * rx, py * ry
            pts += [cp * px - sp * py + cx, sp * px + cp * py + cy]
        out.append(tuple(pts))
        t += step
    return out


def path_commands(d):
    toks = list(tokens(d))
    i, cmd = 0, None
    x = y = sx = sy = 0.0
    lc = None  # last control point for S/T
    lq = None
    out = []

    def num():
        nonlocal i
        v = float(toks[i]); i += 1
        return v

    while i < len(toks):
        if re.fullmatch(r"[A-Za-z]", toks[i]):
            cmd = toks[i]; i += 1
            if cmd in "Zz":
                out.append(("Z",)); x, y = sx, sy; lc = lq = None
                continue
        rel = cmd.islower()
        c = cmd.upper()
        ox, oy = (x, y) if rel else (0.0, 0.0)
        if c == "M":
            x, y = num() + ox, num() + oy; sx, sy = x, y
            out.append(("M", x, y)); cmd = "l" if rel else "L"; lc = lq = None
        elif c == "L":
            x, y = num() + ox, num() + oy; out.append(("L", x, y)); lc = lq = None
        elif c == "H":
            x = num() + (x if rel else 0); out.append(("L", x, y)); lc = lq = None
        elif c == "V":
            y = num() + (y if rel else 0); out.append(("L", x, y)); lc = lq = None
        elif c == "C":
            a, b, cc, dd, e, f = (num() + ox, num() + oy, num() + ox, num() + oy, num() + ox, num() + oy)
            out.append(("C", a, b, cc, dd, e, f)); lc = (cc, dd); lq = None; x, y = e, f
        elif c == "S":
            a, b = (2 * x - lc[0], 2 * y - lc[1]) if lc else (x, y)
            cc, dd, e, f = num() + ox, num() + oy, num() + ox, num() + oy
            out.append(("C", a, b, cc, dd, e, f)); lc = (cc, dd); lq = None; x, y = e, f
        elif c in "QT":
            if c == "Q":
                qx, qy = num() + ox, num() + oy
            else:
                qx, qy = (2 * x - lq[0], 2 * y - lq[1]) if lq else (x, y)
            e, f = num() + ox, num() + oy
            out.append(("C", x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y), e + 2 / 3 * (qx - e), f + 2 / 3 * (qy - f), e, f))
            lq = (qx, qy); lc = None; x, y = e, f
        elif c == "A":
            rx, ry, phi, fa, fs = num(), num(), num(), num(), num()
            e, f = num() + ox, num() + oy
            for seg in arc_to_cubics(x, y, rx, ry, phi, int(fa), int(fs), e, f):
                out.append(("C",) + seg)
            x, y = e, f; lc = lq = None
        else:
            raise ValueError(f"unsupported command {cmd}")
    return out


def ellipse(cx, cy, rx, ry):
    k = 0.5522847498
    return [("M", cx + rx, cy),
            ("C", cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry),
            ("C", cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy),
            ("C", cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry),
            ("C", cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy), ("Z",)]


def rect(x, y, w, h, rx, ry):
    if not rx and not ry:
        return [("M", x, y), ("L", x + w, y), ("L", x + w, y + h), ("L", x, y + h), ("Z",)]
    rx = min(rx or ry, w / 2); ry = min(ry or rx, h / 2); k = 0.5522847498
    return [("M", x + rx, y), ("L", x + w - rx, y), ("C", x + w - rx + k * rx, y, x + w, y + ry - k * ry, x + w, y + ry),
            ("L", x + w, y + h - ry), ("C", x + w, y + h - ry + k * ry, x + w - rx + k * rx, y + h, x + w - rx, y + h),
            ("L", x + rx, y + h), ("C", x + rx - k * rx, y + h, x, y + h - ry + k * ry, x, y + h - ry),
            ("L", x, y + ry), ("C", x, y + ry - k * ry, x + rx - k * rx, y, x + rx, y), ("Z",)]


def element_commands(el):
    tag = el.tag.split("}")[-1]
    g = lambda k, dflt=0.0: float(el.get(k, dflt))
    if tag == "path":
        return path_commands(el.get("d"))
    if tag == "circle":
        return ellipse(g("cx"), g("cy"), g("r"), g("r"))
    if tag == "ellipse":
        return ellipse(g("cx"), g("cy"), g("rx"), g("ry"))
    if tag == "rect":
        return rect(g("x"), g("y"), g("width"), g("height"), g("rx"), g("ry"))
    if tag == "line":
        return [("M", g("x1"), g("y1")), ("L", g("x2"), g("y2"))]
    if tag in ("polyline", "polygon"):
        nums = [float(v) for v in re.findall(r"[-+]?(?:\d*\.\d+|\d+\.?)", el.get("points"))]
        pts = list(zip(nums[0::2], nums[1::2]))
        cmds = [("M",) + pts[0]] + [("L",) + p for p in pts[1:]]
        return cmds + ([("Z",)] if tag == "polygon" else [])
    raise ValueError(f"unsupported element {tag}")


def encode(cmds):
    return " ".join(c[0] + (" " + " ".join(fmt(v) for v in c[1:]) if len(c) > 1 else "") for c in cmds)


def icon(pkg, name):
    tree = ET.parse(pkg / "icons" / f"{name}.svg")
    return [encode(element_commands(el)) for el in tree.getroot() if el.tag.split("}")[-1] != "title"]


def swift_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    pkg = Path(sys.argv[1])
    version = json.loads((pkg / "package.json").read_text())["version"]
    spec = json.loads((ROOT / "Tools/icons/names.json").read_text())
    targets = sorted(set(spec["names"].values()) | {p[1] for p in spec["prefixes"]} | {spec["fallback"]})
    lines = ["// SPDX-License-Identifier: Apache-2.0 AND ISC",
             f"// Generated by Tools/build_icons.py from lucide-static {version}; do not edit.",
             "// Icon shapes: Lucide (ISC License, Copyright (c) Lucide Icons and Contributors). See ThirdPartyNotices.md.",
             "",
             "extension IconCatalog {",
             f"    static let lucideVersion = {swift_string(version)}",
             f"    static let fallbackName = {swift_string(spec['fallback'])}",
             "    /// Widget icon names (ChatKit's own and those seen in exports) to Lucide names.",
             "    static let names: [String: String] = ["]
    lines += [f"        {swift_string(k)}: {swift_string(v)}," for k, v in sorted(spec["names"].items())]
    lines += ["    ]", "    /// Fallbacks for unknown names, tried in order.", "    static let prefixes: [(String, String)] = ["]
    lines += [f"        ({swift_string(a)}, {swift_string(b)})," for a, b in spec["prefixes"]]
    lines += ["    ]", "    /// Widget names drawn filled.", "    static let filled: Set<String> = [" + ", ".join(swift_string(n) for n in spec["filled"]) + "]",
              "    /// Lucide shapes on a 24 x 24 grid, stroked at width 2 with round caps and joins.",
              "    static let shapes: [String: [String]] = ["]
    for t in targets:
        lines.append(f"        {swift_string(t)}: [" + ", ".join(swift_string(p) for p in icon(pkg, t)) + "],")
    lines += ["    ]", "}", ""]
    text = "\n".join(lines)
    if "--check" in sys.argv:
        if OUT.read_text() != text:
            sys.exit(f"{OUT} is out of date")
        print(f"{OUT.name} is current ({len(targets)} icons)")
        return
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text)
    print(f"wrote {OUT} ({len(targets)} icons)")


if __name__ == "__main__":
    main()
