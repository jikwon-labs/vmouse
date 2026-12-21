# AI 전용 클립보드와 AI 마다 다른 커서. 사용자의 클립보드는 끝까지 그대로여야 한다. 가상 맥에서만 돌린다(사용자의 클립보드를 바꾼다).
import json,subprocess,time,os,sys
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]
import user; user.only_vm()
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else str(i)[:400],flush=True); c or fails.append(n)
def clip(): return subprocess.run(['pbpaste'],capture_output=True,text=True).stdout
class Srv:
    def __init__(s,name):
        s.p=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); s.n=0
        s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=0,method='initialize',params=dict(protocolVersion='2025-06-18',clientInfo=dict(name=name))))+'\n'); s.p.stdin.flush(); s.p.stdout.readline()
    def __call__(s,t,**a):
        s.n+=1; s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=s.n,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); s.p.stdin.flush()
        while True:
            r=json.loads(s.p.stdout.readline())
            if 'result' in r: return '\n'.join(c.get('text','') for c in r['result']['content'])
    def asks(s,t,**a):
        import select
        s.n+=1; i=s.n; s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=i,method='tools/call',params=dict(name=t,arguments=a,_meta=dict(progressToken='p'))))+'\n'); s.p.stdin.flush()
        end=time.time()+4
        while time.time()<end and select.select([s.p.stdout],[],[],max(0,end-time.time()))[0]:
            r=json.loads(s.p.stdout.readline())
            if 'result' in r: return False
            if 'waiting for the user' in r['params']['message']:
                s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',method='notifications/cancelled',params=dict(requestId=i)))+'\n'); s.p.stdin.flush(); s.p.stdout.readline(); return True
        return False
F=subprocess.Popen(['./out/fields'],stdout=open('out/f.log','w')); A=B=None
def area(): return ([l[5:].strip() for l in open('out/f.log') if l.startswith('area=')] or [''])[-1]
try:
    W=user.until(lambda:[w for w in json.loads(subprocess.check_output(['./vmouse','windows','fields'])) if w['title']=='vmouse-fields'][0]['window_id'])
    subprocess.run(['pbcopy'],input='사용자가 복사한 글',text=True); A=Srv('claude-code'); B=Srv('codex-mcp-client')
    A('type',window_id=W,find='name',text='에이전트 글',replace=True); A('key',window_id=W,find='name',key='a',modifiers=['cmd'])
    r=A('key',window_id=W,find='name',key='c',modifiers=['cmd'])
    ok('⌘C 는 AI 전용 클립보드로 간다','own clipboard' in r and '에이전트 글' in r,r); ok('⌘C 뒤에도 사용자의 클립보드는 그대로',clip()=='사용자가 복사한 글',clip())
    r=A('key',window_id=W,find='memo',key='v',modifiers=['cmd']); time.sleep(.5)
    ok('⌘V 는 AI 가 복사한 것을 넣는다',area().endswith('에이전트 글'),area()); ok('⌘V 뒤에도 사용자의 클립보드는 그대로',clip()=='사용자가 복사한 글',clip())
    ok('다른 AI 는 이 AI 의 클립보드를 못 쓴다(사용자 것을 넣을지 묻는다)',B.asks('key',window_id=W,find='memo',key='v',modifiers=['cmd']))
    A('type',window_id=W,find='name',text='메뉴로 복사',replace=True); A('key',window_id=W,find='name',key='a',modifiers=['cmd'])
    r=A('click',window_id=W,menu=['Edit','Copy']); ok('메뉴의 Copy 도 AI 전용 클립보드로 간다','메뉴로 복사' in r and clip()=='사용자가 복사한 글',r+' / '+clip())
    r=A('key',window_id=W,find='name',key='x',modifiers=['cmd']); ok('⌘X 도 그렇다(글 칸은 묻지 않는다)','own clipboard' in r and clip()=='사용자가 복사한 글',r)
    h=A('history'); ok('기록에 어느 AI 인지 남는다','claude-code' in h and 'codex' not in h.split('claude-code')[0][-5:],h[-300:])
finally:
    for s in (A,B):
        if s: s.p.kill()
    F.kill()
print('실패:', ', '.join(fails) if fails else '없음'); sys.exit(1 if fails else 0)
