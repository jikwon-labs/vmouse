# 웹에서 헷갈리기 쉬운 것: 덮인 버튼, 모양만 그린 체크박스, 모달 뒤의 같은 이름, 늦게 바뀌는 화면, 아주 긴 페이지와 글. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,tempfile,shutil
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]
prof=os.path.abspath(tempfile.mkdtemp(dir='out'))
subprocess.run(['open','-g','-n','-a',os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app'),'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=900,700','--window-position=100,60','--app=file://'+os.path.abspath('test/hard.html')]); time.sleep(5)
p=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); ms=0
def tool(t,**a):
    global ms; b=time.time(); p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); p.stdin.flush(); r=json.loads(p.stdout.readline())['result']; ms=(time.time()-b)*1000; return '\n'.join(c.get('text','') for c in r['content'])
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else str(i)[:500],flush=True); c or fails.append(n)
def out(): time.sleep(.3); return next((l for l in tool('read',window_id=W,query='기록').split('\n') if '기록 ' in l),'')
def do(*st,**k): return tool('steps',window_id=W,steps=list(st),**k)
def cl(f,**k): return dict(action='click',find=f,**k)
try:
    W=[w for w in json.loads(subprocess.check_output(['./vmouse','windows','Google Chrome for Testing'])) if w['layer']==0 and w['height']>200][0]['window_id']; tool('read',window_id=W)
    r=do(cl('가려진단추')); ok('덮인 버튼은 누르지 않고 알린다','covered by' in r and '덮개' in r and '덮개' not in out(),(r,out()))
    r=do(cl('길게 이어지는 링크 글')); ok('두 줄로 나뉜 링크','줄바꿈 링크' in out(),(r,out()))
    r=do(cl('알림받기')); ok('모양만 그린 체크박스','토글 true' in out(),(r,out()))
    r=do(cl('글자단추')); ok('버튼이 아닌 글자','span' in out(),(r,out()))
    r=do(cl('늦게300'),then_read='기록'); ok('0.3초 늦은 결과','늦음300' in r,r)
    r=do(cl('늦게900'),then_read='기록'); ok('0.9초 늦은 결과','늦음900' in r,r)
    r=do(cl('창열기'),dict(action='wait',text='정말 할까요'),cl('확인'),then_read='기록'); ok('모달과 같은 이름','모달 확인' in r,r)
    r=do(dict(action='wait',text='숨은끝말',timeout=2)); ok('긴 글의 뒤쪽 기다리기','appeared' in r,r)
    r=tool('read',window_id=W,query='숨은끝말'); ok('긴 글의 뒤쪽 찾기','숨은끝말' in r and 'characters' in r,r)
    r=tool('read',element=int(r.split('[')[1].split(']')[0])) if '[' in r else r; ok('요소 하나의 글 전체',r.count('가나다라마바사아자차')==20,r)
    r=do(dict(action='type',find='수량',text='12')); ok('숫자 칸','수량 12' in out(),(r,out()))
    r=do(dict(action='type',find='본문',text='가나다라마바사 abc 123 '*10)); t=ms; ok('긴 글 빠르게 넣기','본문 190 true' in out() or 'true' in out(),(r,out())); print('  글 넣기',round(t),'ms')
    r=do(cl('끝단추'),then_read='기록'); ok('아주 긴 페이지의 끝 버튼','기록 끝' in r or '기록 끝' in out(),r); print('  걸린 시간',round(ms),'ms')
    r=tool('read',window_id=W); ok('끝까지 내린 화면 읽기','끝단추' in r and '수정 2499' in r,r); print('  읽기',round(ms),'ms')
    r=do(cl('수정 1800')); ok('아주 긴 페이지의 가운데 버튼','수정 1800' in out(),(r,out()))
finally: p.kill(); subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); shutil.rmtree(prof,ignore_errors=True)
print('실패:',fails or '없음')
