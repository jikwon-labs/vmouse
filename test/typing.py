# 사용자가 글자를 치는 동안 vmouse 가 뒤에서 일해도 글자를 하나도 뺏지 않는지 센다. 가상 맥에서만 돌린다.
import json,subprocess,time,os,tempfile,shutil,threading,itertools
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]; CH='Google Chrome for Testing'
import user; user.only_vm()
def ok(n,c,i=''): print('통과' if c else '실패',n,i,flush=True); c or fails.append(n)
class Typist:
    """초당 10자씩 친다. with 안에서 vmouse 를 쓰고, 끝나면 사라진 글자 수를 센다."""
    def __init__(s,wait=0,count=None): s.wait=wait; s.count=count
    def __enter__(s):
        s.before=user.text(); s.sent=''; s.go=True
        def run():
            time.sleep(s.wait)
            for c in itertools.islice(itertools.cycle('asdfhgzxcv'),s.count):
                if not s.go: break
                user.key(c); s.sent+=c; time.sleep(.05)
        s.t=threading.Thread(target=run); s.t.start(); return s
    def __exit__(s,*_):
        if s.count is None: s.go=False
        s.t.join(); time.sleep(.6); s.got=user.text()[len(s.before):]; s.lost=len(s.sent)-len(s.got)
prof=os.path.abspath(tempfile.mkdtemp(dir='out')); T=subprocess.Popen(['./out/target'],stdout=open('out/n.log','w'))
subprocess.run(['open','-g','-n','-a',os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/'+CH+'.app'),'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=760,640','--window-position=150,150','--app=file://'+os.path.abspath('test/drop.html')])
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return '\n'.join(c.get('text','') for c in json.loads(S.stdout.readline())['result']['content'])
def wins(q): return json.loads(subprocess.check_output(['./vmouse','windows',q]))
U=None
try:
    W=user.until(lambda:[w for w in wins(CH) if w['layer']==0 and w['height']>200][0]['window_id']); X=user.until(lambda:wins('target')[0]['window_id']); time.sleep(3); U=user.up()
    # 이 시계는 이어서 쳐도 1초 가까이 늦게 바뀌기도 한다. 그래서 시작한 뒤에 친 것으로 잡혔는지만 본다
    began=time.time()
    with Typist() as k: time.sleep(1); seen=user.typed(); spent=time.time()-began
    ok('시험 준비: 그냥 치면 다 들어감',k.sent==k.got and len(k.got)>5 and seen<spent,(k.sent,k.got,round(seen,2),round(spent,2)))
    with Typist() as k:
        r=[tool('click',window_id=W,find='수정',near=n) for n in ('양말','모자','양말 세트')]+[tool('click',window_id=X,find='Press') for _ in range(3)]+[tool('read',window_id=W),tool('scroll',window_id=W,x=300,y=300,dy=-200),tool('drag',window_id=X,path=[[200,200],[300,250]])]
    ok('치는 동안 누르기, 읽기, 끌기',k.sent==k.got and all('posted' in x for x in r[:6]),(k.lost,[x[:60] for x in r[:6]]))
    with Typist() as k: r=[tool('click',window_id=X,find='앞으로') for _ in range(3)]; time.sleep(1)
    ok('치는 동안 앱이 스스로 앞으로 나와도 되돌리기',user.active() and k.lost<=1,f'사라진 글자 {k.lost}/{len(k.sent)}')
    time.sleep(2)
    for name,a in (('우클릭',dict(window_id=X,x=80,y=68,button='right')),('드롭다운',dict(window_id=W,find='판매설정',role='PopUpButton'))):
        with Typist(count=12) as k: time.sleep(.3); t=time.time(); r=tool('click',**a); d=time.time()-t
        ok(f'{name}: 치는 동안에는 펼치지 않고 기다리기',k.lost==0 and 'This opened a menu' in r,f'사라진 글자 {k.lost}/{len(k.sent)}, {d:.1f}초 뒤 실행')
        # 펼친 다음에 치기 시작하는 경우. 첫 글자는 메뉴가 닫히기 전에 들어가 막을 수 없다
        time.sleep(2); w=a.pop('window_id'); b=user.lines(); got=[]
        th=threading.Thread(target=lambda:got.append(tool('steps',window_id=w,steps=[dict(action='click',**a),dict(action='wait',text='없는 글',timeout=2)]))); th.start()
        n=sum(l.endswith(' nokey') for l in b)
        for _ in range(300):
            if sum(l.endswith(' nokey') for l in user.lines())>n: break
            time.sleep(.02)
        time.sleep(.3)
        with Typist(count=10) as k: pass
        th.join(); ok(f'{name}: 펼친 사이 치기 시작하면 바로 돌려주기',k.lost<=1,f'사라진 글자 {k.lost}/{len(k.sent)}')
        time.sleep(2)
    ok('드롭다운 값은 그대로','값 판매중지' in tool('read',window_id=W,query='값'))
    # 사용자가 직접 옮겨 간 것은 되돌리면 안 된다
    w=[w for w in wins('target') if w['window_id']==X][0]; th=threading.Thread(target=lambda:tool('drag',window_id=X,path=[[200,200],[300,250]],duration_ms=1500)); th.start(); time.sleep(.6)
    user.click(w['x']+400,w['y']+300); th.join(); time.sleep(1); ok('사용자가 직접 누른 앱은 그대로 두기',not user.active())
    U.kill(); U=user.up(); subprocess.run(['osascript','-e','quit app "Calculator"']); time.sleep(1)
    with Typist() as k: r=tool('read',app='계산기'); time.sleep(3)
    ok('치는 동안 새 앱을 열어도 되돌리기',user.active() and k.lost<=1 and 'Button' in r,f'사라진 글자 {k.lost}/{len(k.sent)}')
    subprocess.run(['osascript','-e','quit app "Calculator"'])
finally:
    for p in (S,T,U): p and p.kill()
    subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); shutil.rmtree(prof,ignore_errors=True)
print('실패:',fails or '없음')
