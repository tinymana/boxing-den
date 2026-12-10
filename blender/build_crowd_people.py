"""Real people for the near rows of the crowd.
Takes the rigged spectators in assets/models/people, puts each into five poses lifted
from the crowd motion capture (assets/models/people_clips.glb): sitting quietly, the two
ends of a sitting clap, the two ends of a standing cheer. Each pose is frozen into a
small static mesh (about 700 triangles, 256 px texture) the game can draw by the hundred.
usage: python build_crowd_people.py <id> [<id> ...]
Output: assets/models/crowd_people.glb (meshes named fan_<id>_<pose>)."""
import bpy, sys, os
from mathutils import Vector

REPO = "/home/claude/boxing-den"
P = "mixamorig:"
TRIS = 1000
ids = sys.argv[1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=REPO + "/assets/models/people_clips.glb")
clip_objects = list(bpy.data.objects)
actions = {a.name.split(".")[0].split("_mixamo")[0]: a for a in bpy.data.actions}
print("ACTIONS", sorted(actions))
clip_arm = [o for o in clip_objects if o.type == 'ARMATURE'][0]
clip_hips = clip_arm.data.bones[P + "Hips"].head_local.z
made = []

def pick(name):
    for key, act in actions.items():
        if key == name or key.startswith(name): return act
    raise KeyError(name)

for tag in ids:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath="%s/assets/models/people/%s.glb" % (REPO, tag))
    new = set(bpy.data.objects) - before
    arm = [o for o in new if o.type == 'ARMATURE'][0]
    mesh = max([o for o in new if o.type == 'MESH'], key=lambda o: len(o.data.vertices))
    ratio = arm.data.bones[P + "Hips"].head_local.z / clip_hips
    arm.animation_data_create()

    def hands(frame):
        bpy.context.scene.frame_set(frame); bpy.context.view_layer.update()
        L = arm.matrix_world @ arm.pose.bones[P + "LeftHand"].head; R = arm.matrix_world @ arm.pose.bones[P + "RightHand"].head
        return (L - R).length, (L.z + R.z) / 2

    def freeze(pose_name, frame):
        bpy.context.scene.frame_set(frame); bpy.context.view_layer.update()
        hips = arm.pose.bones[P + "Hips"]
        hips.location = hips.location * ratio            # the clip was made on a body with other legs
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        data = bpy.data.meshes.new_from_object(mesh.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        obj = bpy.data.objects.new("fan_%s_%s" % (tag, pose_name), data)
        bpy.context.scene.collection.objects.link(obj)
        obj.matrix_world = mesh.matrix_world
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        mod = obj.modifiers.new("d", 'DECIMATE'); mod.ratio = min(1.0, TRIS / max(len(data.polygons), 1))
        bpy.ops.object.modifier_apply(modifier="d")
        hip_world = arm.matrix_world @ hips.head
        low = min(v.co.z for v in obj.data.vertices)
        for v in obj.data.vertices: v.co -= Vector((hip_world.x, hip_world.y, low))
        obj.vertex_groups.clear()
        for poly in obj.data.polygons: poly.use_smooth = True
        made.append(obj)

    for clip, poses in (("sit_cheer", (("calm", "low"),)), ("sit_clap", (("clap_a", "apart"), ("clap_b", "together"))), ("stand_cheer", (("up_a", "low"), ("up_b", "high")))):
        act = pick(clip)
        arm.animation_data.action = act
        if hasattr(arm.animation_data, "action_slot") and act.slots: arm.animation_data.action_slot = act.slots[0]
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        samples = [(f,) + hands(f) for f in range(f0, f1 + 1, 3)]
        for pose_name, want in poses:
            frame = {"low": min(samples, key=lambda s: s[2]), "high": max(samples, key=lambda s: s[2]),
                     "apart": max(samples, key=lambda s: s[1]), "together": min(samples, key=lambda s: s[1])}[want][0]
            freeze(pose_name, frame)
    arm.animation_data.action = None
    for o in new: o.hide_set(True)
    print("PERSON", tag, "ratio %.2f" % ratio)

for im in bpy.data.images:
    if im.size[0] > 256: im.scale(256, 256)
bpy.ops.object.select_all(action='DESELECT')
for o in made: o.hide_set(False); o.select_set(True)
out = REPO + "/assets/models/crowd_people.glb"
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_skins=False, export_morph=False, export_animations=False, export_image_format='JPEG', export_apply=True)
print("EXPORTED", len(made), "meshes", os.path.getsize(out), "bytes", "tris", [len(o.data.polygons) for o in made[:5]])
