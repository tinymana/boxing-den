"""Fit the Mixamo skeleton to the Meshy boxer, skin it, and bake the mesh to the Mixamo T-pose.
Output: /home/claude/bwork/boxer_mixamo.blend"""
import bpy, math, sys
from mathutils import Vector, Matrix

SRC_BLEND = "/home/claude/boxing-den/blender/work/boxer_a_rig.blend"
P = "mixamorig:"

# ---- start clean
for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)

# ---- boxer mesh (decimated), world coords, feet at z=0
with bpy.data.libraries.load(SRC_BLEND) as (src, dst):
    dst.objects = [n for n in src.objects if n == "SK_Boxer_A"]
mesh = dst.objects[0]
bpy.context.scene.collection.objects.link(mesh)
bpy.context.view_layer.update()
world = mesh.matrix_world.copy()
mesh.parent = None
mesh.matrix_world = world
for m in list(mesh.modifiers): mesh.modifiers.remove(m)
# Reuse the weights already painted for the first rig: same joints, different bone names.
RENAME = {"Hips": "Hips", "Spine": "Spine", "Chest": "Spine2", "Neck": "Neck", "Head": "Head"}
for a, b in (("L", "Left"), ("R", "Right")):
    RENAME.update({"Shoulder_"+a: b+"Shoulder", "UpperArm_"+a: b+"Arm", "LowerArm_"+a: b+"ForeArm", "Hand_"+a: b+"Hand",
                   "UpperLeg_"+a: b+"UpLeg", "LowerLeg_"+a: b+"Leg", "Foot_"+a: b+"Foot"})
for g in mesh.vertex_groups:
    g.name = "mixamorig:" + RENAME[g.name]
if mesh.data.shape_keys:
    mesh.shape_key_clear()
bpy.ops.object.select_all(action='DESELECT'); mesh.select_set(True); bpy.context.view_layer.objects.active = mesh
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
zmin = min(v.co.z for v in mesh.data.vertices)
print("mesh zmin", zmin, "zmax", max(v.co.z for v in mesh.data.vertices))

# ---- Mixamo skeleton (T-pose rest)
bpy.ops.import_scene.fbx(filepath="/home/claude/mixamo/Idle (1).fbx", automatic_bone_orientation=False)
arm = [o for o in bpy.context.scene.objects if o.type == 'ARMATURE'][0]
arm.name = "RIG_Boxer"; arm.data.name = "RIG_Boxer"
arm.animation_data_clear()
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
# The import leaves the first animation frame on the bones; clear it so rest really is the T-pose.
for pb in arm.pose.bones:
    pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)   # bones now in metres
rest = {b.name: b.head_local.copy() for b in arm.data.bones}
print("mixamo hips", rest[P+"Hips"], "head", rest[P+"Head"], "L arm", rest[P+"LeftArm"], "L forearm", rest[P+"LeftForeArm"], "L upleg", rest[P+"LeftUpLeg"], "L foot", rest[P+"LeftFoot"])

def d(a, b):  # rest direction a -> b
    return (rest[P+b] - rest[P+a]).normalized()

new = {}
new["Hips"] = Vector((0.0, 0.02, 1.05))
torso_scale = (1.61 - 1.05) / (rest[P+"Neck"].z - rest[P+"Hips"].z)
for b in ("Spine", "Spine1", "Spine2", "Neck"):
    off = (rest[P+b] - rest[P+"Hips"]) * torso_scale
    new[b] = new["Hips"] + Vector((0.0, off.y, off.z))
