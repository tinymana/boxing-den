"""Put Meshy-rigged boxers on the game's Mixamo skeleton.
Each source model keeps its own mesh, skin weights and textures; the skeleton is
replaced by the Mixamo one (fitted to the model's joints) and the mesh is baked
to the Mixamo T-pose, so every body plays the same motion-capture clips.
usage: python build_boxers.py -- <id>=<source.glb> [clip:<name>=<mixamo.fbx> ...] ...
Output: assets/models/boxer_<id>.glb (no animations) + data/boxer_models.json.
Boxers share the clip library in boxer_a.glb. A body followed by clip: entries
(the referee) gets those Mixamo clips baked into its own file instead; names
ending in "!" are made in-place (walks)."""
import bpy, math, sys, os, json
from mathutils import Vector, Matrix

P = "mixamorig:"
REPO = "/home/claude/boxing-den"
FBX = "/home/claude/mixamo/Idle (1).fbx"
report = {}

def depth(b):
    n = 0
    while b.parent: b = b.parent; n += 1
    return n

def fcurves(act):
    return [fc for layer in act.layers for strip in layer.strips for cb in strip.channelbags for fc in cb.fcurves]

def add_clips(arm, clips):
    hips_rest = arm.data.bones[P+"Hips"].matrix_local.to_3x3()
    hips_z = arm.data.bones[P+"Hips"].head_local.z
    arm.animation_data_create()
    acts = []
    for name, path in clips:
        inplace = name.endswith("!"); name = name.rstrip("!")
        before = set(bpy.data.objects); acts_before = set(bpy.data.actions)
        bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False)
        objs = [o for o in bpy.data.objects if o not in before]
        src = [o for o in objs if o.type == 'ARMATURE'][0]
        ratio = hips_z / (src.matrix_world @ src.data.bones[P+"Hips"].head_local).z   # clip character's legs -> this body's
        act = [a for a in bpy.data.actions if a not in acts_before][0]
        act.name = name; act.use_fake_user = True
        for o in objs:
            if o.animation_data: o.animation_data_clear()
            bpy.data.objects.remove(o, do_unlink=True)
        loc = {}
        for cb in [cb for layer in act.layers for strip in layer.strips for cb in strip.channelbags]:
            for fc in list(cb.fcurves):
                is_hips = fc.data_path.startswith('pose.bones["%sHips"]' % P)
                if fc.data_path.endswith(".scale") or (fc.data_path.endswith(".location") and not is_hips):
                    cb.fcurves.remove(fc)      # would force the clip character's proportions onto this body
                elif fc.data_path.endswith(".location"):
                    for kp in fc.keyframe_points:
                        kp.co.y *= 0.01 * ratio; kp.handle_left.y *= 0.01 * ratio; kp.handle_right.y *= 0.01 * ratio
                    loc[fc.array_index] = fc
        n = len(loc[0].keyframe_points)
        first = hips_rest @ Vector([loc[i].keyframe_points[0].co.y for i in range(3)])
        last = hips_rest @ Vector([loc[i].keyframe_points[-1].co.y for i in range(3)])
        net = (last - first) if inplace else Vector()
        inv = hips_rest.inverted()
        for k in range(n):
            w = hips_rest @ Vector([loc[i].keyframe_points[k].co.y for i in range(3)])
            w.x -= first.x + net.x * k / (n - 1); w.y -= first.y + net.y * k / (n - 1)
            v = inv @ w
            for i in range(3):
                kp = loc[i].keyframe_points[k]; dy = v[i] - kp.co.y
                kp.co.y += dy; kp.handle_left.y += dy; kp.handle_right.y += dy
        print("CLIP", name, tuple(act.frame_range), "leg ratio", round(ratio, 3), "travel", tuple(round(x, 2) for x in (last - first)))
        acts.append(act)
    for act in acts:
        track = arm.animation_data.nla_tracks.new(); track.name = act.name
        strip = track.strips.new(act.name, int(act.frame_range[0]), act)
        strip.action_slot = act.slots[0]
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_set(0)

