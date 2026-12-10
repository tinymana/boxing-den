import bpy, sys, glob, os, json
from mathutils import Vector
out={}
for path in sorted(glob.glob('/home/claude/mixamo/*.fbx')):
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False)
    arm=[o for o in bpy.context.scene.objects if o.type=='ARMATURE'][0]
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    act=arm.animation_data.action if arm.animation_data else None
    name=os.path.basename(path)
    fr=act.frame_range if act else (0,0)
    sc=bpy.context.scene
    fps=sc.render.fps
    pb=arm.pose.bones
    names=[b.name for b in pb]
    pre='mixamorig:' if 'mixamorig:Hips' in names else ''
    def wp(bn): return arm.matrix_world @ pb[pre+bn].head
    rec=[]
    f0=int(fr[0]); f1=int(fr[1])
    for f in range(f0,f1+1):
        sc.frame_set(f)
        h=wp('Hips'); lh=wp('LeftHand'); rh=wp('RightHand'); hd=wp('Head')
        rec.append((f,h.copy(),lh.copy(),rh.copy(),hd.copy()))
    h0=rec[0][1]; h1=rec[-1][1]
    # forward axis: character faces -Y in blender for mixamo
    def ext(i):
        best=None
        for f,h,lh,rh,hd in rec:
            hand=(lh,rh)[i]
            d=-(hand.y-h.y)  # forward
            if best is None or d>best[0]: best=(d,f,hand.z-h.z,hand.x-h.x, hand.z)
        return [round(best[0],2),best[1],round(best[2],2),round(best[3],2),round(best[4],2)]
    out[name]={"frames":[f0,f1],"fps":fps,"bones":len(names),"prefix":pre,"meshes":len(meshes),"arm_scale":round(arm.scale.x,4),
      "hips_move":[round(h1.x-h0.x,2),round(h1.y-h0.y,2),round(h1.z-h0.z,2)],"hips_z0":round(h0.z,2),"head_z0":round(rec[0][4].z,2),
      "L_ext":ext(0),"R_ext":ext(1)}
for k,v in out.items(): print(k, json.dumps(v))
