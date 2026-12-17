# 포커스를 정말 안 뺏는지 여러 번 되풀이해 센다. 사람보다 빠르게(초당 약 18자) 치는 동안 사라진 글자가 하나라도 있으면 실패다. 가상 맥에서만 돌린다. 인자: 횟수(기본 10)
import json,subprocess,time,os,sys,threading,itertools
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]; N=int(sys.argv[1]) if len(sys.argv)>1 else 10
import user; user.only_vm()
def ok(n,c,i=''): print('통과' if c else '실패',n,i,flush=True); c or fails.append(n)
class Typist:
    def __init__(s,count=None): s.count=count
    def __enter__(s):
        s.before=user.text(); s.sent=''; s.go=True
        def run():
            for c in itertools.islice(itertools.cycle('asdfhgzxcv'),s.count):
                if not s.go: break
                user.key(c); s.sent+=c; time.sleep(.005)
        s.t=threading.Thread(target=run); s.t.start(); return s
    def __exit__(s,*_):
        if s.count is None: s.go=False
        s.t.join(); time.sleep(.7); s.got=user.text()[len(s.before):]; s.same=s.got==s.sent; s.lost=len(s.sent)-len(s.got)
    def say(s): return f'사라진 글자 {s.lost}/{len(s.sent)}'+('' if s.same or s.lost else ' 순서가 바뀜')