new["Neck"] = Vector((0.0, 0.04, 1.61))
new["Head"] = Vector((0.0, 0.01, 1.71))
new["HeadTop_End"] = Vector((0.0, 0.0, 1.90))
MODEL = {}   # where the model's joints really are (A-pose), used to pose the skeleton for skinning
for side, sx in (("Left", 1.0), ("Right", -1.0)):
    new[side+"Shoulder"] = new["Spine2"] + (rest[P+side+"Shoulder"] - rest[P+"Spine2"]) * torso_scale
    new[side+"Arm"] = Vector((0.264 * sx, 0.075, 1.55))
    new[side+"ForeArm"] = new[side+"Arm"] + d(side+"Arm", side+"ForeArm") * 0.282
    new[side+"Hand"] = new[side+"ForeArm"] + d(side+"ForeArm", side+"Hand") * 0.19
    new[side+"UpLeg"] = Vector((0.10 * sx, 0.02, 1.04))
    new[side+"Leg"] = new[side+"UpLeg"] + d(side+"UpLeg", side+"Leg") * 0.438
    new[side+"Foot"] = new[side+"Leg"] + d(side+"Leg", side+"Foot") * 0.434
    new[side+"ToeBase"] = new[side+"Foot"] + (rest[P+side+"ToeBase"] - rest[P+side+"Foot"]) * 1.25
    new[side+"Toe_End"] = new[side+"ToeBase"] + (rest[P+side+"Toe_End"] - rest[P+side+"ToeBase"]) * 1.25
    MODEL[side+"ForeArm"] = Vector((0.384 * sx, 0.06, 1.295))
    MODEL[side+"Hand"] = Vector((0.459 * sx, 0.0, 1.13))
    MODEL[side+"HandEnd"] = Vector((0.555 * sx, -0.06, 0.98))
    MODEL[side+"Leg"] = Vector((0.15 * sx, 0.04, 0.605))
    MODEL[side+"Foot"] = Vector((0.255 * sx, 0.075, 0.185))
    MODEL[side+"ToeBase"] = Vector((0.275 * sx, -0.09, 0.05))

# fingers follow the hand
for b in arm.data.bones:
    n = b.name[len(P):]
    if n in new: continue
    for side in ("Left", "Right"):
        if n.startswith(side+"Hand"):
            new[n] = new[side+"Hand"] + (rest[b.name] - rest[P+side+"Hand"]) * 1.2
missing = [b.name for b in arm.data.bones if b.name[len(P):] not in new]
print("unplaced bones:", missing)

bpy.ops.object.mode_set(mode='EDIT')
for eb in arm.data.edit_bones: eb.use_connect = False
for eb in arm.data.edit_bones:
    n = eb.name[len(P):]
    if n in new:
        delta = new[n] - eb.head
        eb.head += delta; eb.tail += delta
bpy.ops.object.mode_set(mode='OBJECT')
# gloves: fingers, head end and toe ends carry no skin
for b in arm.data.bones:
    n = b.name[len(P):]
    if ("Hand" in n and n not in ("LeftHand", "RightHand")) or n.endswith("_End"):
        b.use_deform = False

# ---- copy of the skeleton, posed to the model's A-pose, becomes the skinning skeleton
bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active = arm
bpy.ops.object.duplicate()
fit = bpy.context.view_layer.objects.active
fit.name = "FIT"

def aim(obj, bone, toward_bone, target):
    bpy.context.view_layer.update()
    pb = obj.pose.bones[P+bone]
    M = obj.matrix_world @ pb.matrix
    head = M.translation.copy()
    tip = (obj.matrix_world @ obj.pose.bones[P+toward_bone].matrix).translation
    cur = (tip - head).normalized(); want = (target - head).normalized()
    R = cur.rotation_difference(want).to_matrix().to_4x4()
    pb.matrix = obj.matrix_world.inverted() @ (Matrix.Translation(head) @ R @ Matrix.Translation(-head) @ M)
    bpy.context.view_layer.update()

CHAIN = []
for side in ("Left", "Right"):
    CHAIN += [(side+"Arm", side+"ForeArm", "ForeArm"), (side+"ForeArm", side+"Hand", "Hand"), (side+"Hand", side+"HandMiddle1", "HandEnd"),
              (side+"UpLeg", side+"Leg", "Leg"), (side+"Leg", side+"Foot", "Foot"), (side+"Foot", side+"ToeBase", "ToeBase")]
