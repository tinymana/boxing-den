"""BOXING DEN — validate a Blender scene against docs/BLENDER_ASSET_SPEC.md and export it as .glb.

NOT YET RUN AGAINST BLENDER. Treat as a first draft until it has been tested.

Run inside Blender:
    blender my_asset.blend --background --python blender/validate_and_export.py -- --out ../assets/boxer_base.glb
Add --check-only to validate without exporting.
"""
import re
import sys

import bpy

REQUIRED_BONES = [
    "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
    "Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
    "Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
    "UpperLeg.L", "LowerLeg.L", "Foot.L", "Toes.L",
    "UpperLeg.R", "LowerLeg.R", "Foot.R", "Toes.R",
]
MESH_NAME = re.compile(r"^(SK|SM)_[A-Za-z0-9]+(_[A-Za-z0-9]+)*$")
ACTION_NAME = re.compile(r"^A_(Orth|South|Any)_[A-Za-z]+_[A-Za-z0-9]+$")
MATERIAL_NAME = re.compile(r"^M_[A-Za-z0-9_]+$")
ARMATURE_NAME = "RIG_Boxer"


def validate():
    errors, warnings = [], []
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            if not MESH_NAME.match(obj.name):
                errors.append(f"Mesh '{obj.name}' should be named SK_<part>_<variant> or SM_<name>")
            if any(abs(s - 1.0) > 1e-4 for s in obj.scale):
                errors.append(f"Mesh '{obj.name}' has unapplied scale {tuple(round(s, 3) for s in obj.scale)}")
            for slot in obj.material_slots:
                if slot.material and not MATERIAL_NAME.match(slot.material.name):
                    warnings.append(f"Material '{slot.material.name}' on '{obj.name}' should be named M_<name>")
        elif obj.type == "ARMATURE":
            if obj.name != ARMATURE_NAME:
                errors.append(f"Armature '{obj.name}' should be named {ARMATURE_NAME}")
            if any(abs(s - 1.0) > 1e-4 for s in obj.scale):
                errors.append(f"Armature '{obj.name}' has unapplied scale")
            names = {bone.name for bone in obj.data.bones}
            for bone in REQUIRED_BONES:
                if bone not in names:
                    errors.append(f"Armature is missing bone '{bone}'")
    for action in bpy.data.actions:
        if not ACTION_NAME.match(action.name):
            warnings.append(f"Action '{action.name}' should be named A_<Orth|South|Any>_<Category>_<Name>")
    if bpy.context.scene.unit_settings.system != "METRIC":
        warnings.append("Scene units are not metric")
    return errors, warnings


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_path = argv[argv.index("--out") + 1] if "--out" in argv else None
    check_only = "--check-only" in argv

    errors, warnings = validate()
    for line in warnings:
        print("WARNING:", line)
    for line in errors:
        print("ERROR:", line)
    print(f"{len(errors)} error(s), {len(warnings)} warning(s)")
    if errors:
        sys.exit(1)
    if check_only or not out_path:
        return
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_apply=True,
        export_animations=True,
        export_yup=True,
    )
    print("Exported", out_path)


if __name__ == "__main__":
    main()
