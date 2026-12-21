# 호버: 뒤에 있는 창의 웹 페이지와 일반 창에 호버를 걸고, 사용자의 마우스가 새지 않는지, 다른 창에서 일하면 풀리는지 본다. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else str(i)[:500],flush=True); c or fails.append(n)
class Srv:
    def __init__(s): s.p=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); s.n=0
    def __call__(s,t,**a):
        s.n+=1; s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=s.n,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); s.p.stdin.flush()
        while True:
            r=json.loads(s.p.stdout.readline())
            if 'result' in r: return '\n'.join(c.get('text','') for c in r['result']['content'])
def start(*a):
    log=open(f'out/hover-{"-".join(a) or "web"}.log','w'); p=subprocess.Popen(['./out/hover',*a],stdout=log); time.sleep(2)
    return p,log.name,int(open(log.name).read().split('window=')[1].split()[0])
def front(): return subprocess.run('lsappinfo info -only name $(lsappinfo front)',shell=True,capture_output=True,text=True).stdout
s=Srv()
web,wl,W=start(); nat,nl,N=start('native'); tgt=subprocess.Popen(['./out/target'],stdout=subprocess.PIPE,text=True); T=int(tgt.stdout.readline().split('window=')[1].split()[0])
try:
    f0=front(); r=s('move',window_id=W,x=180,y=150); time.sleep(.5); t=open(wl).read()
    ok('웹 페이지 호버',"enter trusted=true menu=block" in t,r+' | '+t)
    ok('앞 앱 그대로',front()==f0,front())
    n=open(wl).read().count('leave'); time.sleep(2); ok('호버 유지',open(wl).read().count('leave')==n,open(wl).read()[-200:])
    c=s('click',window_id=T,x=250,y=300); time.sleep(.5)
    # 다른 창에 가려진 페이지는 이동을 쌓아 둔다. 그 뒤의 클릭이 막히지 않고 그 자리에 가는지 본다
    c=s('click',window_id=W,x=130,y=212); time.sleep(.8); ok('호버 뒤 클릭은 그 자리에','down 130,180' in open(wl).read(),c+' | '+open(wl).read()[-300:])
    b=time.time(); r=s('move',window_id=W,x=180,y=150); d=time.time()-b; ok('두 번째부터는 찾지 않고 바로',d<1.5 and 'hovering' in r,f'{d:.1f}s {r}')
    r=s('move',window_id=N,x=180,y=150); time.sleep(.5); ok('일반 창 호버(같은 앱 다른 창으로 찾기)','NATIVE entered' in open(nl).read(),r+' | '+open(nl).read())
    ok('확인 못 한 호버는 답에 적기','could not confirm' in r,r)
    c=s('click',window_id=T,x=250,y=300); time.sleep(.5); ok('다른 창에서 일하면 풀기','NATIVE exited' in open(nl).read(),c+' | '+open(nl).read())
    n=open(wl).read().count('down '); r=s('steps',window_id=W,steps=[dict(action='move',x=180,y=150),dict(action='click',x=130,y=212)]); time.sleep(.8)
    ok('steps 에서 호버 뒤 클릭',open(wl).read().count('down 130,180')>n,r+' | '+open(wl).read()[-200:])
    ok('기록에 호버 남기기','위에 올리기' in subprocess.run(['./out/vmouse-testing','log','1','hover'],capture_output=True,text=True).stdout,subprocess.run(['./out/vmouse-testing','log','1','hover'],capture_output=True,text=True).stdout[-300:])
finally:
    s.p.kill(); [p.kill() for p in (web,nat,tgt)]
print('실패:',', '.join(fails) if fails else '없음')
