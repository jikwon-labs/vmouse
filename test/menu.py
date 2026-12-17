# 우클릭 메뉴 고르기를 여러 번 반복해 성공률을 잰다. 인자: 횟수
import json,subprocess,time,os,sys
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
T=subprocess.Popen(['./out/target'],stdout=open('out/n.log','w')); time.sleep(1.5)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']['content'][0]['text']
def wins(): return json.loads(tool('windows',app='target'))
def picks(): return sum('menu-picked Two' in l for l in open('out/n.log'))
try:
    W=wins()[0]['window_id']; res={'좌표':[],'번호':[]}
    for i in range(int(sys.argv[1])):
        for how in res:
            tool('click',window_id=W,x=80,y=68,button='right'); time.sleep(.5); m=[w for w in wins() if w['layer']>0]
            if not m: res[how].append('메뉴없음'); continue
            m=m[0]; b=picks()
            if how=='좌표': tool('click',window_id=m['window_id'],x=m['width']/2,y=m['height']/2)
            elif how=='번호': tool('click',element=int([l for l in tool('read',window_id=m['window_id']).split('\n') if '"Two"' in l][0].split(']')[0][1:]))
            
            time.sleep(.6); ok=picks()>b; res[how].append('O' if ok else 'X')
            if not ok: print(how,i,'메뉴 열림' if any(w['layer']>0 for w in wins()) else '메뉴 닫힘','마지막 기록:',[l.strip() for l in open('out/n.log') if 'monitor' not in l][-2:],flush=True)
            if not ok: print(how,i,'메뉴 열림' if any(w['layer']>0 for w in wins()) else '메뉴 닫힘','마지막 기록:',[l.strip() for l in open('out/n.log') if 'monitor' not in l][-2:],'메뉴 자리',m['x'],m['y'],m['width'],m['height'],flush=True)
            if not ok: tool('click',window_id=W,x=400,y=300); time.sleep(.5)
    for k,v in res.items(): print(k,' '.join(v))
finally: S.kill(); T.kill()
