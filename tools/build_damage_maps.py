#!/usr/bin/env python3
"""Builds the injury maps each boxer body is drawn with.

Input 1: the injury sheets in assets/damage/source: three 512 px panels on black per
injury (mild, moderate, severe). They are NOT applied as pictures. Each is reduced to a
mask of the *effect only* (how bruised, how bloody, where the scar runs), so the shader
can tint whatever skin tone is underneath.
Input 2: per body, where every texel of its texture sits on the body
(blender/kit_regions_export.py -> <id>_tris.npy, <id>_shape.npy).

Output per body, both in the body's own UV layout:
  boxer_<id>_damage.png   R bruise, G blood/cut, B scar, A scrape. Each is a "growth map":
                          bright texels appear at mild severity, dim ones only when severe,
                          so one channel covers all three reference severities smoothly.
  boxer_<id>_regions.png  R = which bruise place a texel belongs to, G = which wound place, B = which scar
                          (so left and right, eye and cheek, stay independent).
Swap in better reference art by replacing the crops and running this again.
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "damage", "source")
WORK = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/in4"
BRUISE = ["eye_L", "eye_R", "cheek_L", "cheek_R", "nose", "lip", "ribs_L", "ribs_R", "chest"]
WOUND = ["brow_L", "brow_R", "cheek_L", "cheek_R", "nose", "lip"]

def blur(x, radius):
    return np.asarray(Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255.0

def soft_map(name, size, smooth):
    """Bruises and scrapes: the severe panel as one soft blob. The shader lowers a threshold
    through it as severity rises, so the mark spreads from its core and never has an edge."""
    sheet = np.asarray(Image.open(os.path.join(SRC, name + "_color.png")).convert("RGB")).astype(np.float32) / 255.0
    p = np.clip((sheet[:, 1024:1536].max(axis=2) - 0.03) * 1.5, 0, 1)
    ys, xs = np.where(p > 0.08)
    crop = p[max(ys.min() - 8, 0):ys.max() + 9, max(xs.min() - 8, 0):xs.max() + 9]
    m = np.asarray(Image.fromarray((crop * 255).astype(np.uint8)).resize(size, Image.LANCZOS)).astype(np.float32) / 255.0
    h, w = m.shape
    yy, xx = np.mgrid[0:h, 0:w]
    dome = np.clip(1.0 - np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2), 0, 1) ** 0.7
    out = blur(m, smooth) * (0.35 + 0.65 * dome) * np.clip(dome * 4.0, 0, 1)
    return out / out.max()

def growth_map(name, size, smooth=0.0, gain=1.6, use_height=False, floor=0.035):
    """Three 512 panels on black (mild, moderate, severe) -> one growth map, cropped to the art.
    The black background is the mask: how far a texel is from black is how marked it is."""
    sheet = np.asarray(Image.open(os.path.join(SRC, name + ("_height.png" if use_height else "_color.png"))).convert("RGB")).astype(np.float32) / 255.0
    panels = [sheet[:, i * 512:(i + 1) * 512].max(axis=2) for i in range(3)]
    panels = [np.clip((p - floor) * gain, 0, 1) for p in panels]
    ys, xs = np.where(np.maximum.reduce(panels) > 0.08)
    x0, x1, y0, y1 = max(xs.min() - 8, 0), min(xs.max() + 8, 511), max(ys.min() - 8, 0), min(ys.max() + 8, 511)
    levels = []
    for p in panels:
        im = Image.fromarray((p[y0:y1 + 1, x0:x1 + 1] * 255).astype(np.uint8)).resize(size, Image.LANCZOS)
        m = np.asarray(im).astype(np.float32) / 255.0
        levels.append(blur(m, smooth) if smooth > 0 else m)
    # 1.0 = shows from mild, 0.67 from moderate, 0.34 severe only; brightness inside a level keeps the art's texture
    solid = [np.clip(m / 0.3, 0, 1) for m in levels]
    g = np.maximum.reduce([solid[0] * (0.72 + 0.28 * levels[0]), solid[1] * (0.4 + 0.27 * levels[1]), solid[2] * (0.07 + 0.27 * levels[2])])
    g = blur(g, 0.7)
    print("map %-22s art %dx%d px  cover mild %.0f%%  moderate %.0f%%  severe %.0f%%" % (name, x1 - x0, y1 - y0, 100 * (g > 0.7).mean(), 100 * (g > 0.38).mean(), 100 * (g > 0.05).mean()))
    return g

maps = {
    "bruise_eye": soft_map("01_round_bruise", (96, 96), 2.0),
    "bruise_cheek": soft_map("02_oval_bruise", (128, 80), 2.0),
    "bruise_body": soft_map("02b_bruise_alternate", (128, 96), 1.5),
    "blood_brow": growth_map("03_cut", (128, 72), gain=2.2, floor=0.2, use_height=True),
    "blood_nose": growth_map("04_nosebleed", (72, 128), gain=2.4, floor=0.22),
    "blood_lip": growth_map("05_split_lip", (128, 64), gain=2.4, floor=0.3),
    "scrape": soft_map("06_scrape", (112, 96), 0.6),
    "scar": growth_map("07_scar_straight", (128, 40), use_height=True),
    "scar_curved": growth_map("08_scar_curved", (128, 96), use_height=True),
}
os.makedirs("/tmp/damage_masks", exist_ok=True)
for name, m in maps.items():
    Image.fromarray((m * 255).astype(np.uint8)).save("/tmp/damage_masks/" + name + ".png")

def sample(m, u, v):
    """u, v in -1..1 (v up) -> mask value, feathered to nothing at the edge of the place."""
    h, w = m.shape
    x = np.clip(((u + 1) * 0.5 * (w - 1)).astype(int), 0, w - 1)
    y = np.clip(((1 - v) * 0.5 * (h - 1)).astype(int), 0, h - 1)
    edge = np.sqrt(u * u + v * v)          # round feather: no place ends in a straight line
    return m[y, x] * np.clip((1.0 - edge) / 0.3, 0, 1)

models = json.load(open(os.path.join(ROOT, "data", "boxer_models.json")))
VARIANTS = 3      # the same injuries, turned, shrunk and shifted, so no two fights mark a face alike
for tag, info in models.items():
    tris = np.load(os.path.join(WORK, tag + "_tris.npy")); shape = np.load(os.path.join(WORK, tag + "_shape.npy"))
    N = 1024
    pos = np.zeros((N, N, 3), dtype=np.float32); nrm = np.zeros((N, N, 3), dtype=np.float32); hit = np.zeros((N, N), dtype=bool)
    for row, corners in zip(tris, shape):
        uv = np.array([[row[1 + 2 * i] * N, (1.0 - row[2 + 2 * i]) * N] for i in range(3)])
        x0, y0 = np.floor(uv.min(axis=0)).astype(int); x1, y1 = np.ceil(uv.max(axis=0)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, N - 1), min(y1, N - 1)
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (uv[1, 1] - uv[2, 1]) * (uv[0, 0] - uv[2, 0]) + (uv[2, 0] - uv[1, 0]) * (uv[0, 1] - uv[2, 1])
        if abs(d) < 1e-9: continue
        w0 = ((uv[1, 1] - uv[2, 1]) * (gx - uv[2, 0]) + (uv[2, 0] - uv[1, 0]) * (gy - uv[2, 1])) / d
        w1 = ((uv[2, 1] - uv[0, 1]) * (gx - uv[2, 0]) + (uv[0, 0] - uv[2, 0]) * (gy - uv[2, 1])) / d
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any(): continue
        w = np.stack([w0, w1, w2], axis=-1)[inside]
        ys, xs = (gy[inside] - 0.5).astype(int), (gx[inside] - 0.5).astype(int)
        pos[ys, xs] = w @ corners[:, :3]; nrm[ys, xs] = w @ corners[:, 3:]; hit[ys, xs] = True
    s = float(info["height"]) / 1.9; H = float(info["height"]); floor = float(info["floor"])
    eyes, face = info["eyes"], info["face"]
    X, Y, Z = pos[..., 0], pos[..., 1], pos[..., 2]
    front = hit & (nrm[..., 1] < -0.15)
    for variant in range(VARIANTS):
        rng = np.random.default_rng(sum(map(ord, tag)) * 10 + variant)
        out = np.zeros((N, N, 4), dtype=np.float32); ids = np.zeros((N, N, 3), dtype=np.uint8)

        def place(centre, half, depth, flip, body=False):
            u = (X - centre[0]) / (half[0] * s) * (-1.0 if flip else 1.0); v = (Z - centre[2]) / (half[1] * s)
            if variant > 0:
                # turn, shrink and shift the art inside its place (the place itself stays put)
                turn = rng.uniform(-0.6, 0.6); size = rng.uniform(0.68, 0.95); du, dv = rng.uniform(-0.16, 0.16, 2)
                aspect = half[0] / half[1]
                ur, vr = u * aspect, v
                ur, vr = ur * np.cos(turn) - vr * np.sin(turn), ur * np.sin(turn) + vr * np.cos(turn)
                u2, v2 = (ur / aspect - du) / size, (vr - dv) / size
                inside = (np.abs(u) < 1) & (np.abs(v) < 1)
                u, v = np.where(inside, u2, u), np.where(inside, v2, v)
                box = inside
            else:
                box = (np.abs(u) < 1) & (np.abs(v) < 1)
            ok = box & (hit & (nrm[..., 1] < 0.15) if body else front & (np.abs(Y - centre[1]) < depth * s))
            return u, v, ok

        def put(channel, id_channel, place_id, mask, centre, half, flip=False, body=False, depth=0.07):
            u, v, ok = place(centre, half, depth, flip, body)
            value = np.where(ok & (np.abs(u) < 1) & (np.abs(v) < 1), sample(mask, u, v), 0.0)
            better = value > out[..., channel]
            out[..., channel] = np.where(better, value, out[..., channel])
            if id_channel is not None:
                ids[..., id_channel] = np.where(ok & (better | (ids[..., id_channel] == 0)), place_id, ids[..., id_channel])

        for side, name in ((0, "L"), (1, "R")):
            eye = eyes["swell_" + name]; cheek = face["swell_cheek_" + name]; flip = side == 1
            brow = (eye[0], eye[1], eye[2] + 0.012 * s)
            put(0, 0, 1 + BRUISE.index("eye_" + name), maps["bruise_eye"], eye, (0.04, 0.03), flip)
            put(0, 0, 1 + BRUISE.index("cheek_" + name), maps["bruise_cheek"], cheek, (0.04, 0.032), flip)
            put(1, 1, 1 + WOUND.index("brow_" + name), maps["blood_brow"], brow, (0.026, 0.03), flip)
            put(3, 1, 1 + WOUND.index("cheek_" + name), maps["scrape"], cheek, (0.036, 0.026), flip)
            put(2, 2, 1 + WOUND.index("brow_" + name), maps["scar"], (eye[0], eye[1], eye[2] + 0.024 * s), (0.036, 0.012), flip)          # scar through the brow
            put(2, 2, 1 + WOUND.index("cheek_" + name), maps["scar_curved"], cheek, (0.03, 0.024), not flip)                                     # and across the cheekbone
            ribs = ((0.118 if side == 0 else -0.118) * s, 0.0, floor + 0.615 * H)
            put(0, 0, 1 + BRUISE.index("ribs_" + name), maps["bruise_body"], ribs, (0.085, 0.1), flip, body=True)
        nose, lip = face["swell_nose"], face["swell_lip"]
        put(0, 0, 1 + BRUISE.index("nose"), maps["bruise_cheek"], nose, (0.026, 0.03))
        put(0, 0, 1 + BRUISE.index("lip"), maps["bruise_cheek"], (lip[0], lip[1], lip[2] - 0.012 * s), (0.04, 0.026))
        put(1, 1, 1 + WOUND.index("nose"), maps["blood_nose"], (nose[0], nose[1], nose[2] - 0.012 * s), (0.034, 0.034))
        put(1, 1, 1 + WOUND.index("lip"), maps["blood_lip"], lip, (0.036, 0.024))
        put(2, 2, 1 + WOUND.index("nose"), maps["scar"], (nose[0], nose[1], nose[2] + 0.02 * s), (0.016, 0.008))                  # bridge of the nose
        put(2, 2, 1 + WOUND.index("lip"), maps["scar"], (lip[0] + 0.012 * s, lip[1], lip[2] + 0.004 * s), (0.016, 0.008))
        put(0, 0, 1 + BRUISE.index("chest"), maps["bruise_body"], (0.0, 0.0, floor + 0.725 * H), (0.15, 0.075), body=True)
        # scars and scrapes use the wound places for their ids: nearest wound place by position
        damage = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")
        damage.save(os.path.join(ROOT, "assets", "models", "boxer_%s_damage%s.png" % (tag, ("", "_b", "_c")[variant])))
        if variant > 0: continue
        Image.fromarray(np.dstack([ids[..., 0] * 20, ids[..., 1] * 20, ids[..., 2] * 20]), "RGB").save(os.path.join(ROOT, "assets", "models", "boxer_%s_regions.png" % tag))
        info["damage_map"] = "res://assets/models/boxer_%s_damage.png" % tag
        info["damage_regions"] = "res://assets/models/boxer_%s_regions.png" % tag
        counts = {BRUISE[i]: int((ids[..., 0] == i + 1).sum()) for i in range(len(BRUISE))}
        wounds = {WOUND[i]: int((ids[..., 1] == i + 1).sum()) for i in range(len(WOUND))}
        print(tag, "texels per bruise place", counts, "per wound place", wounds)
# These are data, not pictures: stop Godot from "fixing" colours under zero alpha or compressing them.
for tag in models:
    for kind in ("damage", "damage_b", "damage_c", "regions"):
        path = os.path.join(ROOT, "assets", "models", "boxer_%s_%s.png.import" % (tag, kind))
        if os.path.exists(path):
            text = open(path).read().replace("process/fix_alpha_border=true", "process/fix_alpha_border=false").replace("detect_3d/compress_to=1", "detect_3d/compress_to=0")
            open(path, "w").write(text)
json.dump(models, open(os.path.join(ROOT, "data", "boxer_models.json"), "w"), indent=1)
