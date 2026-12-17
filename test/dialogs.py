# 시트, 경고 창, 저장 창, 다른 창에 가려진 위험한 버튼, 줄이 많은 목록, 숨긴 앱. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,threading
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]
class S:
    def __init__(s): s.p=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    def __call__(s,t,**a): b=time.time(); s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); s.p.stdin.flush(); r=json.loads(s.p.stdout.readline())['result']; s.ms=(time.time()-b)*1000; return '\n'.join(c.get('text','') for c in r['content'])
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else str(i)[:400],flush=True); c or fails.append(n)
def asks(**a):  # 허락을 묻고 기다리면 참
    q=S(); t=threading.Thread(target=lambda:out.append(q('click',**a)),daemon=True); out=[]; threading.excepthook=lambda e:None; t.start(); t.join(3); w=t.is_alive(); q.p.kill(); time.sleep(.3); return w
LOG='out/dialogs.log'; app=subprocess.Popen(['./out/dialogs'],stdout=open(LOG,'w')); s=S()
def log(): return open(LOG).read().split('\n')[1:-1]
def last(): time.sleep(.4); return (log() or ['-'])[-1]
try:
    for _ in range(60):
        time.sleep(.2)
        if open(LOG).read().startswith('창'): break
    A=int(open(LOG).read().split('\n')[0].split()[1]); time.sleep(1)
    r=s('read',window_id=A); l=[l for l in r.split('\n') if 'Button "삭제"' in l][0]; x,y=map(int,l.split(' at ')[1].split()[0].split(','))
    ok('가려진 삭제는 이름으로 눌러도 묻기',asks(window_id=A,find='삭제') and not log(),log())
    ok('가려진 삭제는 좌표로 눌러도 묻기',asks(window_id=A,x=x,y=y) and not log(),log())
    r=s('click',window_id=A,find='누름'); ok('보통 버튼',last()=='누름',r)
    r=s('steps',window_id=A,steps=[dict(action='click',find='시트'),dict(action='type',find='새 이름',text='홍길동 ok'),dict(action='click',find='좋아요')]); ok('시트: 칸에 적고 누르기',last()=='시트=1000 홍길동 ok',(last(),r))
    s('click',window_id=A,find='시트'); time.sleep(.8); r=s('read',app='dialogs'); ok('앱 이름으로 읽으면 시트가 먼저 나온다','dialog is open' in r and 'dialog Button "좋아요"' in r,r)
    ok('시트의 위험한 버튼은 묻기',asks(app='dialogs',find='삭제') and log()[-1].startswith('시트=1000'),log())
    r=s('click',app='dialogs',find='누름'); ok('시트 뒤의 버튼은 누르지 않고 알린다','dialog' in r.lower() and log()[-1].startswith('시트=1000'),r)
    l=[l for l in s('read',window_id=A).split('\n') if 'dialog Button "취소"' in l][0]; x,y=map(int,l.split(' at ')[1].split()[0].split(',')); r=s('click',window_id=A,x=x,y=y); ok('시트를 좌표로 누르기',last()=='시트=1002 ',(last(),r))
    for k in range(5):  # 맥이 경고 창을 띄우는 층이 그때그때 달라 여러 번 본다
        r=s('steps',app='dialogs',steps=[dict(action='click',find='경고'),dict(action='click',find='네')]); good=last()=='경고=1000' and log().count('경고=1000')==k+1
        if not good: break
    ok('경고 창 한 번에 5번',good,(k,last(),r))
    r=s('steps',window_id=A,steps=[dict(action='click',find='시트'),dict(action='click',find='좋아요'),dict(action='click',find='경고'),dict(action='click',find='네')]); ok('시트에 답하고 바로 경고 창',log()[-2:]==['시트=1000 ','경고=1000'] if not time.sleep(.4) else 0,(log()[-2:],r))
    s('click',window_id=A,find='경고'); time.sleep(.8); r=s('read',app='dialogs'); ok('앱 이름으로 읽으면 경고 창이 보인다','"아니오"' in r,r)
    r=s('click',app='dialogs',find='아니오'); ok('경고 창 따로 누르기',last()=='경고=1001',(last(),r))
    s('click',window_id=A,find='다른 이름'); time.sleep(2); r=s('read',app='dialogs'); r=s('click',app='dialogs',find='취소' if '"취소"' in r else 'Cancel'); time.sleep(.6); ok('저장 창 취소',last()=='저장창=취소',(last(),r))
    r=s('steps',window_id=A,steps=[dict(action='click',find='파일 2500')]); ok('목록의 안 보이는 줄',last()=='줄=2500',(last(),r)); print('  걸린 시간',round(s.ms),'ms')
    s('read',window_id=A); s('read',window_id=A); print('  줄 3천 개 목록 읽기',round(s.ms),'ms'); ok('줄이 많은 목록 읽기',s.ms<150,s.ms)
    r=s('click',window_id=A,find='없는이름'); ok('없는 이름은 오래 안 걸린다','no control' in r and s.ms<12000,(s.ms,r))
finally: s.p.kill(); app.kill()
# 숨긴 앱은 포커스를 주지 않고 다시 보이게 한다
t=S()
try:
    t('read',app='Calculator'); subprocess.run(['./out/hide','com.apple.calculator']); time.sleep(1); r=t('read',app='Calculator'); ok('숨긴 앱','"7"' in r or 'Button "' in r,r); ok('숨긴 앱이 앞으로 나오지 않는다',subprocess.run(['./out/hide','front','com.apple.calculator']).returncode==1); ok('숨긴 앱은 3초 안에',t.ms<3000,t.ms)
finally: t.p.kill(); subprocess.run(['killall','Calculator'])
print('실패:',fails or '없음')
