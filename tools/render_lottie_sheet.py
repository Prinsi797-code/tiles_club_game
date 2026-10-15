#!/usr/bin/env python3
"""
Renders res://images/lotties/bird.json into a transparent spritesheet
(res://images/lotties/bird_sheet.png) that GameScreen.gd plays natively.

Godot can't play Lottie .json without a plugin, so bird.json stays the
source of truth and this script bakes it to frames. Re-run it if bird.json
changes, then copy the printed constants into GameScreen.gd (BIRD_SHEET_*).

    pip install rlottie-python pillow
    python3 tools/render_lottie_sheet.py

The bird's own fly-in/fly-out movement (body position + rotation) is frozen
here so it just flaps in place; the right->left flight is done in Godot.
"""
import copy, json, math, os, sys, tempfile
from rlottie_python import LottieAnimation
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "images", "lotties", "bird.json")
OUT = os.path.join(ROOT, "images", "lotties", "bird_sheet.png")

SCALE = 0.75      # render scale vs. the Lottie canvas (keeps the sheet small)
FRAMES = 72       # 2.4s of flapping @ ~30fps
COLS = 9

d = json.load(open(SRC))
w, h = d["w"], d["h"]
body = next(l for l in d["layers"] if l["nm"] == "body")
hold_p = [k for k in body["ks"]["p"]["k"] if "s" in k][1]["s"]  # hover position
body["ks"]["p"] = {"a": 0, "k": hold_p}
body["ks"]["r"] = {"a": 0, "k": 0}

tmp = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
json.dump(d, tmp); tmp.close()
anim = LottieAnimation.from_file(tmp.name)
W, H = int(w * SCALE), int(h * SCALE)
frames = [anim.render_pillow_frame(frame_num=i, width=W, height=H).convert("RGBA") for i in range(FRAMES)]
os.unlink(tmp.name)

x0, y0, x1, y1 = W, H, 0, 0
for f in frames:
    bb = f.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if bb:
        x0, y0, x1, y1 = min(x0, bb[0]), min(y0, bb[1]), max(x1, bb[2]), max(y1, bb[3])
pad = 3
x0, y0, x1, y1 = max(0, x0 - pad), max(0, y0 - pad), min(W, x1 + pad), min(H, y1 + pad)
cw, ch = x1 - x0, y1 - y0

rows = math.ceil(FRAMES / COLS)
sheet = Image.new("RGBA", (COLS * cw, rows * ch), (0, 0, 0, 0))
for i, f in enumerate(frames):
    sheet.paste(f.crop((x0, y0, x1, y1)), ((i % COLS) * cw, (i // COLS) * ch))
sheet.save(OUT, optimize=True)
print(f"wrote {OUT}  {sheet.size}  cell {cw}x{ch}")
print(f"const BIRD_SHEET_COLS := {COLS}\nconst BIRD_SHEET_ROWS := {rows}\nconst BIRD_FRAME_COUNT := {FRAMES}")
