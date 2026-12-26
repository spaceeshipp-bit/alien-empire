import sys,json,numpy as np
sys.path.insert(0,'/home/user/alien-empire/tools/art/region'); sys.path.insert(0,'/tmp/claude-0/s/892799492259/scratchpad/r20/st'); import ust as units
from mathutils import Vector
from pathlib import Path
S='/tmp/claude-0/s/892799492259/scratchpad/r20/m/'
sys.path.insert(0,'/home/user/alien-empire/tools/art/hyper3d'); import rigid
b,g,o=rigid.load(S+'sk_b.glb'); sk=g['skins'][0]; ib=rigid.acc(b,g,o,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1); pos=np.linalg.inv(ib)[:,:3,3]
rest={g['nodes'][j]['name']:Vector(p.tolist()) for j,p in zip(sk['joints'],pos)}
N=64; out={}
for k in ('bulwark','breacher','hornet'):
    f=getattr(units,k); out[k]=[{n:[list(map(float,r)) for r in m][:3] for n,m in f(rest,i/N).items()} for i in range(N)]
for k,nm in (('sb','breacher'),('sh','hornet')):
    P=np.load(S+k+'_look.npy'); 
    b,g,o=rigid.load(S+k+'.glb'); pr=g['meshes'][0]['primitives'][0]; Q=rigid.acc(b,g,o,pr['attributes']['POSITION']); print(k,Q.min(0),Q.max(0),P.min(0),P.max(0),[ (n.get('name'),n.get('matrix'),n.get('rotation'),n.get('scale'),n.get('translation')) for n in g['nodes']])
    of=units.parts(nm,np.array(Q)); names=sorted(set(of)); out[nm+'_parts']=names; out[nm+'_of']=[names.index(x) for x in of]
json.dump(out,open('bake.json','w'))
