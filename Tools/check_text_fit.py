#!/usr/bin/env python3
"""Paint the text-fit cases in a browser that lacks the engine's fonts and measure the ink.

    Tools/check_text_fit.py --render .build/debug/composition-render --browser chromium

Every run of text is painted alone, black on white, once with the font stack replaced by a wider
font. Its ink has to stay inside the width the layout measured (textLength), so that it cannot
reach a card's clip. The same run without textLength has to overflow somewhere: otherwise the
replacement font is not wide enough and the check proves nothing. Nothing is loaded from a network.
"""
import argparse, html, json, pathlib, re, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
CASES = ROOT / "Tests/TextFit"
SCRIPT = """
const cases = JSON.parse(document.getElementById('cases').textContent), out = [];
const scale = 3, pad = 60;
async function ink(text, width) {
  const w = Math.ceil(width) + 2 * pad, h = 60;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}">${text}</svg>`;
  const image = new Image();
  image.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
  await image.decode();
  const canvas = document.createElement('canvas');
  canvas.width = w * scale; canvas.height = h * scale;
  const context = canvas.getContext('2d', { willReadFrequently: true });
  context.drawImage(image, 0, 0, canvas.width, canvas.height);
  const data = context.getImageData(0, 0, canvas.width, canvas.height).data;
  let left = Infinity, right = -Infinity;
  for (let i = 3; i < data.length; i += 4) if (data[i] > 40) {
    const x = (i >> 2) % canvas.width;
    if (x < left) left = x;
    if (x > right) right = x;
  }
  return right < left ? null : { before: pad - left / scale, after: (right + 1) / scale - pad - width };
}
(async () => {
  for (const c of cases) out.push({ ...c, fitted: await ink(c.fittedText, c.width), free: await ink(c.freeText, c.width) });
  document.getElementById('result').textContent = JSON.stringify(out);
  document.title = 'done';
})();
"""


def runs(svg, name, family):
    for tag, text in re.findall(r"<text ([^>]*)>([^<]*)</text>", svg):
        attributes = dict(re.findall(r'([\w:-]+)="([^"]*)"', tag))
        if "textLength" not in attributes:
            sys.exit(f"{name}: a run of text has no textLength: {text}")
        if not text.strip():
            continue
        style = " ".join(f'{k}="{attributes[k]}"' for k in ("font-size", "font-weight", "font-style") if k in attributes)
        base = f'<text x="60" y="40" font-family="{family}" {style} xml:space="preserve"'
        fit = f' textLength="{attributes["textLength"]}" lengthAdjust="{attributes["lengthAdjust"]}"'
        yield {"case": name, "text": html.unescape(text), "size": float(attributes["font-size"]), "width": float(attributes["textLength"]),
               "fittedText": f"{base}{fit}>{text}</text>", "freeText": f"{base}>{text}</text>"}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--render", required=True)
    parser.add_argument("--browser", required=True)
    parser.add_argument("--family", default="DejaVu Sans", help="an installed font wider than Source Sans 3")
    args = parser.parse_args()
    cases = []
    for path in sorted(CASES.iterdir()):
        for width in (320, 640):
            for dark in ([], ["--dark"]):
                command = [args.render, *dark]
                if path.name.endswith(".composition.json"):
                    request = json.loads(path.read_text(encoding="utf-8"))
                    request["frame"]["width"] = width
                    command, source = command + ["--request", "-"], json.dumps(request)
                else:
                    command, source = command + ["--width", str(width), "-"], path.read_text(encoding="utf-8")
                svg = subprocess.run(command, input=source, capture_output=True, text=True, check=True).stdout
                cases += runs(svg, f"{path.name} {width} {'dark' if dark else 'light'}", args.family)
    with tempfile.TemporaryDirectory() as folder:
        page = pathlib.Path(folder, "fit.html")
        data = json.dumps(cases).replace("<", "\\u003c")
        page.write_text(f'<!DOCTYPE html><meta charset="utf-8"><script type="application/json" id="cases">{data}</script>'
                        f'<pre id="result"></pre><script>{SCRIPT}</script>', encoding="utf-8")
        dom = subprocess.run([args.browser, "--headless=new", "--no-sandbox", "--disable-gpu", f"--user-data-dir={folder}/profile",
                              "--virtual-time-budget=60000", "--dump-dom", page.as_uri()], capture_output=True, text=True, timeout=180)
    found = re.search(r'<pre id="result">(.+?)</pre>', dom.stdout, re.S)
    if not found:
        sys.exit("the browser returned no measurement\n" + dom.stderr[-2000:])
    results = json.loads(html.unescape(found.group(1)))
    # Ink may stand out of the advance width by a side bearing, a small part of the font size.
    failures = [r for r in results if r["fitted"] and max(r["fitted"]["before"], r["fitted"]["after"]) > max(1.0, 0.12 * r["size"])]
    free = [r["free"]["after"] for r in results if r["free"]]
    for r in failures:
        print(f"FAIL {r['case']}: ink {r['fitted']} past {r['width']} pt: {r['text']}")
    if not results or max(free) < 5:
        sys.exit("the replacement font is not wider than the measured one; nothing was proven")
    print(f"{len(results)} runs painted in {args.family}: worst ink past the measured width "
          f"{max(r['fitted']['after'] for r in results if r['fitted']):.2f} pt, without textLength {max(free):.2f} pt")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
