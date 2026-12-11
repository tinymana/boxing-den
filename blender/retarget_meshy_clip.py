"""Fits an animation made on Meshy's own skeleton (Hips, Spine02, Spine01, Spine, neck...)
to the game's boxer skeleton (Mixamo names), and saves it as a clip file the game loads.
Each bone copies how far the source bone has turned from its rest pose, measured in world
space, so the two skeletons' different bone axes do not matter.
usage: python retarget_meshy_clip.py <out.glb> <clip name>=<file.fbx>[:first-last][!] ...
       ! = keep the boxer on the spot (drop the clip's travel across the floor)"""
import bpy, sys
from mathutils import Vector, Matrix, Quaternion

REPO = "/home/claude/boxing-den"
P = "mixamorig:"
MAP = {"Hips": "Hips", "Spine02": "Spine", "Spine01": "Spine1", "Spine": "Spine2", "neck": "Neck", "Head": "Head",
       "LeftShoulder": "LeftShoulder", "LeftArm": "LeftArm", "LeftForeArm": "LeftForeArm", "LeftHand": "LeftHand",
       "RightShoulder": "RightShoulder", "RightArm": "RightArm", "RightForeArm": "RightForeArm", "RightHand": "RightHand",
       "LeftUpLeg": "LeftUpLeg", "LeftLeg": "LeftLeg", "LeftFoot": "LeftFoot", "LeftToeBase": "LeftToeBase",
       "RightUpLeg": "RightUpLeg", "RightLeg": "RightLeg", "RightFoot": "RightFoot", "RightToeBase": "RightToeBase"}
out = sys.argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=REPO + "/assets/models/boxer_white.glb")
tgt = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
tgt.animation_data_create()
for track in list(tgt.animation_data.nla_tracks): tgt.animation_data.nla_tracks.remove(track)
tgt.animation_data.action = None
order = sorted(MAP.items(), key=lambda kv: len(tgt.data.bones[P + kv[1]].parent_recursive))
made = []

CHILD = {"LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "RightShoulder": "RightArm", "RightArm": "RightForeArm",
         "RightForeArm": "RightHand", "LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase", "RightUpLeg": "RightLeg",
         "RightLeg": "RightFoot", "RightFoot": "RightToeBase", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head"}
BACK = {v: k for k, v in MAP.items()}

def direction(arm, mixamo_name, source):
    """Which way the limb really runs at rest: from this joint to the next one down."""
    child = CHILD.get(mixamo_name)
    if child is None: return None
    a = arm.data.bones[BACK[mixamo_name] if source else P + mixamo_name].head_local
    b = arm.data.bones[BACK[child] if source else P + child].head_local
    return (arm.matrix_world.to_3x3() @ (b - a)).normalized()

for spec in sys.argv[2:]:
    name, path = spec.split("=", 1)
    inplace = path.endswith("!"); path = path.rstrip("!")
    span = None
    if ":" in path.rsplit("/", 1)[-1]:
        path, rng = path.rsplit(":", 1); span = tuple(int(x) for x in rng.split("-"))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    new = set(bpy.data.objects) - before
    src = [o for o in new if o.type == 'ARMATURE'][0]
    act_src = src.animation_data.action
    f0, f1 = span if span else (int(act_src.frame_range[0]), int(act_src.frame_range[1]))
    # rest poses, world space
    src_rest = {s: (src.matrix_world @ src.data.bones[s].matrix_local).to_quaternion() for s in MAP}
    tgt_rest = {t: (tgt.matrix_world @ tgt.data.bones[P + t].matrix_local).to_quaternion() for t in MAP.values()}
    # if the two skeletons rest in different poses (arms at another angle), line them up bone by bone
    align = {}
    for s, t in MAP.items():
        a, b = direction(tgt, t, False), direction(src, t, True)
        align[s] = a.rotation_difference(b) if a is not None and a.angle(b) > 0.02 else Quaternion()
    for s, parent in (("LeftHand", "LeftForeArm"), ("RightHand", "RightForeArm"), ("LeftToeBase", "LeftFoot"), ("RightToeBase", "RightFoot"), ("Head", "neck")):
        align[s] = align[parent]        # end joints have no "next joint": take the limb's correction
    print("REST", name, "between the two rest poses: upper arm %.0f deg, forearm %.0f deg, thigh %.0f deg" % tuple(direction(tgt, t, False).angle(direction(src, t, True)) * 57.3 for t in ("LeftArm", "LeftForeArm", "LeftUpLeg")))
    scale = (tgt.matrix_world @ tgt.data.bones[P + "Hips"].head_local).z / (src.matrix_world @ src.data.bones["Hips"].head_local).z
    act = bpy.data.actions.new(name)
    tgt.animation_data.action = act
    start = None
    for frame in range(f0, f1 + 1):
        bpy.context.scene.frame_set(frame); bpy.context.view_layer.update()
        hips_world = src.matrix_world @ src.pose.bones["Hips"].head
        if start is None: start = hips_world.copy()
        want_hips = Vector(((0.0 if inplace else (hips_world.x - start.x) * scale), (0.0 if inplace else (hips_world.y - start.y) * scale), hips_world.z * scale))
        for s, t in order:
            sb = src.pose.bones[s]; tb = tgt.pose.bones[P + t]
            turned = (src.matrix_world @ sb.matrix).to_quaternion() @ src_rest[s].inverted()        # world-space turn from rest
            world = turned @ align[s] @ tgt_rest[t]
            m = world.to_matrix().to_4x4()
            m.translation = want_hips if t == "Hips" else (tgt.matrix_world @ tb.matrix).translation
            tb.matrix = tgt.matrix_world.inverted() @ m
            bpy.context.view_layer.update()
            tb.keyframe_insert("rotation_quaternion", frame=frame - f0)
            if t == "Hips": tb.keyframe_insert("location", frame=frame - f0)
    print("CLIP", name, "frames", f1 - f0 + 1, "scale %.3f" % scale, "in place" if inplace else "travels")
    act.use_fake_user = True
    made.append(act)
    tgt.animation_data.action = None
    for o in new: bpy.data.objects.remove(o, do_unlink=True)
for act in made:
    track = tgt.animation_data.nla_tracks.new(); track.name = act.name
    strip = track.strips.new(act.name, 0, act)
    if act.slots: strip.action_slot = act.slots[0]
for pb in tgt.pose.bones: pb.rotation_mode = 'QUATERNION'
bpy.context.scene.render.fps = 30
bpy.context.scene.frame_set(0)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS', export_yup=True, export_skins=True, export_morph=False, export_image_format='JPEG', export_force_sampling=True)
import os
print("EXPORTED", out, os.path.getsize(out))
