# 저장해 두고 다시 하기, 앱 규칙, 한 일 기록. ./build.sh test 뒤에 실행한다. 실제 규칙과 기록은 건드리지 않는다.
import json,subprocess,time,os,tempfile,threading,shutil,stat,glob
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); fails=[]; BIN='./out/vmouse-testing'
CFT=os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app'); CH='Google Chrome for Testing'
data=os.path.abspath(tempfile.mkdtemp(dir='out')); prof=os.path.abspath(tempfile.mkdtemp(dir='out')); env={**os.environ,'VMOUSE_DATA':data}
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else i,flush=True); c or fails.append(n)
class Srv:
    def __init__(s,who):
        s.p=subprocess.Popen([BIN,'mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,env=env); s.rpc('initialize',clientInfo=dict(name=who))
    def rpc(s,m,**p): s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method=m,params=p))+'\n'); s.p.stdin.flush(); return json.loads(s.p.stdout.readline())['result']
    def t(s,t,**a): return '\n'.join(c.get('text','') for c in s.rpc('tools/call',name=t,arguments=a)['content'])
wins=lambda q:json.loads(subprocess.check_output(['./vmouse','windows',q])); pills=lambda:[w for w in wins('vmouse-testing') if 48<=w['width']<=50]
def during(f,yes):   # 묻는 동안 사람처럼 답한다. (결과, 물은 횟수)
    while pills(): time.sleep(.05)
    res=[]; n=0; th=threading.Thread(target=lambda:res.append(f())); th.start()
    while th.is_alive():
        p=pills()
        if p: n+=1; time.sleep(.75); subprocess.run(['./vmouse','click',str(p[0]['window_id']),'13' if yes else '35','12'],capture_output=True); [time.sleep(.05) for _ in range(40) if any(x['window_id']==p[0]['window_id'] for x in pills())]
        time.sleep(.05)
    return res[0],n
