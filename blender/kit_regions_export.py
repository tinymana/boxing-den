"""Step 1 of the kit masks (run in Blender): for each boxer body, write its colour texture and
every triangle's UVs with the body region it belongs to (from the skin weights), for
tools/build_kit_masks.py to turn into a recolouring mask."""
import bpy, sys, numpy as np
REPO = "/home/claude/boxing-den"; P = "mixamorig:"
REGION = {"Hand": 2, "Hips": 1, "UpLeg": 1, "Spine": 4, "Foot": 3, "ToeBase": 3, "Leg": 5, "Arm": 6, "ForeArm": 6, "Spine2": 6, "Spine1": 6}
for tag in sys.argv[sys.argv.index("--") + 1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath="%s/assets/models/boxer_%s.glb" % (REPO, tag))
    ob = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    me = ob.data
    names = {g.index: g.name.replace(P, "").replace("mixamorig_", "").replace("Left", "").replace("Right", "") for g in ob.vertex_groups}
    def region(v):
        best = max(v.groups, key=lambda g: g.weight, default=None)
        return REGION.get(names.get(best.group, ""), 0) if best else 0
    vreg = [region(v) for v in me.vertices]
    uv = me.uv_layers.active.data
    rows = []
    me.calc_loop_triangles()
    for tri in me.loop_triangles:
        regs = [vreg[v] for v in tri.vertices]
        reg = max(set(regs), key=regs.count)
        rows.append([reg] + [c for l in tri.loops for c in uv[l].uv])
    np.save("/home/claude/in4/%s_tris.npy" % tag, np.array(rows, dtype=np.float32))
    # for the damage maps: where each triangle corner is on the body, and which way it faces
    shape = np.array([[list(me.vertices[v].co) + list(me.vertices[v].normal) for v in tri.vertices] for tri in me.loop_triangles], dtype=np.float32)
    np.save("/home/claude/in4/%s_shape.npy" % tag, shape)
    img = max((i for i in bpy.data.images if i.size[0] > 0 and len(i.pixels) > 0), key=lambda i: 0 if "ormal" in i.name else 1)
    # the base colour image is the one wired to Base Color
    for mat in bpy.data.materials:
        if mat.node_tree:
            for n in mat.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and any(l.to_socket.name == 'Base Color' for o in n.outputs for l in o.links):
                    img = n.image
    img.filepath_raw = "/home/claude/in4/%s_base.png" % tag; img.file_format = 'PNG'; img.save()
    print("REGIONS", tag, len(rows), img.name, tuple(img.size))
