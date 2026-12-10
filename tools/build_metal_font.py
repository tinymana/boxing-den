#!/usr/bin/env python3
"""Turns assets/fonts/boxing_den_glyph_reference.png (reference artwork, unevenly spaced,
with overlapping glows) into a usable bitmap font: assets/fonts/boxing_den_metal.png + .fnt.

Each glyph is found as a connected solid shape, takes the pixels nearest to it (so a
neighbour's glow is not dragged along), and is repacked with padding on a common baseline.
Digits 5-9 are red in the artwork; they are shifted to the same gold as the rest so a
"ROUND 5" does not change colour. The original sheet is left untouched.
Covers A-Z, 0-9 and ! . , ? & % # $ ( ) [ ] { } + - x / = " ' : ;  Headings only.
"""
import colorsys, os
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = np.asarray(Image.open(os.path.join(ROOT, "assets/fonts/boxing_den_glyph_reference.png")).convert("RGBA")).copy()
alpha = src[..., 3]
labels, count = ndimage.label(alpha > 200)
boxes = ndimage.find_objects(labels)
shapes = []
for i, box in enumerate(boxes):
    if (labels[box] == i + 1).sum() > 300:
        shapes.append((i + 1, box[1].start, box[0].start, box[1].stop, box[0].stop))
# every pixel belongs to its nearest solid shape
_, nearest = ndimage.distance_transform_edt(labels == 0, return_indices=True)
owner = labels[nearest[0], nearest[1]]
distance = ndimage.distance_transform_edt(labels == 0)

ROWS = [((0, 190), "ABCDEFGHIJKLM"), ((190, 370), "NOPQRSTUVWXYZ"), ((370, 545), "0123456789")]
PUNCT = ["!!", ".", ",", "??", "&", "%", "#", "$", "(", ")", "[", "]", "{", "}", "+", "-", "x", "/", "==", '""', "'", "::", ";;"]
glyphs = []      # (char, image RGBA, offset of top from baseline (negative up), scale)
CAP = 150.0

def cut(ids, x0, y0, x1, y1, pad=10):
    x0 = max(0, x0 - pad); y0 = max(0, y0 - pad); x1 = min(src.shape[1], x1 + pad); y1 = min(src.shape[0], y1 + pad)
    piece = src[y0:y1, x0:x1].copy()
    keep = np.isin(owner[y0:y1, x0:x1], ids) & (distance[y0:y1, x0:x1] < 12)
    piece[..., 3] = np.where(keep, piece[..., 3], 0)
    return piece, x0, y0

for (top, bottom), chars in ROWS:
    row = sorted([s for s in shapes if top <= (s[2] + s[4]) / 2 < bottom], key=lambda s: s[1])
    assert len(row) == len(chars), (chars, len(row))
    baseline = float(np.median([s[4] for s in row]))
    cap = float(np.median([s[4] - s[2] for s in row]))
    for s, ch in zip(row, chars):
        piece, x0, y0 = cut([s[0]], s[1], s[2], s[3], s[4])
        if ch in "56789":
            rgb = piece[..., :3].astype(np.float32) / 255.0
            mx = rgb.max(axis=2); mn = rgb.min(axis=2)
            red = (rgb[..., 0] > rgb[..., 1] * 1.35) & (mx - mn > 0.18)
            lum = rgb @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
            gold = np.stack([np.clip(lum * 2.1, 0, 1), np.clip(lum * 1.65, 0, 1), np.clip(lum * 0.85, 0, 1)], axis=2)
            piece[..., :3] = np.where(red[..., None], (gold * 255).astype(np.uint8), piece[..., :3])
        glyphs.append((ch, piece, y0 - baseline, CAP / cap, s[3] - s[1]))

row = sorted([s for s in shapes if (s[2] + s[4]) / 2 >= 545], key=lambda s: s[1])
assert len(row) == sum(len(p) for p in PUNCT), len(row)
tall = [s for s in row if s[4] - s[2] > 100]
baseline = float(np.median([s[4] for s in tall])); cap = float(np.median([s[4] - s[2] for s in tall]))
at = 0
for group in PUNCT:
    parts = row[at:at + len(group)]; at += len(group)
    x0 = min(p[1] for p in parts); y0 = min(p[2] for p in parts); x1 = max(p[3] for p in parts); y1 = max(p[4] for p in parts)
    piece, px, py = cut([p[0] for p in parts], x0, y0, x1, y1)
    glyphs.append((group[0], piece, py - baseline, CAP / cap, x1 - x0))

# repack: scale every glyph to the common cap height, lay out in rows
cells = []
for ch, piece, top, scale, solid in glyphs:
    img = Image.fromarray(piece, "RGBA")
    img = img.resize((max(1, round(img.width * scale)), max(1, round(img.height * scale))), Image.LANCZOS)
    cells.append((ch, img, top * scale, solid * scale))
WIDTH = 2048; x = y = 4; line = 0; placed = []
for ch, img, top, solid in cells:
    if x + img.width + 4 > WIDTH:
        x = 4; y += line + 4; line = 0
    placed.append((ch, img, x, y, top, solid)); x += img.width + 4; line = max(line, img.height)
atlas = Image.new("RGBA", (WIDTH, y + line + 4), (0, 0, 0, 0))
for ch, img, gx, gy, top, solid in placed:
    atlas.paste(img, (gx, gy))
atlas.save(os.path.join(ROOT, "assets/fonts/boxing_den_metal.png"))
BASE = 190; LINE = 230
out = ['info face="Boxing Den Metal" size=%d bold=0 italic=1 charset="" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=4,4' % LINE,
       'common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0' % (LINE, BASE, atlas.width, atlas.height),
       'page id=0 file="boxing_den_metal.png"', 'chars count=%d' % (len(placed) + 1),
       'char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 xadvance=%d page=0 chnl=15' % round(CAP * 0.42)]
for ch, img, gx, gy, top, solid in placed:
    # The slant leaves air beside some letters; close it up (not every engine applies kerning).
    nudge_left = {"A": 20, "J": 14}.get(ch, 0)
    tighter = {"V": 18, "Y": 16, "T": 12, "W": 8, "P": 8, "F": 8, "A": 16, "J": 10}.get(ch, 0)
    advance = round(solid * 0.9 + 6) - tighter
    out.append('char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15' % (ord(ch), gx, gy, img.width, img.height, -round((img.width - solid) / 2) - nudge_left, round(BASE + top), advance))
# The lettering slants, so some pairs need pulling together.
pairs = {}
for left, rights, amount in (("V", "AJ", -30), ("W", "AJ", -24), ("Y", "AJ", -30), ("T", "AJ", -26), ("P", "AJ", -22), ("F", "AJ", -22), ("A", "VWYT", -24), ("L", "TVWY", -22), ("J", "A", -24), ("K", "O", -8), ("R", "O", -6)):
    for right in rights:
        pairs[(left, right)] = amount
out.append("kernings count=%d" % len(pairs))
for (left, right), amount in pairs.items():
    out.append("kerning first=%d second=%d amount=%d" % (ord(left), ord(right), amount))
open(os.path.join(ROOT, "assets/fonts/boxing_den_metal.fnt"), "w").write("\n".join(out) + "\n")
print("glyphs", len(placed), "atlas", atlas.size)
