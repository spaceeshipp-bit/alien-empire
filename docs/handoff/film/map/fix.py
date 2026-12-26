import sys,numpy as np
sys.path.insert(0,'/home/user/alien-empire/tools/art/hyper3d'); import rigid
f=sys.argv[1]; b,g,o=rigid.load(f); pr=[p for m in g['meshes'] for p in m['primitives']][0]; A=pr['attributes']
P=rigid.acc(b,g,o,A['POSITION']); J=rigid.acc(b,g,o,A['JOINTS_0']); sk=g['skins'][0]; n=[g['nodes'][j]['name'] for j in sk['joints']]
pel,bod=n.index('pelvis'),n.index('body'); d=J[:,0].astype(int); front=(P[:,2]>0.17)&(P[:,1]>-0.2)&(np.abs(P[:,0])<0.5)
print({n[k]:int((front&(d==k)).sum()) for k in range(len(n))}); m=(d==pel)&(front|(P[:,1]>0.0)&(np.abs(P[:,0])>0.42)); print('to body',m.sum()); J[m,0]=bod
open(f,'wb').write(b)
