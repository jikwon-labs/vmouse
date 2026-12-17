# 여러 동작을 한 번에 보내기. 계산기와, 켜져 있는 어사이드에 띄운 test/form.html 로 확인한다.
import json,subprocess,time,os,user
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); fails=[]
def raw(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']
def tool(t,**a): return '\n'.join(c.get('text','') for c in raw(t,**a)['content'])
def ok(n,c,i=''): print('통과' if c else '실패',n,i); c or fails.append(n)
def win(q): return user.until(lambda:next(w['window_id'] for w in json.loads(tool('windows',app=q)) if (w['app']==q or q=='vm form') and w['layer']==0 and w['height']>200))
B=lambda n:dict(action='click',find=n,role='Button')
subprocess.run(['open','-g','-a','Calculator']); time.sleep(1.5); W=win('계산기')
tool('key',window_id=W,key='esc',count=2)
t=time.time(); r=tool('steps',window_id=W,steps=[B(x) for x in ('1','2','곱하기','1','2','등호')],then_read='144'); ok('계산기 12 × 12','144"' in r.split('\n',1)[1] and 'value="144"' in r,f'{time.time()-t:.2f}s')
tool('key',window_id=W,key='esc',count=2)
r=tool('steps',window_id=W,steps=[B('7'),B('없는버튼'),B('8')]); ok('없는 버튼에서 멈추기','step 2 of 3' in r and 'Steps 1 to 1 were done' in r,r[:90].replace('\n',' '))
x=tool('read',window_id=W,query='StaticText'); ok('뒤 동작은 안 함','value="7"' in x)
ok('모르는 동작은 시작 전에 거절','nothing was done' in tool('steps',window_id=W,steps=[B('9'),dict(action='quit')]) and 'value="7"' in tool('read',window_id=W,query='StaticText'))
# 창 번호를 모르고 앱 이름만으로, 꺼져 있던 앱도 연다
front=lambda:subprocess.run(['lsappinfo','front'],capture_output=True,text=True).stdout
subprocess.run(['osascript','-e','quit app "Calculator"']); time.sleep(6); U=user.up()   # 동작 뒤 5초 안에 시험이 띄운 앱은 사용자가 연 것이 아니라서 되돌려진다
f0=front()
t=time.time(); r=tool('steps',app='계산기',then_read='StaticText',steps=[dict(action='click',names=['1','2','곱하기','1','2','등호'])]); ok('꺼진 앱을 이름으로 열어 누르기','value="144"' in r,f'{time.time()-t:.2f}s'); ok('앞에 있던 앱은 그대로',front()==f0); U.kill()
r=tool('steps',app='계산기',steps=[dict(action='click',names=['AC','9','×'])]); ok('없는 이름은 한 번에 알려 주기','Nothing was done' in r and 'Also not on screen: ×' in r and 'Button "곱하기"' in r,r[:150].replace('\n',' '))
r=tool('steps',app='계산기',then_read='',steps=[dict(action='click',names=['모드','공학용'])]); a='제곱근' in r; r=tool('steps',app='계산기',then_read='',steps=[dict(action='click',names=['모드','기본'])]); ok('메뉴를 펼쳐 고르기',a and '제곱근' not in r)
ok('닫힌 메뉴의 항목은 안 누르기','Nothing was done' in tool('steps',app='계산기',steps=[dict(action='click',find='공학용')]))
ok('없는 앱','no installed app' in tool('read',app='없는앱이름'))
subprocess.run(['open','-g','-a','Aside','test/form.html']); time.sleep(2); W=win('vm form')
try:
    t=time.time(); r=tool('steps',window_id=W,then_read='',steps=[dict(action='wait',text='range now'),dict(action='click',find='check one'),dict(action='click',find='radio two'),dict(action='click',find='select'),dict(action='click',find='Two',role='MenuItem'),dict(action='type',find='city',text='부산',replace=True)]+[B('hit')]*3)
    ok('웹 양식 한 번에',all(x in r for x in ('"check one" value="1"','"radio two" value="1','value="Two"','value="부산"','count 3')),f'{time.time()-t:.2f}s'); 
    if '웹 양식 한 번에' in fails: print(r[:3000])
    r=tool('click',window_id=W,find='check'); ok('이름이 여럿이면 묻기','2 elements match' in r,r[:80])
    r=tool('steps',window_id=W,steps=[dict(action='wait',text='안 나올 글',timeout=1),B('hit')]); ok('기다리다 안 나오면 멈추기','did not appear' in r and 'count 3' in tool('read',window_id=W,query='count'))
finally:
    if 'vm form |' in tool('read',window_id=W,query='zzz'): tool('key',window_id=W,key='w',modifiers=['cmd'])
    S.stdin.close(); S.wait()
print('실패:',fails or '없음')
