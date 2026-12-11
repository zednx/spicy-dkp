#!/usr/bin/env bash
# tools/preview/listing.sh: the CurseForge screenshots in docs/screenshots/, cropped to the window
# (no background), with no test markers. The main window's pages, then the roll windows in both
# looks (classic-*, modern-*). Needs what shot.js needs, plus Python 3 with Pillow.
#   bash tools/preview/listing.sh
set -euo pipefail
cd "$(dirname "$0")"
out=../../docs/screenshots
mkdir -p "$out"
rm -f "$out"/*.png
export SLR_CLEAN=1
export NODE_PATH="${NODE_PATH:-$(npm root -g)}"
shot() { node shot.js "$1" "$out/$2.png" > /dev/null; }
for p in home loot+test raids+test raiders+test bis; do shot "page:$p" "page-${p%+test}"; done
for s in popup popup:lock results results:pug control; do
  n=${s/:/-}
  shot "$s" "classic-$n"
  shot "$s@modern" "modern-$n"
done
python3 - "$out" <<'PY'
import glob, sys
from PIL import Image, ImageFilter
for f in sorted(glob.glob(sys.argv[1] + "/*.png")):
    im = Image.open(f).convert("RGB")
    w, h = im.size
    # the window's edges are the only sharp lines on the soft background
    edges = im.convert("L").filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v > 40 else 0)
    x0, y0, x1, y1 = edges.crop((4, 4, w - 4, h - 4)).getbbox()
    im.crop((x0 + 4, y0 + 4, x1 + 4, y1 + 4)).save(f, optimize=True)
    print(f.split("/")[-1], x1 - x0, "x", y1 - y0)
PY
