import json,struct,numpy as np,sys
def load(p):
  b=bytearray(open(p,'rb').read()); l=struct.unpack('<I',b[12:16])[0]; return b,json.loads(b[20:20+l]),20+l+8
def acc(b,g,o,i):
  a=g['accessors'][i]; v=g['bufferViews'][a['bufferView']]; t={5120:'i1',5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]; n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
  st=v.get('byteStride') or np.dtype(t).itemsize*n; off=o+v.get('byteOffset',0)+a.get('byteOffset',0)
  return np.ndarray((a['count'],n),t,b,off,(st,np.dtype(t).itemsize))
if __name__=='__main__':
  b,g,o=load(sys.argv[1]); pr=[p for m in g['meshes'] for p in m['primitives']][0]; A=pr['attributes']; print(A)
  P=acc(b,g,o,A['POSITION']); J=acc(b,g,o,A['JOINTS_0']); W=acc(b,g,o,A['WEIGHTS_0']); I=acc(b,g,o,pr['indices']).reshape(-1,3).astype(int)
  sk=g['skins'][0]; names=[g['nodes'][j]['name'] for j in sk['joints']]; ib=acc(b,g,o,sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1); pos=np.linalg.inv(ib)[:,:3,3]
  for n,p in zip(names,pos): print(n,p.round(3))
  # each solid piece follows one bone: weld by position, then the votes of a face's neighborhood
  dom=J[np.arange(len(J)),W.argmax(1)].astype(int); _,w=np.unique((P*2e4).round().astype(int),axis=0,return_inverse=True); w=w.ravel()
  V=np.zeros((w.max()+1,len(names))); 
  for k in range(4): np.add.at(V,(w,J[:,k]),W[:,k])
  F=w[I]; 
  for it in range(6):
    S=V.copy()
    for a,c in ((0,1),(1,2),(2,0)): np.add.at(S,F[:,a],V[F[:,c]]); np.add.at(S,F[:,c],V[F[:,a]])
    V=S/S.sum(1,keepdims=True)
  parent=np.arange(w.max()+1)
  def find(x):
    while parent[x]!=x: parent[x]=parent[parent[x]]; x=parent[x]
    return x
  for f in F:
    a=find(f[0])
    for c in f[1:]: parent[find(c)]=a
  comp=np.array([find(x) for x in range(len(parent))]); print('loose pieces',len(set(comp)))
  d=V.argmax(1)[w]; print({n:int((d==i).sum()) for i,n in enumerate(names)})
  cut=float(sys.argv[3]) if len(sys.argv)>3 else -0.11  # the height that parts hips from body: look at each new unit
  pel,bod=names.index('pelvis'),names.index('body'); d[(d==pel)&(P[:,1]>cut+0.01)]=bod; d[(d==bod)&(P[:,1]<cut-0.01)]=pel
  J[:]=0; W[:]=0; J[:,0]=d; W[:,0]=np.array(1 if W.dtype.kind=='f' else 255,W.dtype)
  open(sys.argv[2],'wb').write(b)