def auto_rig(mesh):
    """For an unrigged person standing in a T- or A-pose: estimates the joints from the
    shape of the body and paints skin weights by distance to each bone. Rough next to a
    hand-made rig, good enough for people seen across a ring."""
    import numpy as np
    V = np.array([tuple(mesh.matrix_world @ v.co) for v in mesh.data.vertices])
    V[:, 2] -= V[:, 2].min()
    H = V[:, 2].max()
    def mid_y(z0, z1, xmax=0.08):
        pick = V[(V[:, 2] > z0 * H) & (V[:, 2] < z1 * H) & (np.abs(V[:, 0]) < xmax * H)]
        return float(np.median(pick[:, 1])) if len(pick) else 0.0
    J = {}
    for name, z in (("Hips", 0.535), ("Spine", 0.585), ("Spine1", 0.645), ("Spine2", 0.71), ("Neck", 0.84), ("Head", 0.875)):
        J[name] = Vector((0.0, mid_y(z - 0.02, z + 0.02), z * H))
    torso = V[(np.abs(V[:, 2] - 0.66 * H) < 0.02 * H)]
    half = float(np.percentile(np.abs(torso[:, 0]), 90)) if len(torso) else 0.1 * H
    shoulder_x = min(max(half * 1.02, 0.075 * H), 0.115 * H)
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        far = V[V[:, 0] * sx > 0.92 * (V[:, 0] * sx).max()]
        tip = Vector(far.mean(axis=0))
        arm = Vector((sx * shoulder_x, J["Spine2"].y, 0.795 * H))
        J[side+"Shoulder"] = Vector((sx * 0.035 * H, J["Spine2"].y, 0.80 * H))
        J[side+"Arm"] = arm
        J[side+"ForeArm"] = arm + (tip - arm) * 0.42
        J[side+"Hand"] = arm + (tip - arm) * 0.80
        J[side+"HandEnd"] = tip
        def leg_x(z0, z1, lo, hi):
            pick = V[(V[:, 2] > z0 * H) & (V[:, 2] < z1 * H) & (V[:, 0] * sx > 0.005)]
            x = float(np.median(np.abs(pick[:, 0]))) if len(pick) else 0.05 * H
            y = float(np.median(pick[:, 1])) if len(pick) else 0.0
            return min(max(x, lo * H), hi * H), y
        kx, ky = leg_x(0.25, 0.30, 0.03, 0.08)
        ax, ay = leg_x(0.05, 0.10, 0.03, 0.09)
        foot = V[(V[:, 2] < 0.05 * H) & (V[:, 0] * sx > 0.005)]
        front = float(foot[:, 1].min()) if len(foot) else ay - 0.1 * H
        J[side+"UpLeg"] = Vector((sx * 0.05 * H, J["Hips"].y, 0.505 * H))
        J[side+"Leg"] = Vector((sx * kx, ky, 0.275 * H))
        J[side+"Foot"] = Vector((sx * ax, ay + 0.01 * H, 0.055 * H))
        J[side+"ToeBase"] = Vector((sx * ax, front + 0.035 * H, 0.012 * H))
    # bone segments for weighting
    segs = [("Hips", J["Hips"] - Vector((0, 0, 0.04 * H)), J["Spine"]), ("Spine", J["Spine"], J["Spine1"]), ("Spine1", J["Spine1"], J["Spine2"]),
            ("Spine2", J["Spine2"], J["Neck"] - Vector((0, 0, 0.03 * H))), ("Neck", J["Neck"], J["Head"]), ("Head", J["Head"], Vector((0, J["Head"].y, H)))]
    for side in ("Left", "Right"):
        segs += [(side+"Arm", J[side+"Arm"], J[side+"ForeArm"]), (side+"ForeArm", J[side+"ForeArm"], J[side+"Hand"]), (side+"Hand", J[side+"Hand"], J[side+"HandEnd"]),
                 (side+"UpLeg", J[side+"UpLeg"], J[side+"Leg"]), (side+"Leg", J[side+"Leg"], J[side+"Foot"]), (side+"Foot", J[side+"Foot"], J[side+"ToeBase"])]
    A = np.array([tuple(a) for _, a, _ in segs]); B = np.array([tuple(b) for _, _, b in segs])
    AB = B - A; L2 = (AB ** 2).sum(axis=1)
    t = np.clip(((V[:, None, :] - A[None]) * AB[None]).sum(axis=2) / L2[None], 0, 1)
    D = np.linalg.norm(V[:, None, :] - (A[None] + t[..., None] * AB[None]), axis=2)
    names = [n for n, _, _ in segs]
    is_arm = np.array([("Arm" in n or "Hand" in n) for n in names]); is_leg = np.array([("Leg" in n or "Foot" in n) for n in names])
    is_left = np.array([n.startswith("Left") for n in names]); is_right = np.array([n.startswith("Right") for n in names])
    big = 1e3
    # out along an arm: only that arm (and the upper chest where it joins)
    # A vertex is on an arm only if it is out past the shoulder AND close to the line of the
    # arm; a wide dress, a bust or long hair below the armpit stays with the body.
    arm_line = np.zeros(len(V))
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        a0, a1 = J[side+"Arm"], J[side+"HandEnd"]
        reach = max((a1.x - a0.x) * sx, 1e-4)
        along = np.clip((V[:, 0] * sx - a0.x * sx) / reach, 0.0, 1.0)
        line_z = a0.z + (a1.z - a0.z) * along
        arm_line = np.where(V[:, 0] * sx > 0, line_z, arm_line)
    arm_zone = (np.abs(V[:, 0]) > shoulder_x * 1.05) & (V[:, 2] > arm_line - 0.075 * H)
    upper = np.array([n in ("Spine2",) for n in names])
    D = np.where(arm_zone[:, None] & ~(is_arm | upper)[None], big, D)
    D = np.where(~arm_zone[:, None] & is_arm[None], big, D)
    D = np.where((V[:, 0] > 0)[:, None] & is_right[None], big, D)
    D = np.where((V[:, 0] < 0)[:, None] & is_left[None], big, D)
    D = np.where((V[:, 2] > 0.56 * H)[:, None] & is_leg[None], big, D)
    W = 1.0 / (D ** 2 + (0.012 * H) ** 2) ** 2
    W[D >= big] = 0.0
    order = np.argsort(-W, axis=1)[:, :3]
    groups = {n: mesh.vertex_groups.new(name=P + n) for n in names}
    for vi in range(len(V)):
        total = W[vi, order[vi]].sum()
        for bi in order[vi]:
            w = W[vi, bi] / total
            if w > 0.02: groups[names[bi]].add([vi], float(w), 'REPLACE')
    return J


