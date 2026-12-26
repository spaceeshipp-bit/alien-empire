S=/tmp/claude-0/s/892799492259/scratchpad/r20; cd $S/mf
for k in $(seq 300); do n=0; for u in walker bulwark breacher hornet; do [ $(ls $S/st/cells/$u | grep -c "^[0-9]") -ge 128 ] && n=$((n+1)); done; [ $n = 4 ] && break; sleep 10; done; sleep 3
python3 - <<'P'
import sys,os,numpy as np
from PIL import Image
B='/tmp/claude-0/s/892799492259/scratchpad/r20/'; sys.path.insert(0,'/home/user/alien-empire/tools/art/region')
from finish import shine
W=Image.open(B+'mf/army.png').convert('RGBA'); near=np.minimum(np.arange(96)+.5,95.5-np.arange(96))/9.0; fade=np.clip(np.minimum(near[:,None],near[None,:]),0,1); n=0
for k,(ox,oy) in {'walker':(0,8),'bulwark':(0,40),'breacher':(16,40),'hornet':(0,72)}.items():
    S=Image.new('RGBA',(1536,3072))
    for t in range(16):
        for f in range(32):
            p=B+f'st/cells/{k}/{f}_{t:02d}.png'
            if not os.path.exists(p): continue
            c=np.array(Image.open(p).convert('RGBA').resize((96,96),Image.LANCZOS)); c[...,3]=c[...,3]*fade; S.paste(Image.fromarray(c),(t*96,f*96)); n+=1
    W.paste(Image.fromarray(shine(np.asarray(S,float)).astype(np.uint8)),(ox*96,oy*96))
W.save(B+'mf/stealth.png',compress_level=1); print('cells',n)
P
A="--dir 60 --seed 3 --sheet $S/mf/stealth.png --army 2,2,4,4,1,1,3,3,3 --from 470 --eye 400 --zoom 1.35 --speed 0.95 --film 100"
bash film.sh qa $A & bash film.sh qb $A --skip 100 & bash film.sh qc $A --skip 200 & wait
mkdir -p take3; for f in q[abc]_*.jpg; do cp $f take3/m_${f#*_}; done; ls take3 | wc -l
ffmpeg -y -loglevel error -framerate 30 -i take3/m_%03d.jpg -vf scale=1080:-2:flags=lanczos -c:v libx264 -pix_fmt yuv420p -crf 17 -movflags +faststart ../stealth_on_map.mp4
python3 -c "
from PIL import Image
W=Image.new('RGB',(2160,960))
for k,i in enumerate((0,100,200,299)): W.paste(Image.open('take3/m_%03d.jpg'%i).resize((540,960)),(540*k,0))
W.save('chk3.jpg')"; ls -la ../stealth_on_map.mp4
