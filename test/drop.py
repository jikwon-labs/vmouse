# 드롭다운이 펼쳐진 채로 있는지, 펼친 뒤 허락을 받아도 고르는지, 이름이 같은 버튼을 줄로 구분하는지 본다. ./build.sh test 뒤에 실행한다. 시험용 크롬이 잠깐 앞으로 나온다.
import json,subprocess,time,os,tempfile,shutil,threading,ctypes,user
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); fails=[]; CH='Google Chrome for Testing'
CFT=os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/'+CH+'.app')
data=os.path.abspath(tempfile.mkdtemp(dir='out')); prof=os.path.abspath(tempfile.mkdtemp(dir='out'))
A=ctypes.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices').CGEventSourceSecondsSinceLastEventType; A.restype=ctypes.c_double; A.argtypes=[ctypes.c_int32,ctypes.c_uint32]
human=lambda:min(A(1,k) for k in (1,3,10))   # 사람이 마지막으로 누르거나 친 뒤 지난 초. 사람이 다른 곳을 누르면 메뉴는 원래 닫힌다
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else i,flush=True); c or fails.append(n)
class Srv:
    def __init__(s): s.p=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,env={**os.environ,'VMOUSE_DATA':data})
    def t(s,t,**a): s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); s.p.stdin.flush(); return '\n'.join(c.get('text','') for c in json.loads(s.p.stdout.readline())['result']['content'])
    def end(s): s.p.stdin.close(); s.p.wait()
wins=lambda q:json.loads(subprocess.check_output(['./vmouse','windows',q])); menus=lambda:[w for w in wins(CH) if w['layer']>0]; pills=lambda:[w for w in wins('vmouse-testing') if 48<=w['width']<=50]
subprocess.run(['open','-g','-n','-a',CFT,'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=760,640','--window-position=150,150','--app=file://'+os.path.abspath('test/drop.html')]); time.sleep(5)
S=U=None
try:
    W=user.until(lambda:[w for w in wins(CH) if w['layer']==0 and w['height']>200][0]['window_id']); U=user.up()
    # 새 서버는 창이 깨어 있는지 몰라 준비 클릭을 보낸다. 그 클릭이 늦게 처리되면서 펼친 목록을 닫던 결함
    good=n=tries=0
    while n<5 and tries<15:
        tries+=1
        if S: S.end()
        S=Srv(); t=time.time(); want=('판매가능','판매중지')[tries%2]; r=S.t('steps',window_id=W,steps=[dict(action='click',find='판매설정',role='PopUpButton'),dict(action='click',find=want,role='MenuItem'),dict(action='wait',text='값 '+want,timeout=2)]); up='all 3 steps' in r
        if human()>time.time()-t+.3 or up: n+=1; good+=up
        if not up: print('  ',r[:200].replace('\n',' '))
        time.sleep(.3)
    ok('새로 깨운 창에서 드롭다운 고르기',n==5 and good==5,f'{good}/{n}')
    r=S.t('click',window_id=W,find='판매설정',role='PopUpButton'); ok('펼친 채로 두지 않고 항목 알려 주기',not menus() and '"상품 삭제"' in r,(len(menus()),r[:300]))
    S.end(); S=Srv(); t=time.time(); S.t('click',window_id=W,find='분류 열기'); d=time.time()-t; time.sleep(1.3); ok('페이지가 만든 목록도 그대로','"의류"' in S.t('read',window_id=W,query='의류'))
    print('   첫 클릭',round(d,2),'초'); t=time.time(); S.t('click',window_id=W,find='의류'); print('   다음 클릭',round(time.time()-t,2),'초')
    S.end(); S=Srv(); r=S.t('steps',window_id=W,steps=[dict(action='click',find='판매설정',role='PopUpButton'),dict(action='click',find='판매가능',role='MenuItem'),dict(action='wait',text='값 판매가능',timeout=3)]); ok('펼치고 고르기','all 3 steps' in r,r[:200])
    # 묻는 동안에는 목록을 닫아 두고, 수락하면 다시 펼쳐 고른다
    for ask,item in ((dict(ask='판매중지로 바꿀까요?'),'판매중지'),({},'상품 삭제')):
        res=[]; th=threading.Thread(target=lambda:res.append(S.t('steps',window_id=W,steps=[dict(action='click',find='판매설정',role='PopUpButton'),dict(action='click',find=item,role='MenuItem',**ask),dict(action='wait',text='값 '+item,timeout=3)]))); th.start()
        for _ in range(100):
            if pills(): break
            time.sleep(.05)
        time.sleep(.75); shut=not menus(); p=pills()
        if p: subprocess.run(['./vmouse','click',str(p[0]['window_id']),'13','12'],capture_output=True)
        th.join(); ok(f'묻는 동안 닫아 두고 {item} 고르기',bool(p) and shut and 'all 3 steps' in res[0],(len(p),shut,res[0][:250]))
    # 이름이 같은 버튼
    log=lambda:S.t('read',window_id=W,query='로그'); ids=lambda q:[int(l[1:].split(']')[0]) for l in S.t('read',window_id=W,query=q).split('\n') if 'web Button "'+q+'"' in l]
    r=S.t('click',window_id=W,find='수정'); ok('이름이 여럿이면 안 누르고 알려 주기','3 elements match' in r and 'near' in r,r[:200])
    for near,q,want in (('모자','수정','표 모자'),('양말','수정','표 양말"'),('양말 세트','수정','표 양말 세트'),('파란 컵','담기','카드 파랑')):
        r=S.t('click',window_id=W,find=q,near=near); time.sleep(.3); ok(f'{near} 줄의 {q}',want in log(),(r[:200],log()))
    ok('없는 줄은 안 누르기','in the same row as' in S.t('click',window_id=W,find='수정',near='장갑'))
    for q,k,near,other,want in (('수정',1,'양말 세트','모자','표 모자'),('담기',0,'빨간 컵','파란 컵','카드 파랑')):
        e=ids(q); t=time.time(); S.t('click',element=e[k]); d=time.time()-t; r=S.t('routine',do='save',name=q,inputs={'이름':near}); ok(f'번호로 누른 {q}: 줄까지 저장','saved' in r,r); print('   누르는 데',round(d,2),'초')
        r=S.t('routine',do='run',name=q,inputs={'이름':other}); time.sleep(.3); ok(f'다시 하기: 다른 줄의 {q}','finished' in r and want in log(),(r[:200],log()))
    S.t('click',element=ids('같음')[1]); r=S.t('routine',do='save',name='같음'); ok('구분할 수 없으면 저장 거절','tells it apart' in r,r)
finally:
    if S: S.end()
    if U: U.kill()
    subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); shutil.rmtree(prof,ignore_errors=True); shutil.rmtree(data,ignore_errors=True)
print('실패:',fails or '없음')
