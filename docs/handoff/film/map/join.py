from PIL import Image; import sys
B='/tmp/claude-0/s/892799492259/scratchpad/r20/'
a=Image.open(B+'sheet_a1.png').convert('RGBA'); W=Image.new('RGBA',(3072,104*96)); W.paste(a,(0,0))
import os,numpy as np
near=np.minimum(np.arange(96)+.5,95.5-np.arange(96))/9.0; fade=np.clip(np.minimum(near[:,None],near[None,:]),0,1)
sys.path.insert(0,'/home/user/alien-empire/tools/art/region')
from finish import shine
n=0
for k,(ox,oy) in {'bulwark':(0,40),'breacher':(16,40),'hornet':(0,72)}.items():
    S=Image.new('RGBA',(1536,3072))
    for t in range(16):
        for f in range(32):
            p=B+f'u/{k}/{f}_{t:02d}.png'
            if not os.path.exists(p): continue
            try: c=np.array(Image.open(p).convert('RGBA').resize((96,96),Image.LANCZOS))
            except Exception: continue
            c[...,3]=c[...,3]*fade; S.paste(Image.fromarray(c),(t*96,f*96)); n+=1
    W.paste(Image.fromarray(shine(np.asarray(S,float)).astype(np.uint8)),(ox*96,oy*96))
W.save(B+'mf/army.png',compress_level=1); print(n)
