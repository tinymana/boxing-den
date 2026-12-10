#!/usr/bin/env python3
"""Step 2 of the kit masks: builds assets/models/boxer_<id>_kit.png for each body.

In the mask, alpha marks bare skin; red marks the trunks, green the gloves and blue the boots, each as "how much
this texel is the main kit colour" (trim such as a white waistband stays out and is left
alone). The game recolours through it (FighterRig KIT_SHADER), which is what lets one body
become many boxers. Also writes the reference brightness of each part into
data/boxer_models.json. Inputs come from blender/kit_regions_export.py.
"""
import colorsys, json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/in4"
models = json.load(open(os.path.join(ROOT, "data", "boxer_models.json")))

for tag in models:
    base = Image.open(os.path.join(WORK, tag + "_base.png")).convert("RGB")
    size = base.size[0]
    rgb = np.asarray(base).astype(np.float32) / 255.0
    tris = np.load(os.path.join(WORK, tag + "_tris.npy"))
    region = Image.new("L", base.size, 0)
    draw = ImageDraw.Draw(region)
    for row in tris:
        pts = [(row[1 + 2 * i] * size, (1.0 - row[2 + 2 * i]) * size) for i in range(3)]
        draw.polygon(pts, fill=int(row[0]), outline=int(row[0]))
    reg = np.asarray(region)
    mx = rgb.max(axis=2); mn = rgb.min(axis=2)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-5), 0)
    lum = rgb @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
    skin = np.median(rgb[reg == 6], axis=0)                 # arms and chest are certainly skin
    skin_dist = np.linalg.norm(rgb / np.maximum(lum[..., None], 0.05) - skin / max(float(skin @ [0.3, 0.59, 0.11]), 0.05), axis=2)
    not_skin = (skin_dist > 0.33) | (lum < 0.16)
    kit = {"trunks": ((reg == 1) | (reg == 4)) & not_skin, "gloves": reg == 2, "boots": (reg == 3) | ((reg == 5) & not_skin)}
    out = np.zeros((size, size, 4), dtype=np.float32)
    # alpha = bare skin (for skin tone and sweat); hair, eyes and kit stay out
    out[..., 3] = np.clip(1.4 - skin_dist / 0.3, 0.0, 1.0) * (lum > 0.16) * (reg != 2) * (reg != 3)
    info = {}
    for channel, (part, where) in enumerate(kit.items()):
        if where.sum() < 50:
            info[part] = 0.5; continue
        # main colour of the part = median of its texels; mainness falls off with colour distance
        main = np.median(rgb[where], axis=0)
        dist = np.linalg.norm(rgb - main, axis=2)
        spread = max(float(np.percentile(dist[where], 60)), 0.12)
        mainness = np.clip(1.25 - dist / (spread * 1.6), 0.0, 1.0) * where
        out[..., channel] = mainness
        info[part] = round(float(np.median(lum[where & (mainness > 0.6)])) if (where & (mainness > 0.6)).any() else float(main @ [0.3, 0.59, 0.11]), 3)
        print("  %s %-6s main colour #%02x%02x%02x  texels %d" % (tag, part, *(int(c * 255) for c in main), int(where.sum())))
    mask = Image.fromarray((out * 255).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(0.8))
    mask.save(os.path.join(ROOT, "assets", "models", "boxer_%s_kit.png" % tag))
    models[tag]["kit_mask"] = "res://assets/models/boxer_%s_kit.png" % tag
    models[tag]["kit_brightness"] = info
    models[tag]["skin"] = "#%02x%02x%02x" % tuple(int(c * 255) for c in skin)
json.dump(models, open(os.path.join(ROOT, "data", "boxer_models.json"), "w"), indent=1)
print("masks written")
