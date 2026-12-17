import json,subprocess,time,base64,os
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
log=open('out/m.log','w'); T=subprocess.Popen(['./out/target'],stdout=log); time.sleep(1.5)
w=subprocess.Popen(['./out/watch','14'],stdout=subprocess.PIPE,text=True); time.sleep(1.2)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); n=0
def rpc(m,p={}):
    global n; n+=1; S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=n,method=m,params=p))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())
def tool(t,**a): r=rpc('tools/call',dict(name=t,arguments=a))['result']; return r
try:
    print(rpc('initialize',{'protocolVersion':'2025-06-18'})['result']['serverInfo'], [t['name'] for t in rpc('tools/list')['result']['tools']])
    W=[x for x in json.loads(tool('windows',app='target')['content'][0]['text']) if x['title']=='vmouse-target'][0]['window_id']
    print(tool('click',window_id=W,x=80,y=68)['content'][0]['text'])
    print(tool('drag',window_id=W,path=[[30,114],[200,114],[120,114]])['content'][0]['text'])
    tool('click',window_id=W,x=80,y=68,button='right'); time.sleep(.5)
    ws=json.loads(tool('windows',app='target')['content'][0]['text']); print('menu windows',[(x['window_id'],x['layer'],x['width'],x['height']) for x in ws])
    M=[x for x in ws if x['layer']>0]
    if M:
        m=M[0]; open('out/menu.png','wb').write(base64.b64decode(tool('screenshot',window_id=m['window_id'])['content'][0]['data']))
        print(tool('click',window_id=m['window_id'],x=m['width']/2,y=m['height']/2)['content'][0]['text']); time.sleep(.6)
    print('menu left', [x['layer'] for x in json.loads(tool('windows',app='target')['content'][0]['text'])])
    open('out/shot.png','wb').write(base64.b64decode(tool('screenshot',window_id=W)['content'][0]['data']))
    print('out of range ->',tool('click',window_id=W,x=9999,y=5)); print('no window ->',tool('click',window_id=1,x=1,y=1))
    tool('release',window_id=W)
finally:
    print(w.communicate()[0]); S.stdin.close(); S.wait(3); T.kill()
L=open('out/m.log').read().splitlines(); print([l for l in L if 'monitor' not in l and not l.startswith('slider')], 'last slider:',[l for l in L if l.startswith('slider')][-1:])