for bone, toward, key in CHAIN:
    side = "Left" if bone.startswith("Left") else "Right"
    aim(fit, bone, toward, MODEL[side+key])
bpy.ops.object.select_all(action='DESELECT'); fit.select_set(True); bpy.context.view_layer.objects.active = fit
bpy.ops.object.mode_set(mode='POSE'); bpy.ops.pose.select_all(action='SELECT'); bpy.ops.pose.armature_apply(selected=False); bpy.ops.object.mode_set(mode='OBJECT')

# ---- skin to the A-pose skeleton
fit_mod = mesh.modifiers.new("Fit", 'ARMATURE'); fit_mod.object = fit
weighted = sum(1 for v in mesh.data.vertices if any(g.weight > 0.001 for g in v.groups))
print("weighted", weighted, "of", len(mesh.data.vertices), "groups", len(mesh.vertex_groups))

# ---- pose the skinning skeleton back to the T-pose and bake the mesh there
# Put every bone of the skinning skeleton exactly where the T-pose skeleton rests.
bpy.context.view_layer.update()
def depth(b):
    n = 0
    while b.parent: b = b.parent; n += 1
    return n
for b in sorted(arm.data.bones, key=depth):
    fit.pose.bones[b.name].matrix = b.matrix_local.copy()
    bpy.context.view_layer.update()
worst = max((fit.pose.bones[b.name].matrix.translation - b.head_local).length for b in arm.data.bones)
print("pose-to-T worst joint error", worst)
for n in ("Hips", "Spine2", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftUpLeg"):
    pb = fit.pose.bones[P+n]
    print("DBG", n, "scale", tuple(round(x, 3) for x in pb.scale), "loc", tuple(round(x, 3) for x in pb.location), "det", round(pb.matrix.to_3x3().determinant(), 3), "restdet", round(arm.data.bones[P+n].matrix_local.to_3x3().determinant(), 3), "fit obj scale", tuple(fit.scale), "mesh mw", tuple(round(x,3) for x in mesh.matrix_world.to_scale()))
bpy.ops.object.select_all(action='DESELECT'); mesh.select_set(True); bpy.context.view_layer.objects.active = mesh
for m in mesh.modifiers:
    if m.type == 'ARMATURE':
        bpy.ops.object.modifier_apply(modifier=m.name)
world = mesh.matrix_world.copy(); mesh.parent = None; mesh.matrix_world = world
bpy.data.objects.remove(fit, do_unlink=True)
mod = mesh.modifiers.new("Armature", 'ARMATURE'); mod.object = arm
mesh.parent = arm
mesh.name = "SK_Boxer_A"

# ---- swelling shape keys (face is unchanged by the T-pose bake)
mesh.shape_key_add(name="Basis")
def swell(name, sx):
    k = mesh.shape_key_add(name=name)
    c = Vector((0.042 * sx, -0.105, 1.768))
    for v in mesh.data.vertices:
        co = v.co
        dist = (Vector((co.x, co.y * 0.6, co.z)) - Vector((c.x, c.y * 0.6, c.z))).length
        if dist < 0.06 and co.y < -0.03:
            w = math.exp(-(dist / 0.028) ** 2)
            off = v.normal * 0.017 * w
            off.z += (c.z - co.z) * 0.55 * w
            k.data[v.index].co = co + off
swell("swell_L", 1.0); swell("swell_R", -1.0)
ext = [(min(v.co[i] for v in mesh.data.vertices), max(v.co[i] for v in mesh.data.vertices)) for i in range(3)]
print("T-pose mesh extents", ext, "glove height", max(mesh.data.vertices, key=lambda v: v.co.x).co.z)
bpy.ops.wm.save_as_mainfile(filepath="/home/claude/bwork/boxer_mixamo.blend")
print("SAVED")