S=subprocess.Popen([os.environ.get('VMX','./out/vmouse-testing'),'mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return '\n'.join(c.get('text','') for c in json.loads(S.stdout.readline())['result']['content'])
def wins(q): return json.loads(subprocess.check_output(['./vmouse','windows',q]))
def quit(a): subprocess.run(['osascript','-e',f'quit app "{a}"'],capture_output=True); time.sleep(.5)
def again(u,*a):
    """사용자 앱을 새로 띄운다. 시험이 띄우는 것은 사용자의 손이 아니므로 vmouse 의 감시가 끝난 뒤에 한다."""
    time.sleep(6); u.kill(); time.sleep(.3); return user.up(*a)
T=subprocess.Popen(['./out/target'],stdout=open('out/n.log','w')); U=Q=None
def pressed(s): return sum(s in l for l in open('out/n.log'))
try:
    X=user.until(lambda:wins('target')[0]['window_id']); quit('Calculator'); U=user.up()
    with Typist(40) as k: pass
    ok('시험 준비: 그냥 치면 다 들어감',k.same,k.say())
    with Typist() as k:
        for _ in range(N): tool('click',window_id=X,find='앞으로'); time.sleep(.3)
    ok(f'앱이 곧바로 앞으로 나옴 x{N}',k.same and user.active() and pressed('front-pressed')>=N,k.say())
    with Typist() as k:
        for _ in range(max(2,N//3)): tool('click',window_id=X,find='늦게 나오기'); time.sleep(2.2)
    ok('앱이 1.5초 뒤에 앞으로 나옴',k.same and user.active(),k.say()+('' if user.active() else ', 앞자리를 뺏긴 채로 끝남'))
    U=again(U)
    with Typist() as k: tool('click',window_id=X,find='다른 앱 열기'); time.sleep(4)
    ok('동작 때문에 다른 앱이 앞으로 나옴',k.same and user.active(),k.say()+('' if user.active() else ', 앞자리를 뺏긴 채로 끝남'))
    quit('Calculator'); U=again(U)
    with Typist() as k: r=tool('read',app='계산기'); time.sleep(4)
    ok('꺼진 앱을 뒤에서 엶',k.same and user.active() and 'Button' in r,k.say()); quit('Calculator'); time.sleep(7); U=again(U)   # 앱을 열 때는 12초 동안 지켜본다
    lost=0; sent=0; same=True
    for _ in range(max(2,N//3)):   # 메뉴가 펼쳐진 순간에 치기 시작한다
        time.sleep(2); n=sum(l.endswith(' nokey') for l in user.lines()); th=threading.Thread(target=lambda:tool('steps',window_id=X,steps=[dict(action='click',x=80,y=68,button='right'),dict(action='wait',text='없는 글',timeout=2)])); th.start()
        for _ in range(300):
            if sum(l.endswith(' nokey') for l in user.lines())>n: break
            time.sleep(.02)
        time.sleep(.2)
        with Typist(10) as k: pass
        th.join(); lost+=k.lost; sent+=len(k.sent); same=same and k.same
    ok('메뉴를 펼친 사이 치기 시작함',same,f'사라진 글자 {lost}/{sent}')
    # 시트와 경고 창은 마우스가 아니라 손쉬운 사용으로 누른다. 여닫는 순간에 글자를 흘리지 않는지 본다
    time.sleep(6); Q=subprocess.Popen(['./out/dialogs'],stdout=open('out/d.log','w')); Y=user.until(lambda:[w for w in wins('dialogs') if w['title']=='dialogs-A'][0]['window_id']); U=again(U); n=max(2,N//3); r=[]
    for a,b in (('시트','좋아요'),('경고','네')):
        with Typist() as k:
            for _ in range(n): tool('click',window_id=Y,find=a,role='Button'); time.sleep(.8); r.append(tool('click',window_id=Y,find=b,role='Button')); time.sleep(.6)
        done=sum(l.startswith(a+'=') for l in open('out/d.log')); ok(f'{a} 띄우고 답하는 동안 치기 x{n}',k.same and user.active() and done==n,f'{k.say()}, 답함 {done}/{n} '+('' if done==n else r[-1][:150]))
    Q.kill()
    # 사용자와 같은 앱의 다른 창
    U=again(U,'two'); W=user.until(lambda:[w for w in wins('user') if w['title']=='vmouse-user2'][0]['window_id']); time.sleep(2)
    r=tool('click',window_id=W,find='Go'); time.sleep(.3)
    with Typist(20) as k: pass
    ok('같은 앱의 다른 창을 누른 뒤 치기',k.same and any('hit2' in l for l in user.lines()),k.say()); time.sleep(2)
    r=tool('type',window_id=W,find='memo2',text='hello'); time.sleep(.2)
    with Typist(20) as k: pass
    ok('같은 앱의 다른 창에 입력한 뒤 치기',k.same and 'says "hello"' in r,k.say()+' '+r[:90]); time.sleep(2)
    tool('click',window_id=W,find='Go'); r=tool('read',app='user'); ok('되돌려준 뒤에도 앱 이름은 AI 가 일하던 창',r.startswith(f'window {W} '),r[:60].replace('\n',' ')); time.sleep(2)
    th=threading.Thread(target=lambda:tool('steps',window_id=W,steps=[dict(action='click',find='Go'),dict(action='wait',text='없는 글',timeout=2)])); th.start(); time.sleep(1.2)
    with Typist(20) as k: pass
    th.join(); ok('같은 앱의 다른 창에서 일하는 도중 치기',k.same,k.say())
    for i in range(3):   # AI 가 긴 글을 넣는 도중에 치기 시작한다. AI 의 글자가 사용자의 창에 섞이면 안 된다
        time.sleep(2); got=[]; th=threading.Thread(target=lambda:got.append(tool('type',window_id=W,find='memo2',text='7'*3000,replace=True))); th.start(); time.sleep(.9+i*.2)
        with Typist(20) as k: pass
        th.join(); ok(f'AI 가 입력하는 도중 치기 {i+1}',k.same and 'typed;' not in got[0],f'AI 글자 {k.got.count("7")}개 섞임, 사용자 글자 {len([c for c in k.got if c!="7"])}/{len(k.sent)} '+got[0][:70])
    U=again(U,'two','busy'); W=user.until(lambda:[w for w in wins('user') if w['title']=='vmouse-user2'][0]['window_id']); time.sleep(2); b=0
    for i in range(4):
        tool('click',window_id=W,find='Go'); time.sleep(.2+i*.4)
        with Typist(12) as k: pass
        time.sleep(1.5); b+=user.text()[len(k.before):]==k.sent; time.sleep(1)
    ok('바쁜 앱의 다른 창을 누른 뒤 치기',b==4,f'{b}/4')
    # 사용자가 직접 옮긴 것은 그대로 둔다
    U=again(U); w=[w for w in wins('target') if w['window_id']==X][0]; tool('click',window_id=X,find='Press'); time.sleep(1.5)
    user.click(w['x']+250,w['y']+150); time.sleep(1); ok('동작 뒤 사용자가 직접 누른 앱은 그대로 두기',not user.active())
    U=again(U); tool('click',window_id=X,find='Press'); time.sleep(1.5); user.command_tab(); time.sleep(1.5); ok('동작 뒤 사용자가 ⌘Tab 으로 옮긴 것은 그대로 두기',not user.active())
    U=again(U); tool('click',window_id=X,find='Press'); time.sleep(7); subprocess.run(['open','-a','Calculator']); time.sleep(2); tool('click',window_id=X,find='Press'); time.sleep(1.5)
    ok('감시가 끝난 뒤 옮긴 자리를 새 자리로 알기',not user.active(),'' if not user.active() else '예전 앱으로 끌려감')
finally:
    for p in (S,T,U,Q): p and p.kill()
    quit('Calculator')
print('실패:',fails or '없음')
