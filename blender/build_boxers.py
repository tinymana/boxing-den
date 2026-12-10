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

def build(tag, path, clips):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    src = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    mesh = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    J = {b.name.replace(P, ""): (src.matrix_world @ b.head_local) for b in src.data.bones}
    world = mesh.matrix_world.copy(); mesh.parent = None; mesh.matrix_world = world
    for m in list(mesh.modifiers): mesh.modifiers.remove(m)
    for o in list(bpy.data.objects):
        if o is not mesh: bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    bpy.context.view_layer.objects.active = mesh; mesh.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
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
        key = mesh.shape_key_add(name=name)
        for v in mesh.data.vertices:
            co = v.co
            dist = (Vector((co.x, co.y * 0.6, co.z)) - Vector((c.x, c.y * 0.6, c.z))).length
            if dist < 0.06 * s and co.y < c.y + 0.07 * s:
                w = math.exp(-(dist / (0.028 * s)) ** 2)
                off = v.normal * 0.017 * s * w
                off.z += (c.z - co.z) * 0.55 * w
                key.data[v.index].co = co + off

    for im in bpy.data.images:
        if im.size[0] > 1024: im.scale(1024, 1024)
    out = "%s/assets/models/%s.glb" % (REPO, tag if clips else "boxer_" + tag)
    if clips: add_clips(arm, clips)
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); mesh.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_skins=True, export_morph=True,
        export_animations=bool(clips), export_animation_mode='NLA_TRACKS', export_force_sampling=True, export_frame_step=1, export_optimize_animation_size=True,
        export_def_bones=False, export_image_format='JPEG', export_apply=False)
    info = {} if clips else report
    info[tag] = {"path": "res://assets/models/boxer_%s.glb" % tag, "height": round(top - zmin, 3), "floor": round(zmin, 4),
                   "hips_height": round(new["Hips"].z, 3), "reach": round(abs(new["LeftHand"].x), 3), "eyes": eyes, "tris": len(mesh.data.polygons)}
    print("BUILT", tag, info[tag], "unweighted", unweighted, "T error", round(worst, 5), "bytes", os.path.getsize(out))

jobs = []
for spec in sys.argv[sys.argv.index("--") + 1:]:
    key, path = spec.split("=", 1)
    if key.startswith("clip:"): jobs[-1][2].append((key[5:], path))
    else: jobs.append((key, path, []))
for tag, path, clips in jobs:
    build(tag, path, clips)
if report:
    json.dump(report, open(REPO + "/data/boxer_models.json", "w"), indent=1)
