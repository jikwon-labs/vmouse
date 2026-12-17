# 허락 범위, 터미널 막기, 타이핑 중 기다리기, 여러 AI, 메뉴 막대, 긴 목록 찾기, 확대 캡처. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,tempfile,threading,shutil,base64,struct
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]
CFT=os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app')
def ok(n,c,i=''): print('통과' if c else '실패',n,i); c or fails.append(n)
class Srv:
    def __init__(s,b): s.p=subprocess.Popen([b,'mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    def raw(s,t,**a): s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); s.p.stdin.flush(); return json.loads(s.p.stdout.readline())['result']
    def t(s,t,**a): return '\n'.join(c.get('text','') for c in s.raw(t,**a)['content'])
wins=lambda q:json.loads(subprocess.check_output(['./vmouse','windows',q]))
prof=os.path.abspath(tempfile.mkdtemp(dir='out')); flag='out/typing'
if os.path.exists(flag): os.remove(flag)
subprocess.run(['open','-g','-n','-a',CFT,'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=820,520','--window-position=150,150','--app=file://'+os.path.abspath('test/safety.html')]); time.sleep(5)
S=Srv('./out/vmouse-testing')
try:
    W=[w for w in json.loads(S.t('windows',app='safety-page')) if w['height']>200][0]['window_id']; S.t('read',window_id=W)
    log=lambda:[l for l in S.t('read',window_id=W,query='로그:').split('\n') if '로그:' in l][-1].split('로그:')[-1]
    def asks(t,early=False,**a):   # 물으면 거절하고 True
        while any(48<=w['width']<=50 for w in wins('vmouse-testing')): time.sleep(.05)   # 앞 질문이 사라질 때까지
        res=[]; th=threading.Thread(target=lambda:res.append(S.t(t,**a))); th.start(); p=[]
        for _ in range(40):
            if not th.is_alive(): return False
            p=[w for w in wins('vmouse-testing') if 48<=w['width']<=50]
            if p: break
            time.sleep(.05)
        if early: subprocess.run(['./vmouse','click',str(p[0]['window_id']),'13','12']); time.sleep(.2); early=th.is_alive(); ok('뜨자마자 눌린 클릭은 무시',early)
        time.sleep(.7); subprocess.run(['./vmouse','click',str(p[0]['window_id']),'35','12']); th.join(5); return 'denied' in res[0]
    for n in ('보내기','지금 작성한 내용을 선택한 팀원 모두에게 이메일로 바로 보내기','채팅방 나가기','구독하기','저장 안 함','충전하기','동의하고 계속'): ok('묻기: '+n[:14],asks('click',early=n=='보내기',window_id=W,find=n,role='Button'))
    ok('거절했으니 아무것도 안 눌림',log().split('"')[0].strip()=='',log()[:40])
    for n in ('구독자 목록','확인','전체 화면 나가기'): ok('안 묻기: '+n,not asks('click',window_id=W,find=n,role='Button'))
    el=lambda q:int([l for l in S.t('read',window_id=W,query=q).split('\n') if f'Button "{q}"' in l][0].split(']')[0][1:])
    ok('휴지통에 놓기는 묻기',asks('drag',from_element=el('문서'),to_element=el('휴지통')) and '놓임' not in log())
    xy=lambda q:[int(v) for v in [l for l in S.t('read',window_id=W,query=q).split('\n') if f'Button "{q}"' in l][0].split(' at ')[1].split()[0].split(',')]
    ok('좌표로 끌어도 묻기',asks('drag',window_id=W,path=[xy('문서'),xy('휴지통')]))
    for q in ('터미널 1, zsh','셸'): r=S.t('type',window_id=W,find=q,text='ls'); ok('터미널 입력 막기: '+q,'terminals' in r,r[:60])
    r=S.t('type',window_id=W,find='메모',text='ls'); ok('보통 칸은 입력',"says \"ls\"" in r,r[:60])
    # 사용자가 타이핑 중이면 기다렸다 누르고, 계속 치면 누르지 않는다
    n=log().count('확인'); open(flag,'w').close(); threading.Timer(1.5,lambda:os.remove(flag)).start(); t=time.time(); S.t('click',window_id=W,find='확인'); d=time.time()-t; time.sleep(.5); ok('타이핑이 멈추면 누르기',d>1.2 and log().count('확인')==n+1,f'{d:.1f}s')
    open(flag,'w').close(); r=S.t('click',window_id=W,find='확인'); os.remove(flag); ok('계속 타이핑하면 안 누르기','user is typing' in r and log().count('확인')==n+1,r[:60])
    # 확대 캡처
    c=S.raw('screenshot',window_id=W,region=[0,30,200,100])['content']; d=base64.b64decode(c[1]['data']); ok('확대 캡처',struct.unpack('>II',d[16:24])==(600,300),c[0]['text'][:80])
finally:
    S.p.kill(); subprocess.run(['pkill','-f','user-data-dir='+prof]); os.path.exists(flag) and os.remove(flag); time.sleep(1); shutil.rmtree(prof,ignore_errors=True)
# 여러 AI 가 동시에
subprocess.run(['open','-g','-a','Calculator']); time.sleep(1.5); N=list('98765')+['곱하기']+list('4321')+['빼기']+list('1000')+['등호']; A=[Srv('./out/vmouse-testing') for _ in range(3)]; out=[]
A[0].t('key',app='계산기',key='esc',count=3)
f=lambda s:out.append(s.t('steps',app='계산기',then_read='StaticText',steps=[dict(action='key',key='esc'),dict(action='click',names=N)]))
th=[threading.Thread(target=f,args=(s,)) for s in A]; [x.start() for x in th]; [x.join() for x in th]
ok('세 AI 가 같은 앱을 동시에',all('426,762,565' in o for o in out),[o[-40:] for o in out if '426,762,565' not in o]); ok('다른 AI 가 썼다고 알려 주기',sum('another AI used' in o for o in out)>=2)
# 메뉴 막대
s=A[0]; r=s.t('read',app='계산기'); ok('메뉴 항목 알려 주기','menu bar items for menu' in r and '천 단위' in r,r[-160:])
front=lambda:subprocess.run(['lsappinfo','front'],capture_output=True,text=True).stdout; f0=front()
hide='천 단위 구분 표시 가리기' in r; a,b=('천 단위 구분 표시 가리기','천 단위 구분 표시 보기') if hide else ('천 단위 구분 표시 보기','천 단위 구분 표시 가리기')
r=s.t('steps',app='계산기',then_read='StaticText',steps=[dict(action='click',menu=['보기',a])]); ok('메뉴로만 되는 일',('426,762,565' in r)!=hide,r[-60:])
m=[x.strip() for x in s.t('read',app='계산기').split('menu:')[-1].split(';') if '천 단위' in x]; r=s.t('click',app='계산기',menu=[x.strip() for x in m[0].split('>')]); ok('메뉴 되돌리기','chose menu' in r and '426,762,565' in s.t('read',app='계산기',query='StaticText'),m)
ok('앞에 있던 앱은 그대로',front()==f0); r=s.t('click',app='계산기',menu=['보기','없는 항목']); ok('없는 메뉴는 목록 주기','there are' in r and '공학용' in r,r[:80])
# 긴 목록에서 찾기(Finder 창이 열려 있을 때만)
F=[w for w in wins('Finder') if w['layer']==0 and w['height']>200]
if F: t=time.time(); s.t('read',window_id=F[0]['window_id'],query='없는이름zz'); d=time.time()-t; ok('Finder 에서 찾기 2초 안',d<2,f'{d:.2f}s')
[x.p.kill() for x in A]
print('실패:',fails or '없음')
