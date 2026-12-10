"""Shrink the supplied Meshy referee (textures to 1024 px) and export it for the game."""
import bpy, os
for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.import_scene.gltf(filepath="/home/claude/refwork/ref_src.glb")
for img in bpy.data.images:
    if img.size[0] > 1024:
        print("image", img.name, tuple(img.size)); img.scale(1024, 1024)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
print("bones", len(arm.data.bones), "actions", [a.name for a in bpy.data.actions], "objects", [(o.name, o.type, tuple(round(s, 3) for s in o.scale)) for o in bpy.data.objects])
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"): bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.object.select_all(action="SELECT")
out = "/home/claude/boxing-den/assets/models/referee.glb"
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_skins=True, export_animations=True,
    export_animation_mode='ACTIONS', export_force_sampling=True, export_image_format='JPEG', export_jpeg_quality=85)
print("EXPORTED", os.path.getsize(out))