def build(tag, path, clips, person=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    mesh = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    rigs = [o for o in bpy.data.objects if o.type == 'ARMATURE']
    src = rigs[0] if rigs else None
    J = {b.name.replace(P, ""): (src.matrix_world @ b.head_local) for b in src.data.bones} if src else None
    world = mesh.matrix_world.copy(); mesh.parent = None; mesh.matrix_world = world
    for m in list(mesh.modifiers): mesh.modifiers.remove(m)
    for o in list(bpy.data.objects):
        if o is not mesh: bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    bpy.context.view_layer.objects.active = mesh; mesh.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if J is None:
        J = auto_rig(mesh)
    # Meshy's extra face bone carries no motion of its own: fold it into the head.
    vg = mesh.vertex_groups
    if "headfront" in vg:
        hf, head = vg["headfront"].index, vg[P+"Head"]
        for v in mesh.data.vertices:
            for g in v.groups:
                if g.group == hf and g.weight > 0: head.add([v.index], g.weight, 'ADD')
        vg.remove(vg["headfront"])
    # glove centres, to know where each hand points
    for side in ("Left", "Right"):
        gi = vg[P+side+"Hand"].index
        pts = [v.co for v in mesh.data.vertices if any(g.group == gi and g.weight > 0.6 for g in v.groups)]
        c = sum(pts, Vector()) / len(pts)
        J[side+"HandEnd"] = J[side+"Hand"] + (c - J[side+"Hand"]).normalized() * 0.2
    top = max(v.co.z for v in mesh.data.vertices)

    # ---- Mixamo skeleton, T-pose rest, metres
    bpy.ops.import_scene.fbx(filepath=FBX, automatic_bone_orientation=False)
    arm = [o for o in bpy.context.scene.objects if o.type == 'ARMATURE'][0]
    for o in list(bpy.context.scene.objects):
        if o is not arm and o is not mesh: bpy.data.objects.remove(o, do_unlink=True)
    arm.name = "RIG_Boxer"; arm.data.name = "RIG_Boxer"
    arm.animation_data_clear()
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    rest = {b.name[len(P):]: b.head_local.copy() for b in arm.data.bones}
    d = lambda a, b: (rest[b] - rest[a]).normalized()
    L = lambda a, b: (J[b] - J[a]).length

    new = {}
    for b in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"):
        new[b] = Vector((0.0, J[b].y, J[b].z))
    new["HeadTop_End"] = Vector((0.0, J["Head"].y, top))
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        sym = lambda n: Vector(((abs(J["Left"+n].x) + abs(J["Right"+n].x)) * 0.5 * sx, (J["Left"+n].y + J["Right"+n].y) * 0.5, (J["Left"+n].z + J["Right"+n].z) * 0.5))
        avg = lambda a, b: (L("Left"+a, "Left"+b) + L("Right"+a, "Right"+b)) * 0.5
        new[side+"Shoulder"] = sym("Shoulder")
        new[side+"Arm"] = sym("Arm")
        new[side+"ForeArm"] = new[side+"Arm"] + d(side+"Arm", side+"ForeArm") * avg("Arm", "ForeArm")
        new[side+"Hand"] = new[side+"ForeArm"] + d(side+"ForeArm", side+"Hand") * avg("ForeArm", "Hand")
        new[side+"UpLeg"] = sym("UpLeg")
        new[side+"Leg"] = new[side+"UpLeg"] + d(side+"UpLeg", side+"Leg") * avg("UpLeg", "Leg")
        new[side+"Foot"] = new[side+"Leg"] + d(side+"Leg", side+"Foot") * avg("Leg", "Foot")
        k = avg("Foot", "ToeBase") / (rest[side+"ToeBase"] - rest[side+"Foot"]).length
        new[side+"ToeBase"] = new[side+"Foot"] + (rest[side+"ToeBase"] - rest[side+"Foot"]) * k
        new[side+"Toe_End"] = new[side+"ToeBase"] + (rest[side+"Toe_End"] - rest[side+"ToeBase"]) * k
    for b in arm.data.bones:
        n = b.name[len(P):]
        if n in new: continue
        for side in ("Left", "Right"):
            if n.startswith(side+"Hand"):
                new[n] = new[side+"Hand"] + (rest[n] - rest[side+"Hand"])
    assert not [b.name for b in arm.data.bones if b.name[len(P):] not in new]

    bpy.ops.object.mode_set(mode='EDIT')
    for eb in arm.data.edit_bones: eb.use_connect = False
    for eb in arm.data.edit_bones:
        delta = new[eb.name[len(P):]] - eb.head
        eb.head += delta; eb.tail += delta
    bpy.ops.object.mode_set(mode='OBJECT')
    for b in arm.data.bones:
        n = b.name[len(P):]
        if ("Hand" in n and n not in ("LeftHand", "RightHand")) or n.endswith("_End"):
            b.use_deform = False

    # ---- a copy posed to where the model's joints really are becomes the skinning skeleton
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.object.duplicate()
    fit = bpy.context.view_layer.objects.active

    def aim(bone, toward_bone, target):
        bpy.context.view_layer.update()
        pb = fit.pose.bones[P+bone]
        M = fit.matrix_world @ pb.matrix
        head = M.translation.copy()
        tip = (fit.matrix_world @ fit.pose.bones[P+toward_bone].matrix).translation
        R = (tip - head).normalized().rotation_difference((target - head).normalized()).to_matrix().to_4x4()
        pb.matrix = fit.matrix_world.inverted() @ (Matrix.Translation(head) @ R @ Matrix.Translation(-head) @ M)
        bpy.context.view_layer.update()

    for side in ("Left", "Right"):
        for bone, toward, key in ((side+"Arm", side+"ForeArm", "ForeArm"), (side+"ForeArm", side+"Hand", "Hand"), (side+"Hand", side+"HandMiddle1", "HandEnd"),
                                  (side+"UpLeg", side+"Leg", "Leg"), (side+"Leg", side+"Foot", "Foot"), (side+"Foot", side+"ToeBase", "ToeBase")):
            aim(bone, toward, J[side+key])
    bpy.ops.object.select_all(action='DESELECT'); fit.select_set(True); bpy.context.view_layer.objects.active = fit
    bpy.ops.object.mode_set(mode='POSE'); bpy.ops.pose.select_all(action='SELECT'); bpy.ops.pose.armature_apply(selected=False); bpy.ops.object.mode_set(mode='OBJECT')

    mod = mesh.modifiers.new("Fit", 'ARMATURE'); mod.object = fit
    unweighted = sum(1 for v in mesh.data.vertices if not any(g.weight > 0.001 for g in v.groups))
    bpy.context.view_layer.update()
    for b in sorted(arm.data.bones, key=depth):
        fit.pose.bones[b.name].matrix = b.matrix_local.copy()
        bpy.context.view_layer.update()
    worst = max((fit.pose.bones[b.name].matrix.translation - b.head_local).length for b in arm.data.bones)
    bpy.ops.object.select_all(action='DESELECT'); mesh.select_set(True); bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.modifier_apply(modifier="Fit")
    bpy.data.objects.remove(fit, do_unlink=True)
    # stand the baked mesh on the floor
    zmin = min(v.co.z for v in mesh.data.vertices)
    mod = mesh.modifiers.new("Armature", 'ARMATURE'); mod.object = arm
    mesh.parent = arm
    mesh.name = "SK_Boxer"; mesh.data.name = "SK_Boxer_" + tag

    # ---- swelling shape keys around each eye
    top = max(v.co.z for v in mesh.data.vertices)
    s = (top - zmin) / 1.9
    mesh.shape_key_add(name="Basis")
    eyes = {}
    for name, sx in (("swell_L", 1.0), ("swell_R", -1.0)):
        cz = top - 0.132 * s; cx = 0.042 * s * sx
        near = [v.co.y for v in mesh.data.vertices if abs(v.co.x - cx) < 0.03 * s and abs(v.co.z - cz) < 0.03 * s]
        c = Vector((cx, min(near), cz)); eyes[name] = tuple(round(x, 4) for x in c)
        key = mesh.shape_key_add(name=name, from_mix=False)
        for v in mesh.data.vertices:
            co = v.co
            dist = (Vector((co.x, co.y * 0.6, co.z)) - Vector((c.x, c.y * 0.6, c.z))).length
            if dist < 0.06 * s and co.y < c.y + 0.07 * s:
                w = math.exp(-(dist / (0.028 * s)) ** 2)
                off = v.normal * 0.017 * s * w
                off.z += (c.z - co.z) * 0.55 * w
                key.data[v.index].co = co + off

    # ---- more swelling shapes: each cheekbone, the nose, the mouth. Geometry, not paint.
    face = {}
    eye_z = top - 0.132 * s
    for name, cx, dz, push, radius in (("swell_cheek_L", 0.05, -0.05, 0.013, 0.026), ("swell_cheek_R", -0.05, -0.05, 0.013, 0.026),
                                       ("swell_nose", 0.0, -0.038, 0.008, 0.02), ("swell_lip", 0.0, -0.085, 0.011, 0.024)):
        cx *= s; cz = eye_z + dz * s
        near = [v.co.y for v in mesh.data.vertices if abs(v.co.x - cx) < 0.025 * s and abs(v.co.z - cz) < 0.025 * s and v.co.y < 0]
        if not near: continue
        c = Vector((cx, min(near), cz)); face[name] = tuple(round(x, 4) for x in c)
        key = mesh.shape_key_add(name=name, from_mix=False)
        for v in mesh.data.vertices:
            co = v.co
            dist = (Vector((co.x, co.y * 0.6, co.z)) - Vector((c.x, c.y * 0.6, c.z))).length
            if dist < radius * 2.2 * s and co.y < c.y + 0.06 * s:
                key.data[v.index].co = co + v.normal * push * s * math.exp(-(dist / (radius * s)) ** 2)

    for im in bpy.data.images:
        if im.size[0] > 1024: im.scale(1024, 1024)
    out = "%s/assets/models/%s.glb" % (REPO, ("people/" + tag) if person else (tag if clips else "boxer_" + tag))
    if clips: add_clips(arm, clips)
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); mesh.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_skins=True, export_morph=True, export_try_sparse_sk=False,
        export_animations=bool(clips), export_animation_mode='NLA_TRACKS', export_force_sampling=True, export_frame_step=1, export_optimize_animation_size=True,
        export_def_bones=False, export_image_format='JPEG', export_apply=False)
    info = people if person else ({} if clips else report)
    info[tag] = {"path": "res://assets/models/%s.glb" % (("people/" + tag) if person else ("boxer_" + tag)), "height": round(top - zmin, 3), "floor": round(zmin, 4),
                   "hips_height": round(new["Hips"].z, 3), "reach": round(abs(new["LeftHand"].x), 3), "eyes": eyes, "face": face, "tris": len(mesh.data.polygons)}
    print("BUILT", tag, info[tag], "unweighted", unweighted, "T error", round(worst, 5), "bytes", os.path.getsize(out))

jobs = []
people = {}
for spec in sys.argv[sys.argv.index("--") + 1:]:
    key, path = spec.split("=", 1)
    if key.startswith("clip:"): jobs[-1][2].append((key[5:], path))
    else: jobs.append((key, path, []))
for tag, path, clips in jobs:
    # "person:<id>=<file>" is an unrigged T- or A-pose person: rig it automatically.
    if tag.startswith("person:"): build(tag[7:], path, clips, True)
    else: build(tag, path, clips)
if people:
    target = REPO + "/data/people_models.json"
    known = json.load(open(target)) if os.path.exists(target) else {}
    known.update(people)
    json.dump(known, open(target, "w"), indent=1)
if report:
    # keep fields other tools added (kit masks) for bodies that are not being rebuilt
    target = REPO + "/data/boxer_models.json"
    known = json.load(open(target)) if os.path.exists(target) else {}
    for key, value in report.items():
        known.setdefault(key, {}).update(value)
    json.dump(known, open(target, "w"), indent=1)
