# 접근성으로 읽고 누르기 + 수락/거절 버튼. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,shutil,threading,queue
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
shutil.copy('vmouse','out/vmouse-copy')   # 이름만 다른 실제 판. 자기 창 막기(이름 검사)를 비켜 가서 '사람 클릭만' 검사를 따로 본다
log=open('out/a.log','w'); T=subprocess.Popen(['./out/target','front'],stdout=log); time.sleep(1.5)
fails=[]
def ok(name,cond,info=''): print(('통과' if cond else '실패'),name,info); cond or fails.append(name)
def seen(s): return sum(l.startswith(s) for l in open('out/a.log'))
class Srv:
    def __init__(s,b):
        s.p=subprocess.Popen([b,'mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); s.n=0; s.q=queue.Queue()
        threading.Thread(target=lambda:[s.q.put(json.loads(l)) for l in s.p.stdout],daemon=True).start()
    def send(s,m,p,i=True):
        s.n+=i; s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',method=m,params=p,**({'id':s.n} if i else {})))+'\n'); s.p.stdin.flush()
    def get(s,t=15): return s.q.get(timeout=t)['result']
    def start(s,t,**a): s.send('tools/call',dict(name=t,arguments=a))
    def tool(s,t,**a): s.start(t,**a); return s.get()
def txt(r): return r['content'][0]['text']
def panel(app):
    time.sleep(.9)   # 수락/거절 창
    for _ in range(40):
        for w in json.loads(subprocess.check_output(['./vmouse','windows',app])):
            if 48<=w['width']<=50 and 25<=w['height']<=27: return w
        time.sleep(.1)
def press(w,x): return subprocess.run(['./vmouse','click',str(w['window_id']),str(x),'12'],capture_output=True,text=True)
def elem(s,W,q): return int(txt(s.tool('read',window_id=W,query=q)).split('\n')[1].split(']')[0][1:])
S=Srv('./out/vmouse-testing'); R=Srv('./out/vmouse-copy')
try:
    W=[w for w in json.loads(txt(S.tool('windows',app='vmouse-target'))) if w['title']=='vmouse-target'][0]['window_id']
    print(txt(S.tool('read',window_id=W)))
    e=elem(S,W,'Press'); S.tool('click',element=e); time.sleep(.3); ok('번호로 버튼 누르기',seen('button-pressed')==1)
    S.tool('click',element=e,button='right'); time.sleep(.5)
    M=[w for w in json.loads(txt(S.tool('windows',app='target'))) if w['layer']>0]
    if M:
        r=txt(S.tool('read',window_id=M[0]['window_id'])); print(r); i=[l for l in r.split('\n') if '"Two"' in l]
        if i: S.tool('click',element=int(i[0].split(']')[0][1:])); time.sleep(.6)
    ok('우클릭 메뉴를 읽고 고르기',seen('menu-picked Two')==1)
    d=elem(S,W,'삭제')
    S.start('click',element=d); p=panel('vmouse-testing'); ok('위험한 이름이면 저절로 묻기',bool(p) and seen('delete-pressed')==0)
    subprocess.run(['screencapture','-x','-R%d,%d,460,130'%(p['x']-300,p['y']-50),'out/ask.png'])
    press(p,35); r=S.get(); time.sleep(.3); ok('거절하면 안 누르기',r.get('isError') and seen('delete-pressed')==0,txt(r))
    S.start('click',element=d); press(panel('vmouse-testing'),13); r=S.get(); time.sleep(.3); ok('허용하면 누르기',seen('delete-pressed')==1,txt(r))
    S.start('click',window_id=W,x=210,y=68); p=panel('vmouse-testing'); ok('좌표로 눌러도 묻기',bool(p)); press(p,35); S.get()
    S.start('click',element=e,ask='팀 전체에 메일을 보낼까요?'); p=panel('vmouse-testing'); ok('ask 를 주면 묻기',bool(p))
    subprocess.run(['screencapture','-x','-R%d,%d,460,130'%(p['x']-300,p['y']-50),'out/ask2.png'])
    S.send('notifications/cancelled',{'requestId':S.n},False); r=S.get(); time.sleep(.3); ok('취소하면 안 누르기',r.get('isError') and seen('button-pressed')==1 and panel('none-such') is None)
    # 실제 판: 프로그램이 만든 클릭으로는 허용할 수 없어야 한다
    d=elem(R,W,'삭제'); R.start('click',element=d); p=panel('vmouse-copy'); press(p,13); time.sleep(1)
    ok('프로그램 클릭으로는 허용 안 됨',R.q.empty() and seen('delete-pressed')==1)
    r=subprocess.run(['./vmouse','read',str(p['window_id'])],capture_output=True,text=True).stdout; ok('접근성으로도 버튼이 안 잡힘','수락' not in r and 'Button' not in r)
    R.send('notifications/cancelled',{'requestId':R.n},False); R.get()
    T.kill(); time.sleep(.5); r=S.tool('click',element=e); ok('사라진 요소는 오류',r.get('isError'),txt(r))
finally:
    T.kill(); S.p.kill(); R.p.kill()
print('실패:',fails or '없음')
