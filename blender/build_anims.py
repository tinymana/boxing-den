"""Put every Mixamo clip on the fitted boxer rig, make moving clips in-place, and export one GLB."""
import bpy, glob, os, re, json, math
from mathutils import Vector, Matrix
P = "mixamorig:"
bpy.ops.wm.open_mainfile(filepath="/home/claude/bwork/boxer_mixamo.blend")
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]; arm.name = "RIG_Boxer"; mesh = bpy.data.objects["SK_Boxer_A"]
sc = bpy.context.scene; sc.render.fps = 30

def fcurves(act):
    out = []
    for layer in act.layers:
        for strip in layer.strips:
            for cb in strip.channelbags:
                out += list(cb.fcurves)
    return out

hips_rest = arm.data.bones[P+"Hips"].matrix_local.to_3x3()
meta = {}
actions = []
for path in sorted(glob.glob("/home/claude/mixamo/*.fbx")):
    name = re.sub(r"[^a-z0-9]+", "_", os.path.basename(path)[:-4].lower()).strip("_")
    before = set(bpy.data.objects); acts_before = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False)
    new_objs = [o for o in bpy.data.objects if o not in before]
    act = [a for a in bpy.data.actions if a not in acts_before][0]
    act.name = name; act.use_fake_user = True
    for o in new_objs:
        if o.animation_data: o.animation_data_clear()
        bpy.data.objects.remove(o, do_unlink=True)
    # locations were authored in centimetres on a 0.01-scaled armature
    loc = {}
    for fc in fcurves(act):
        if fc.data_path.endswith(".location"):
            for kp in fc.keyframe_points:
                kp.co.y *= 0.01; kp.handle_left.y *= 0.01; kp.handle_right.y *= 0.01
            if fc.data_path == 'pose.bones["%sHips"].location' % P:
                loc[fc.array_index] = fc
    # in-place: remove the net horizontal travel of the hips, keep the bounce
    net = Vector((0, 0, 0))
    if len(loc) == 3:
        n = len(loc[0].keyframe_points)
        if all(len(loc[i].keyframe_points) == n for i in range(3)) and n > 1:
            first = hips_rest @ Vector([loc[i].keyframe_points[0].co.y for i in range(3)])
            last = hips_rest @ Vector([loc[i].keyframe_points[-1].co.y for i in range(3)])
            net = last - first
            inv = hips_rest.inverted()
            for k in range(n):
                t = k / (n - 1)
                w = hips_rest @ Vector([loc[i].keyframe_points[k].co.y for i in range(3)])
                w.x -= first.x + net.x * t      # also centre the clip on the origin
                w.y -= first.y + net.y * t
                v = inv @ w
                for i in range(3):
                    kp = loc[i].keyframe_points[k]
                    dy = v[i] - kp.co.y
                    kp.co.y += dy; kp.handle_left.y += dy; kp.handle_right.y += dy
    fr = act.frame_range
    meta[name] = {"frames": int(fr[1] - fr[0] + 1), "length": round((fr[1] - fr[0]) / 30.0, 3), "travel": [round(net.x, 3), round(net.y, 3)]}
    actions.append(act)

# ---- analyse each clip on the fitted rig: where do the hands go, and when
arm.animation_data_create()
def wpos(bone): return (arm.matrix_world @ arm.pose.bones[P+bone].matrix).translation.copy()
for act in actions:
    arm.animation_data.action = act
    arm.animation_data.action_slot = act.slots[0]
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    series = {"L": [], "R": []}
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        hips = wpos("Hips"); head = wpos("Head")
        for tag, bone in (("L", "LeftHand"), ("R", "RightHand")):
            h = wpos(bone)
            series[tag].append((f - f0, -(h.y - hips.y), h.z, h.x - hips.x, head.z))
    punches = []
    for tag in ("L", "R"):
        s = series[tag]
        base = sorted(x[1] for x in s)[len(s) // 4]
        for i in range(2, len(s) - 2):
            reach = s[i][1]
            if reach > 0.42 and reach - base > 0.15 and reach >= max(x[1] for x in s[max(0, i - 6):i + 7]):
                punches.append({"hand": tag, "frame": s[i][0], "time": round(s[i][0] / 30.0, 3), "reach": round(reach, 2), "height": round(s[i][2], 2), "side": round(s[i][3], 2), "head": round(s[i][4], 2)})
    punches.sort(key=lambda p: p["frame"])
    meta[act.name]["punches"] = punches
    sc.frame_set(f0)
    meta[act.name]["hips_height"] = round(wpos("Hips").z, 3)
    meta[act.name]["feet"] = [round(wpos("LeftFoot").z, 3), round(wpos("RightFoot").z, 3)]

# ---- every action on its own NLA track so the exporter writes them all
arm.animation_data.action = None
for act in actions:
    track = arm.animation_data.nla_tracks.new(); track.name = act.name
    strip = track.strips.new(act.name, int(act.frame_range[0]), act)
    try: strip.action_slot = act.slots[0]
    except Exception as e: print("slot", e)
for pb in arm.pose.bones:
    pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0); pb.rotation_euler = (0, 0, 0)
sc.frame_set(0)
bpy.ops.wm.save_as_mainfile(filepath="/home/claude/bwork/boxer_mixamo_anims.blend")
bpy.ops.object.select_all(action='DESELECT'); mesh.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active = arm
out = "/home/claude/boxing-den/assets/models/boxer_a.glb"
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_skins=True, export_morph=True,
    export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True, export_frame_step=1, export_optimize_animation_size=True,
    export_def_bones=False, export_image_format='JPEG', export_apply=False)
json.dump(meta, open("/home/claude/boxing-den/data/animation_clips.json", "w"), indent=1)
print("EXPORTED", os.path.getsize(out))
for k, v in meta.items(): print(k, v["frames"], v["travel"], v["hips_height"], v["feet"], [(p["hand"], p["frame"], p["reach"], p["height"], p["side"]) for p in v["punches"]])
