"""Low-poly spectators for the arena crowd, built in Blender.
Two quiet seated poses, plus pairs of poses lifted from motion-capture clips (sitting clap,
sitting cheer, standing cheer, fist pump, clap, rally): the two extremes of each movement,
which the game flips between so the crowd claps and cheers.
usage: python build_crowd.py <folder with the crowd .fbx clips> Each is one small mesh;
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

def person(name, lean, left_hand, right_hand, standing=False):
    """Seated, facing -Y (Blender front). Hands are given as (x, y, z) wrist positions."""
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    hip = Vector((0, 0.05, 0.93)) if standing else Vector((0, 0, 0.47))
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
        thigh_end = Vector((0.11 * sx, 0.03, 0.5)) if standing else Vector((0.11 * sx, -0.42, 0.50))
        limb(bm, uv, hip + Vector((0.10 * sx, -0.02, 0)), thigh_end, 0.085, 0.07, LEGS)
        limb(bm, uv, thigh_end, Vector((0.11 * sx, 0.05 if standing else -0.44, 0.06)), 0.062, 0.05, LEGS)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    for poly in mesh.polygons: poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(obj)
    print("PERSON", name, len(mesh.polygons), "tris")
    return obj

import sys, os
CLIPS = sys.argv[1] if len(sys.argv) > 1 else "/mnt/user-data/uploads"
P = "mixamorig:"

def find(folder, name):
    for f in sorted(os.listdir(folder)):
        if f.endswith(name + ".fbx"): return os.path.join(folder, f)

def extremes(path, measure):
    """Import a clip, return the pose (lean, left hand, right hand, standing) at the two
    frames where `measure` (hands apart, or hands high) is smallest and largest."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    arm = [o for o in set(bpy.data.objects) - before if o.type == 'ARMATURE'][0]
    act = arm.animation_data.action
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    def at(bone): return arm.matrix_world @ arm.pose.bones[P + bone].head
    rest = {b: arm.matrix_world @ arm.data.bones[P + b].head_local for b in ("Hips", "Spine2", "LeftArm", "LeftForeArm", "LeftHand", "LeftFoot")}
    torso = (rest["Spine2"] - rest["Hips"]).length
    reach = (rest["LeftForeArm"] - rest["LeftArm"]).length + (rest["LeftHand"] - rest["LeftForeArm"]).length
    stand_height = rest["Hips"].z - rest["LeftFoot"].z
    frames = []
    for f in range(f0, f1 + 1, 2):
        bpy.context.scene.frame_set(f); bpy.context.view_layer.update()
        H, C, L, R = at("Hips"), at("Spine2"), at("LeftHand"), at("RightHand")
        value = (L - R).length if measure == "apart" else (L.z + R.z) / 2 - C.z
        standing = (H.z - (arm.matrix_world @ arm.pose.bones[P + "LeftFoot"].head).z) > 0.75 * stand_height
        k = 0.57 / reach
        frames.append((value, -(C.y - H.y) / torso * 0.5, tuple((L - C) * k), tuple((R - C) * k), standing))
    for o in set(bpy.data.objects) - before: bpy.data.objects.remove(o, do_unlink=True)
    frames.sort(key=lambda fr: fr[0])
    return frames[0], frames[-1]

def from_pose(name, pose):
    value, lean, left, right, standing = pose
    hip = Vector((0, 0.05, 0.93)) if standing else Vector((0, 0, 0.47))
    chest = hip + Vector((0, -lean, 0.50))
    return person(name, lean, tuple(chest + Vector(left)), tuple(chest + Vector(right)), standing)

people = [
    person("crowd_0_watching", 0.03, (0.14, -0.36, 0.60), (-0.14, -0.36, 0.60)),
    person("crowd_1_leaning", 0.16, (0.10, -0.50, 0.70), (-0.10, -0.50, 0.70)),
]
# name, clip file, what to measure. Mesh order matters: the game takes them as (calm, calm, then A/B pairs).
for n, (name, clip, measure) in enumerate((("sitclap", "Sitting_Clap", "apart"), ("sitcheer", "Cheering_While_Sitting_2", "high"), ("sitcheer2", "Cheering_While_Sitting_4", "high"),
                                           ("standcheer", "Standing_Cheering", "high"), ("fistpump", "Fist_Pump_1", "high"), ("clap", "Clapping_1", "apart"), ("rally", "Rallying_1", "high"))):
    path = find(CLIPS, clip)
    if path is None: print("MISSING", clip); continue
    low, high = extremes(path, measure)
    print("CLIP", name, "standing" if low[4] else "seated", "measure %.2f .. %.2f" % (low[0], high[0]))
    people.append(from_pose("crowd_%d_%s_a" % (2 + n * 2, name), low))
    people.append(from_pose("crowd_%d_%s_b" % (3 + n * 2, name), high))
for n, obj in enumerate(people): obj.location.x = n * 0.8
for o in people: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_yup=True, export_apply=True, export_materials='NONE')
import os; print("EXPORTED", os.path.getsize(OUT))
