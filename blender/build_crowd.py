"""Low-poly spectators for the arena crowd, built in Blender.
Four seated poses (watching, leaning in, fist up, both arms up). Each is one small mesh;
the game draws thousands of them in batches. UV.x marks the part so the game's crowd shader
can colour it per person: 0.1 = clothes, 0.5 = skin, 0.9 = hair, 0.3 = trousers.
Output: assets/models/crowd.glb"""
import bpy, bmesh, math
from mathutils import Vector, Matrix

OUT = "/home/claude/boxing-den/assets/models/crowd.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
CLOTH, LEGS, SKIN, HAIR = 0.1, 0.3, 0.5, 0.9

def finish(bm, uv_layer, start, part):
    for f in bm.faces[start:]:
        for loop in f.loops: loop[uv_layer].uv = (part, 0.5)

def limb(bm, uv, a, b, r0, r1, part, sides=5):
    """Tapered tube from a to b."""
    start = len(bm.faces)
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    side = axis.cross(Vector((0, 0, 1)))
    if side.length < 0.01: side = axis.cross(Vector((1, 0, 0)))
    side.normalize(); up = axis.cross(side)
    rings = []
    for p, r in ((a, r0), (b, r1)):
        rings.append([bm.verts.new(p + (side * math.cos(t) + up * math.sin(t)) * r) for t in [math.tau * i / sides for i in range(sides)]])
    bm.faces.ensure_lookup_table()
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    bm.faces.new(rings[1]); bm.faces.new(list(reversed(rings[0])))
    bm.faces.ensure_lookup_table(); finish(bm, uv, start, part)

def block(bm, uv, centre, size, part, top_scale=(1, 1)):
    """Box, optionally tapered toward the top (z)."""
    start = len(bm.faces)
    c = Vector(centre); sx, sy, sz = (s / 2 for s in size)
    v = []
    for z, (tx, ty) in ((-sz, (1, 1)), (sz, top_scale)):
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append(bm.verts.new(c + Vector((x * sx * tx, y * sy * ty, z))))
    for q in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)):
        bm.faces.new([v[i] for i in q])
    bm.faces.ensure_lookup_table(); finish(bm, uv, start, part)

def ball(bm, uv, centre, radius, part, squash=(1, 1, 1)):
    start = len(bm.faces)
    made = bmesh.ops.create_uvsphere(bm, u_segments=7, v_segments=5, radius=radius)
    for vert in made["verts"]:
        vert.co = Vector(centre) + Vector((vert.co.x * squash[0], vert.co.y * squash[1], vert.co.z * squash[2]))
    bm.faces.ensure_lookup_table(); finish(bm, uv, start, part)

def person(name, lean, left_hand, right_hand):
    """Seated, facing -Y (Blender front). Hands are given as (x, y, z) wrist positions."""
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    hip = Vector((0, 0, 0.47))
    chest = hip + Vector((0, -lean, 0.50))
    block(bm, uv, (hip + chest) / 2 + Vector((0, 0, 0.02)), (0.40, 0.24, 0.56), CLOTH, top_scale=(1.12, 0.95))
    limb(bm, uv, chest + Vector((0, 0, 0.02)), chest + Vector((0, -0.01, 0.10)), 0.05, 0.045, SKIN)       # neck
    head = chest + Vector((0, -0.02, 0.20))
    ball(bm, uv, head, 0.105, SKIN, squash=(0.92, 1.0, 1.12))
    ball(bm, uv, head + Vector((0, 0.022, 0.035)), 0.108, HAIR, squash=(0.95, 0.98, 1.0))                # hair cap
    for sx, hand in ((1, left_hand), (-1, right_hand)):
        shoulder = chest + Vector((0.225 * sx, 0, -0.03))
        hand = Vector(hand)
        mid = (shoulder + hand) / 2
        bend = Vector((0.06 * sx, 0.07, -0.10)) if hand.z < shoulder.z else Vector((0.10 * sx, 0.02, -0.02))
        elbow = mid + bend
        limb(bm, uv, shoulder, elbow, 0.058, 0.048, CLOTH)
        limb(bm, uv, elbow, hand, 0.045, 0.036, SKIN)
        ball(bm, uv, hand, 0.048, SKIN)
        thigh_end = Vector((0.11 * sx, -0.42, 0.50))
        limb(bm, uv, hip + Vector((0.10 * sx, -0.02, 0)), thigh_end, 0.085, 0.07, LEGS)
        limb(bm, uv, thigh_end, Vector((0.11 * sx, -0.44, 0.06)), 0.062, 0.05, LEGS)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    for poly in mesh.polygons: poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(obj)
    print("PERSON", name, len(mesh.polygons), "tris")
    return obj

people = [
    person("crowd_watching", 0.03, (0.14, -0.36, 0.60), (-0.14, -0.36, 0.60)),
    person("crowd_leaning", 0.16, (0.10, -0.50, 0.70), (-0.10, -0.50, 0.70)),
    person("crowd_fist", 0.02, (0.15, -0.36, 0.60), (-0.34, -0.12, 1.42)),
    person("crowd_cheering", -0.02, (0.36, -0.08, 1.45), (-0.36, -0.08, 1.45)),
]
for n, obj in enumerate(people): obj.location.x = n * 0.8
for o in people: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_yup=True, export_apply=True, export_materials='NONE')
import os; print("EXPORTED", os.path.getsize(OUT))
