import re,subprocess,sys
from PIL import Image
t=open('/root/.claude/projects/-home-user-alien-empire/347f6533-acb9-584f-a80e-54f48a4bf3ee.jsonl').read()
ok=[]
for a in sys.argv[2:]:
    n,i=a.split('=')
    u=[x for x in re.findall(r'https://d8j0ntlcm91z4[^\s"\'\\]+\.png',t) if i in x]
    if not u: print('no url yet',n); continue
    subprocess.run(['curl','-s','-o',n+'.png',u[-1]]); ok.append(n)
W=Image.new('RGB',(600*min(4,len(ok)),600*((len(ok)+3)//4)),'white')
for k,n in enumerate(ok): W.paste(Image.open(n+'.png').convert('RGB').resize((600,600)),(600*(k%4),600*(k//4)))
W.save(sys.argv[1]); print(ok)
