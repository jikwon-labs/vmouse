# 뒤에 있는 Chromium 창의 웹 요소를 접근성 번호로 누르기 + 질문 말풍선 그림. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,base64,tempfile
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
prof=tempfile.mkdtemp(dir='out'); prof=os.path.abspath(prof)
subprocess.run(['open','-g','-n','-a',os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app'),'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=700,600','--window-position=150,150','--app=file://'+os.path.abspath('test/web.html')]); time.sleep(5)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); fails=[]
def send(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush()
def get(): return json.loads(S.stdout.readline())['result']
def tool(t,**a): send(t,**a); return get()['content'][0]['text']
def wins(q): return json.loads(subprocess.check_output(['./vmouse','windows',q]))
def title(): return [w['title'] for w in json.loads(tool('windows',app='web-page'))]
def title_cli(): return [w['title'] for w in wins('Google Chrome for Testing')]
def ok(n,c,i=''): print('통과' if c else '실패',n,i); c or fails.append(n)
try:
    W=json.loads(tool('windows',app='web-page'))[0]['window_id']; print(tool('read',window_id=W))
    def el(q): return int([l for l in tool('read',window_id=W,query=q).split('\n') if 'web Button' in l or 'web Link' in l][0].split(']')[0][1:])
    for q,w in (('저장','저장'),('안쪽 글자','링크'),('맨 아래','아래')):
        r=tool('click',element=el(q)); time.sleep(.6); ok('웹 '+q,any(f'web-page {w} true' in x for x in title()),r)
    send('click',element=el('결제하기')); time.sleep(1.5)
    v=wins('vmouse-testing'); p=[w for w in v if 48<=w['width']<=50]; ok('웹 결제 버튼은 묻기',bool(p))
    for i,w in enumerate(v): subprocess.run(['./vmouse','shot',str(w['window_id']),f'out/sheet{i}.png']); print(i,w['x'],w['y'],w['width'],w['height'])
    subprocess.run(['./vmouse','click',str(p[0]['window_id']),'35','12']); r=get(); time.sleep(.4); ok('거절',r.get('isError') and not any('결제 true' in x for x in title()))
    # 여러 동작 중간의 위험한 버튼도 묻고, 거절하면 뒤 동작은 하지 않는다
    send('steps',window_id=W,steps=[dict(action='click',find='저장'),dict(action='click',find='결제하기'),dict(action='click',find='안쪽 글자 링크')]); time.sleep(2)
    p=[w for w in wins('vmouse-testing') if 48<=w['width']<=50]; ok('여러 동작 중간에도 묻기',bool(p) and any('저장' in x for x in title_cli()),(len(p),title_cli()))
    subprocess.run(['./vmouse','click',str(p[0]['window_id']),'35','12']); r=get(); time.sleep(.4); ok('거절하면 뒤 동작 안 함',r.get('isError') and 'not run' in r['content'][0]['text'] and any('저장' in x for x in title_cli()),r['content'][0]['text'][:80])
finally:
    S.kill(); subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); __import__('shutil').rmtree(prof,ignore_errors=True)
print('실패:',fails or '없음')
