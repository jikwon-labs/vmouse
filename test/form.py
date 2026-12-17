# 켜져 있는 어사이드에 test/form.html 을 새 탭으로 열고 체크박스, 선택 상자, 슬라이더, 입력칸을 확인한 뒤 탭을 닫는다.
import json,subprocess,time,os,re,user
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); fails=[]
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']['content'][0]['text']
def ok(n,c,i=''): print('통과' if c else '실패',n,i); c or fails.append(n)
def line(q,role): return next((l for l in tool('read',window_id=W,query=q).split('\n') if role in l),'')
def num(l): return int(l.split(']')[0][1:])
subprocess.run(['open','-g','-a','Aside','test/form.html']); time.sleep(2)
W=user.until(lambda:next(w['window_id'] for w in json.loads(tool('windows',app='vm form')) if w['layer']==0))
try:
    ok('켜진 상태 읽기','value="1' in line('check two','CheckBox')); ok('꺼진 상태 읽기','value="0' in line('check one','CheckBox'))
    tool('click',element=num(line('check one','CheckBox'))); ok('체크하기','value="1' in line('check one','CheckBox'))
    for t in ('Two','Three'):
        tool('steps',window_id=W,steps=[dict(action='click',element=num(line('select','PopUp'))),dict(action='click',find=t,role='MenuItem')]); time.sleep(.3); ok('선택 상자 '+t,f'value="{t}"' in line('select','PopUp'))
    x,y=map(int,re.search(r'at (\d+),(\d+)',line('range','Slider')).groups())
    for b,lo,hi in ((x+120,76,84),(x-150,8,16)):   # 슬라이더의 접근성 값은 한 박자 늦으므로 페이지가 받은 값으로 본다
        tool('drag',window_id=W,path=[[x,y],[b,y]]); time.sleep(.3); n=int(re.search(r'range now (\d+)',line('range now','StaticText')).group(1)); ok('슬라이더 끌기',lo<=n<=hi,n)
    ok('라벨에는 입력하지 않기','label' in tool('type',element=num(line('city','StaticText')),text='x'))
    # 추천 목록이 펼쳐지면 초점이 목록에 있다고 나온다. 그래도 이어서 입력하고 키를 칠 수 있어야 한다
    r=tool('type',element=num(line('city','ComboBox')),text='부산'); ok('추천 목록이 달린 입력칸','부산' in r,r[:150]); r=tool('type',window_id=W,text=' 바다'); ok('이어서 입력','부산 바다' in r,r[:150])
    r=tool('type',element=num(line('city','ComboBox')),text='Se',replace=True); r+=tool('key',window_id=W,key='end'); ok('목록이 떠 있을 때 키 치기','pressed' in r,r[:200])
finally:
    if 'vm form |' in tool('read',window_id=W,query='zzz'): tool('key',window_id=W,key='w',modifiers=['cmd'])
    S.stdin.close(); S.wait()
print('실패:',fails or '없음')
