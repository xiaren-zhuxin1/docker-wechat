#!/usr/bin/env python3
"""Patch jlesage's noVNC page for WeChat Web.

Usage: patch-novnc.py <novnc_root> <widgets.html>

- injects window.__wxUI = UI before UI.start()
- injects widgets (toast/clipboard bridge, collapsible resolution menu,
  browser-pixel 1:1 fit, IME focus/composition guard) before </body>
- replaces the encoder preference list in core/rfb.js with lossless-only
"""
import re
import sys
from pathlib import Path

LOSSY_BLOCK = re.compile(
    r"if \(this\._fbDepth == 24\) \{.*?"
    r"encs\.push\(encodings\.encodingZlib\);\s*\}",
    re.S,
)
LOSSLESS_BLOCK = """if (this._fbDepth == 24) {
            // Prefer lossless encodings so text stays sharp at any DPI.
            encs.push(encodings.encodingZRLE);
            encs.push(encodings.encodingHextile);
            encs.push(encodings.encodingRRE);
            encs.push(encodings.encodingZlib);
        }"""


def patch_index(index: Path, widgets: str) -> None:
    s = index.read_text()
    if "window.__wxUI = UI;" not in s:
        s = s.replace("        UI.start();", "        window.__wxUI = UI;\n        UI.start();", 1)
    if 'id="wxResBox"' not in s:
        s = s.replace("</body>", widgets + "\n</body>", 1)
    index.write_text(s)


def patch_rfb(rfb: Path) -> None:
    s = rfb.read_text()
    if "Prefer lossless encodings so text stays sharp at any DPI." in s:
        return
    m = LOSSY_BLOCK.search(s)
    if not m:
        print(f"WARN: encoder block not found in {rfb}", file=sys.stderr)
        return
    s = s[:m.start()] + LOSSLESS_BLOCK + s[m.end():]
    rfb.write_text(s)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    root = Path(sys.argv[1])
    widgets = Path(sys.argv[2]).read_text()
    index = root / "index.html"
    if index.exists():
        patch_index(index, widgets)
    else:
        print(f"WARN: {index} not found", file=sys.stderr)
    rfb = root / "core" / "rfb.js"
    if rfb.exists():
        patch_rfb(rfb)
    else:
        print(f"WARN: {rfb} not found", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
