# 웹 버튼 20개를 잇달아 20번 누르고, 페이지가 받은 순서가 보낸 순서와 같은지 본다. BIN 으로 다른 판을 시험할 수 있다.
import json,subprocess,time,os,random,tempfile
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..')
prof=os.path.abspath(tempfile.mkdtemp(dir='out'))
subprocess.run(['open','-g','-n','-a',os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app'),'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=700,500','--window-position=150,150','--app=file://'+os.path.abspath('test/keys.html')]); time.sleep(5)
S=subprocess.Popen([os.environ.get('BIN','./vmouse'),'mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True)
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']['content']
random.seed(9); good=0; T=[]
try:
    W=[w for w in json.loads(tool('windows',app='keys-page')[0]['text']) if w['height']>200][0]['window_id']
    for _ in range(20):
        q=[random.randrange(10) for _ in range(20)]; t=time.time()
        r=tool('steps',window_id=W,then_read='seq',steps=[dict(action='click',names=['비우기']+[f'키{i}' for i in q])])[-1]['text']; T.append(time.time()-t)
        good+='seq '+''.join(map(str,q))+'"' in r; time.sleep(.3)
finally: S.kill(); subprocess.run(['pkill','-f','user-data-dir='+prof])
print('통과' if good==20 else '실패','웹 버튼 잇달아 누르기',f'{good}/20',f'가운데 {sorted(T)[10]:.2f}s')
