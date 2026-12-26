import re,subprocess,sys
t=open('/root/.claude/projects/-home-user-alien-empire/347f6533-acb9-584f-a80e-54f48a4bf3ee.jsonl').read()
for a in sys.argv[1:]:
    f,i=a.split('=')
    u=re.findall(r'https://upload\.higgsfield\.ai/[^\s"\'\\]*'+i+r'\.png\?[^\s"\'\\]+',t)[-1]
    print(f,subprocess.run(['curl','-s','-o','/dev/null','-w','%{http_code}','-X','PUT','-H','Content-Type: image/png','-H','If-None-Match: *','--data-binary','@'+f,u],capture_output=True,text=True).stdout)
