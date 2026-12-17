# 우클릭 메뉴 고르기를 여러 번 반복해 성공률을 잰다. 인자: 횟수(기본 10)
import json,subprocess,time,os,sys,user
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
T=subprocess.Popen(['./out/target'],stdout=open('out/n.log','w')); time.sleep(1.5)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']['content'][0]['text']
def wins(): return json.loads(tool('windows',app='target'))
def picks(): return sum('menu-picked Two' in l for l in open('out/n.log'))
U=None
try:
    W=user.until(lambda:wins()[0]['window_id']); U=user.up(); res=[]
    for i in range(int(sys.argv[1]) if len(sys.argv)>1 else 10):
        b=picks(); r=tool('steps',window_id=W,steps=[dict(action='click',x=80,y=68,button='right'),dict(action='click',find='Two',role='MenuItem')]); time.sleep(.4); ok=picks()>b; res.append(ok)
        if not ok: print('  ',i,r[:200].replace('\n',' '),flush=True)
    print('통과' if all(res) else '실패','우클릭 메뉴 고르기',f'{sum(res)}/{len(res)}')
    r=tool('click',window_id=W,x=80,y=68,button='right'); time.sleep(.3); left=[w for w in wins() if w['layer']>0]
    S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name='click',arguments=dict(window_id=W,x=80,y=68,button='right'))))+'\n'); S.stdin.flush(); all_=' '.join(c.get('text','') for c in json.loads(S.stdout.readline())['result']['content'])
    print('통과' if not left and '"Two"' in all_ else '실패','펼친 채로 두지 않고 항목 알려 주기',len(left),all_[:200])
finally:
    for p in (S,T,U): p and p.kill()
