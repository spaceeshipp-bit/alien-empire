"""look.py glb out : four plain views of a model (front +Z in file), and its size"""
import bpy,sys,math
from mathutils import Matrix,Vector
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=sys.argv[1])
ob=max((o for o in sc.objects if o.type=="MESH"),key=lambda o:len(o.data.vertices))
import numpy as np
P=np.array([ob.matrix_world@v.co for v in ob.data.vertices]); F=np.stack([P[:,0],P[:,2],-P[:,1]],1); print("SIZE file axes",F.min(0).round(3),F.max(0).round(3),len(P))
np.save(sys.argv[2]+".npy",F)
w=bpy.data.worlds.new("w"); w.use_nodes=True; w.node_tree.nodes["Background"].inputs[0].default_value=(.8,.85,1,1); sc.world=w
c=bpy.data.objects.new("c",bpy.data.cameras.new("c")); c.data.type="ORTHO"; c.data.ortho_scale=2.1; sc.collection.objects.link(c); sc.camera=c
sc.render.engine="CYCLES"; sc.cycles.samples=12; sc.cycles.use_denoising=True; sc.render.resolution_x=sc.render.resolution_y=520; sc.view_settings.view_transform="Standard"
from PIL import Image
W=Image.new("RGB",(2080,520))
for k,(a,b) in enumerate(((90,0),(90,90),(0,0),(55,40))):
    r=Matrix.Rotation(math.radians(b),4,"Z")@Matrix.Rotation(math.radians(a),4,"X"); c.matrix_world=r@Matrix.Translation((0,0,10)); sc.render.filepath=f"{sys.argv[2]}_{k}.png"; bpy.ops.render.render(write_still=True); W.paste(Image.open(sc.render.filepath).convert("RGB"),(520*k,0))
W.save(sys.argv[2]+".jpg")
