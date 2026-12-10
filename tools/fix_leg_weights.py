#!/usr/bin/env python3
"""Stops "webbed" legs: skin on one leg that is also pulled by the other leg's bones
(auto-rigging does this where the legs are close together), so the trousers stretch
between the legs when they part. For every vertex clearly on one side, below the crotch,
any pull from the opposite leg is handed to the same bone of its own leg.
Edits the .glb in place (weights only; mesh, skeleton and clips are untouched).
usage: python3 tools/fix_leg_weights.py <file.glb> [...]"""
import json, struct, sys
import numpy as np

CT = {5121: np.uint8, 5123: np.uint16, 5126: np.float32, 5125: np.uint32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

def fix(path):
    data = bytearray(open(path, "rb").read())
    jlen = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + jlen])
    bin0 = 20 + jlen + 8
    def view(index):
        acc = gltf["accessors"][index]; bv = gltf["bufferViews"][acc["bufferView"]]
        dtype = np.dtype(CT[acc["componentType"]]); n = NC[acc["type"]]
        start = bin0 + bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        assert bv.get("byteStride", dtype.itemsize * n) == dtype.itemsize * n
        return np.frombuffer(data, dtype=dtype, count=acc["count"] * n, offset=start).reshape(acc["count"], n), acc
    changed = total = 0
    for skin in gltf.get("skins", []):
        names = [gltf["nodes"][j]["name"] for j in skin["joints"]]
        ibm, _ = view(skin["inverseBindMatrices"])
        rest = {names[i]: np.linalg.inv(ibm[i].reshape(4, 4).T)[:3, 3] for i in range(len(names))}
        def joint(tail): return next((n for n in names if n.endswith(tail)), None)
        if joint("LeftUpLeg") is None: continue
        left_sign = np.sign(rest[joint("LeftUpLeg")][0])
        crotch = min(rest[joint("LeftUpLeg")][1], rest[joint("RightUpLeg")][1]) * 0.97
        swap = {}
        for part in ("UpLeg", "Leg", "Foot", "ToeBase"):
            l, r = joint("Left" + part), joint("Right" + part)
            if l and r: swap[names.index(l)] = names.index(r); swap[names.index(r)] = names.index(l)
        left_set = {names.index(n) for n in names if "Left" in n}
        for node in gltf["nodes"]:
            if "mesh" not in node or node.get("skin") is None: continue
            for prim in gltf["meshes"][node["mesh"]]["primitives"]:
                at = prim["attributes"]
                if "JOINTS_0" not in at: continue
                pos, _ = view(at["POSITION"]); joints, _ = view(at["JOINTS_0"]); weights, wacc = view(at["WEIGHTS_0"])
                for v in range(len(pos)):
                    x, y = pos[v][0] * left_sign, pos[v][1]
                    if y > crotch or abs(x) < (0.012 if y < crotch * 0.78 else 0.06): continue      # between the thighs, cloth may follow both
                    total += 1
                    on_left = x > 0
                    row_j = joints[v].copy(); row_w = weights[v].astype(np.float64)
                    touched = False
                    for k in range(4):
                        j = int(row_j[k])
                        if row_w[k] > 0 and j in swap and ((j in left_set) != on_left):
                            row_j[k] = swap[j]; touched = True
                    if not touched: continue
                    merged = {}
                    for k in range(4): merged[int(row_j[k])] = merged.get(int(row_j[k]), 0.0) + row_w[k]
                    items = sorted(merged.items(), key=lambda it: -it[1]) + [(0, 0.0)] * 4
                    for k in range(4):
                        joints[v][k] = items[k][0] if items[k][1] > 0 else 0
                        weights[v][k] = weights.dtype.type(items[k][1]) if weights.dtype == np.float32 else weights.dtype.type(round(items[k][1]))
                    changed += 1
    open(path, "wb").write(data)
    print("%s: %d of %d leg vertices were being pulled by the wrong leg; fixed" % (path, changed, total))

for p in sys.argv[1:]: fix(p)