def cli(*a): r=subprocess.run([BIN,*a],capture_output=True,text=True,env=env); return r.stdout+r.stderr
def page(u): subprocess.run(['open','-g','-n','-a',CFT,'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=820,520','--window-position=150,150','--app=file://'+os.path.abspath(u)]); time.sleep(5)
S=Srv('시험 AI'); calc=lambda:S.t('read',app='계산기',query='StaticText')
try:
    subprocess.run(['open','-g','-a','Calculator']); time.sleep(1.5)
    # 저장하고 다시 하기
    ok('한 일이 없으면 저장 안 함','nothing has been done' in S.t('routine',do='save',name='곱하기'))
    r=S.t('steps',app='계산기',then_read='StaticText',steps=[dict(action='key',key='esc',count=2),dict(action='click',names=['1','2','곱하기','1','2','등호'])])
    r=S.t('routine',do='save',name='열두 곱하기 열둘',expect='144'); ok('방금 한 일 저장','saved the routine' in r,r)
    S.t('steps',app='계산기',steps=[dict(action='key',key='esc',count=2),dict(action='click',names=['9'])]); t=time.time(); r=S.t('routine',do='run',name='열두 곱하기 열둘'); ok('AI 가 다시 하기','finished' in r and 'value="144"' in r,r); print('   걸린 시간',round(time.time()-t,2))
    S.t('steps',app='계산기',steps=[dict(action='key',key='esc',count=2),dict(action='click',names=['9'])]); t=time.time(); r=cli('run','열두 곱하기 열둘'); ok('명령줄로 AI 없이 다시 하기','finished' in r and 'value="144"' in r,r); print('   걸린 시간',round(time.time()-t,2))
    r=S.t('routine',do='list'); ok('목록','열두 곱하기 열둘: 계산기에서' in r,r)
    el=[l for l in S.t('read',app='계산기',query='Button').split('\n') if '"7"' in l][0]; S.t('click',element=int(el[1:].split(']')[0])); r=S.t('routine',do='save',name='번호'); ok('번호로 누른 것도 이름으로 저장','saved' in r and '"find" : "7"' in open(data+'/routines/번호.json').read(),r)
    W=[w for w in wins('계산기') if w['height']>200][0]['window_id']; S.t('click',window_id=W,x=100,y=60); r=S.t('routine',do='save',name='좌표'); ok('좌표는 저장 거절','uses x and y' in r,r)
    r=S.t('routine',do='save',name='없는 버튼',blocks=[dict(app='계산기',steps=[dict(action='key',key='esc'),dict(action='click',find='없는것')])]); t=time.time(); r=S.t('routine',do='run',name='없는 버튼'); ok('화면이 다르면 멈추고 알려 주기','stopped in part 1 of 1' in r and 'The window now' in r and time.time()-t<12,r[:200])
    ok('이상한 이름 거절','routine name must' in S.t('routine',do='save',name='../밖')); ok('지우기는 휴지통으로','Trash' in S.t('routine',do='delete',name='없는 버튼') and not os.path.exists(data+'/routines/없는 버튼.json'))
    # 매번 다른 값, 허락, 사이트 확인
    page('test/safety.html')
    S.t('steps',app=CH,steps=[dict(action='type',find='메모',text='첫번째',replace=True)]); r=S.t('routine',do='save',name='메모',inputs={'내용':'첫번째'}); ok('값 자리 만들기','inputs: 내용' in r,r)
    ok('값이 없으면 시작 안 함','missing inputs: 내용' in S.t('routine',do='run',name='메모')); r=S.t('routine',do='run',name='메모',inputs={'내용':'두번째 {{내용}}'}); ok('다른 값으로 다시 하기','두번째 {{내용}}' in S.t('read',app=CH,query='메모'),r)
    r=S.t('routine',do='save',name='보내기',blocks=[dict(app=CH,steps=[dict(action='click',find='보내기',role='Button')])]); r,n=during(lambda:S.t('routine',do='run',name='보내기'),False); ok('다시 할 때도 허락받기',n==1 and 'denied' in r,(n,r[:100])); r,n=during(lambda:cli('run','보내기'),True); ok('명령줄도 화면에서 허락받기',n==1 and 'finished' in r and '짧은' in S.t('read',app=CH,query='로그'),(n,r))
    subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1.5); page('test/keys.html'); r=S.t('routine',do='run',name='메모',inputs={'내용':'x'}); ok('다른 페이지면 시작 안 함','Open' in r and 'safety.html first' in r,r[:200])
    # 앱 규칙
    r=S.t('rules',app='계산기',rule='ask'); ok('엄격하게는 바로',r=='계산기: 묻기',r)
    r,n=during(lambda:S.t('steps',app='계산기',steps=[dict(action='key',key='esc',count=2),dict(action='click',names=['5','6'])]),True); ok('묻기: 묶음에 한 번 묻기',n==1 and 'value="56"' in calc(),(n,r)); r,n=during(lambda:S.t('click',app='계산기',find='7'),False); ok('묻기: 거절하면 안 누르기',n==1 and 'value="56"' in calc(),(n,r))
    ok('묻기: 스크롤과 읽기는 안 묻기',during(calc,True)[1]==0); r=S.t('rules',app='Calculator',rule='look'); r=S.t('click',app='계산기',find='7'); ok('보기만: 읽히고 안 눌림','only lets vmouse look' in r and 'value="56"' in calc(),r)
    r=S.t('routine',do='run',name='열두 곱하기 열둘'); ok('저장한 작업도 규칙을 따름','only lets vmouse look' in r and 'value="56"' in calc(),r[:150]); w7=int([l for l in S.t('read',app='계산기',query='Button').split('\n') if '"7"' in l][0][1:].split(']')[0])
    r=S.t('steps',app=CH,steps=[dict(action='click',element=w7)]); ok('다른 앱 묶음에 섞어도 막기','only lets vmouse look' in r and 'value="56"' in calc(),r[:150])
    S.t('rules',app='계산기',rule='block'); a=[S.t('read',app='계산기'),S.t('screenshot',window_id=W),S.t('click',window_id=W,find='7'),S.t('click',element=w7),cli('read',str(W)),cli('click',str(W),'100','300')]; ok('금지: 읽기, 캡처, 누르기 모두',all('does not allow' in x or '규칙이' in x for x in a),[x[:80] for x in a])
    ok('금지: 창 제목도 숨김',all(w['title']=='' and w['rule']=='block' for w in json.loads(S.t('windows')) if w['app']=='계산기') and 'block' not in S.t('windows',app='zz없는제목')); subprocess.run(['osascript','-e','quit app "Calculator"']); time.sleep(1.5); S.t('steps',app='계산기',steps=[dict(action='click',find='7')]); time.sleep(1); ok('금지: 꺼진 앱을 열지 않음',not [w for w in wins('계산기') if w['layer']==0])
    r,n=during(lambda:S.t('rules',app='계산기',rule='default'),False); ok('풀기는 거절할 수 있음',n==1 and S.t('rules',app='계산기')=='계산기: 금지',(n,r)); r,n=during(lambda:cli('rules','계산기','기본'),True); ok('명령줄로 풀 때도 묻기',n==1 and S.t('rules',app='계산기')=='계산기: 기본',(n,r))
    open(data+'/rules.json','w').write('{깨짐'); r=S.t('read',app=CH); ok('규칙 파일이 깨지면 멈추기','rules file is broken' in r,r[:100]); os.remove(data+'/rules.json')
    # 기록
    h=S.t('history'); ok('기록: 누가 무엇을',"계산기 (시험 AI): ⎋" in h or '계산기 (시험 AI)' in h and "'등호' 누르기" in h,h[:600]); ok('기록: 허락과 거절','→ 거절' in h and '→ 수락' in h); ok('기록: 저장한 작업과 명령줄','(명령줄, 저장한 작업 "보내기")' in h); ok('기록: 앱 규칙으로 막음','앱 규칙으로 막음' in h)
    raw=open(glob.glob(data+'/log/*.jsonl')[0]).read(); ok('기록: 입력한 글은 없음','첫번째' not in raw and '두번째' not in raw and '글자 3개 입력' in raw); ok('기록: 나만 읽기',stat.S_IMODE(os.stat(glob.glob(data+'/log/*')[0]).st_mode)==0o600 and stat.S_IMODE(os.stat(data+'/log').st_mode)==0o700)
    open(data+'/log/2020-01-01.jsonl','w').write('{}\n'); cli('rules'); ok('기록: 30일 지난 것은 지움',not os.path.exists(data+'/log/2020-01-01.jsonl')); ok('명령줄에서 기록 보기',"시험 AI" in cli('log','1','계산기') and CH not in cli('log','1','계산기')); print('\n'.join(h.split('\n')[:6]))
finally:
    S.p.stdin.close(); S.p.wait(); subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); shutil.rmtree(prof,ignore_errors=True); shutil.rmtree(data,ignore_errors=True)
print('실패:',fails or '없음')
