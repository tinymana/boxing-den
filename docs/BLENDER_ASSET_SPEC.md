# BOXING DEN — Blender Asset Specification

Pipeline: Blender → glTF 2.0 binary (`.glb`) → Godot 4.

## Units and axes

- Metres. Scale applied (1, 1, 1) on every object before export.
- Blender +Z up, character facing −Y. The glTF exporter converts to Godot's +Y up, facing +Z.
- Character origin at the floor between the feet.

## Naming

| Thing | Pattern | Example |
| --- | --- | --- |
| Character mesh | `SK_<part>_<variant>` | `SK_Head_03`, `SK_Body_Lean` |
| Wearable | `SK_<slot>_<variant>` | `SK_Gloves_10oz`, `SK_Trunks_Classic` |
| Static mesh | `SM_<name>` | `SM_RingPost` |
| Armature | `RIG_Boxer` | |
| Animation | `A_<stance>_<category>_<name>` | `A_Orth_Punch_Jab`, `A_Any_Corner_SitBreathe` |
| Material | `M_<name>` | `M_Skin`, `M_Canvas` |
| File | lowercase, underscores | `boxer_base.glb`, `anim_punches.glb` |

`Orth` = orthodox, `South` = southpaw, `Any` = stance-independent.

## Standard skeleton (`RIG_Boxer`)

Every boxer uses this skeleton so one animation library fits all bodies.

```
Hips
├─ Spine ─ Chest ─ UpperChest ─ Neck ─ Head
│                    ├─ Shoulder.L ─ UpperArm.L ─ LowerArm.L ─ Hand.L
│                    └─ Shoulder.R ─ UpperArm.R ─ LowerArm.R ─ Hand.R
├─ UpperLeg.L ─ LowerLeg.L ─ Foot.L ─ Toes.L
└─ UpperLeg.R ─ LowerLeg.R ─ Foot.R ─ Toes.R
```

Bone names follow Godot's humanoid profile so animations can be retargeted. Gloves are skinned to `Hand.*`;
no finger bones are needed in a glove.

## Body variation without new animations

- Proportions through blend shapes on the shared body: `Height`, `Mass`, `Muscle`, `ArmLength`, `NeckThick`.
- Heads are separate meshes on the `Head` bone with their own blend shapes.
- Damage through material parameters, not geometry: `bruise_left`, `bruise_right`, `swelling_left`,
  `swelling_right`, `cut_left`, `cut_right`, `sweat`. Swelling may also drive a blend shape per eye.
- Skin tone, hair, facial hair, tattoos, trunks, gloves, boots, mouthguards and robes are swappable
  meshes or material variants.

## Budgets (targets)

| Asset | Triangles | Textures |
| --- | --- | --- |
| Boxer body + head, close-up (corner) | 60–80k | 4k albedo/normal/ORM |
| Boxer, broadcast distance | 15–25k | 2k |
| Gloves (pair) | 6k | 2k |
| Ring | 40k | 2–4k, tiling canvas |

## Animation rules

- 30 fps, root motion off: the simulation owns position. Feet may step in place; the game slides the root.
- Each punch clip is authored in three parts with markers `windup_end` and `impact`, so the game can scale
  the clip to the simulation's timing (wind-up ticks × 0.1 s).
- Every punch needs an orthodox version; southpaw may be mirrored if the mirror reads correctly.
- Loops (idle, breathing, movement) must start and end on the same pose.

## Scripts

`blender/validate_and_export.py` checks naming, applied scale, the skeleton and animation names, then exports
`.glb`. **It has not been run against Blender yet.**

## Placeholders

The first playable uses fighters built from primitive shapes in code. They are placeholders only and are
listed as such in `ASSET_MANIFEST.json`. Nothing in this repository is a production-quality character asset.
