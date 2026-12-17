# 크롬 창이 비활성이 된 뒤의 첫 클릭이 들어가는지 본다. 다른 앱을 앞으로 부르므로 화면이 잠깐 바뀐다.
import json,subprocess,time,os,tempfile,re
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
CFT=os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app')
f=subprocess.run('lsappinfo info -only bundleid $(lsappinfo front)',shell=True,capture_output=True,text=True).stdout; prev=f.split('"')[-2]
back=lambda:(subprocess.run(['open','-b',prev]),time.sleep(1))
N=int(os.environ.get('N','3')); good=0; total=0
for _ in range(N):
    prof=os.path.abspath(tempfile.mkdtemp(dir='out'))
    subprocess.run(['open','-g','-n','-a',CFT,'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=700,500','--window-position=150,150','--app=file://'+os.path.abspath('test/keys.html')]); time.sleep(5); back()
    S=subprocess.Popen([os.environ.get('BIN','./out/vmouse-testing'),'mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True)
    def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']['content']
    try:
        w=[w for w in json.loads(tool('windows',app='keys-page')[0]['text']) if w['height']>200][0]; W=w['window_id']; want=''
        def hit(i,why):
            global good,total,want
            want+=str(i); tool('click',window_id=W,find=f'키{i}'); time.sleep(.6); r=tool('read',window_id=W,query='seq')[0]['text']; got=(re.findall(r'seq (\d*)',r) or [''])[-1]; total+=1; good+=got==want
            if got!=want: print('  빠짐:',why,want,got); want=got
        hit(1,'막 띄운 뒤'); hit(2,'이어서')
        subprocess.run(['osascript','-l','JavaScript','-e',f'ObjC.import("AppKit"); $.NSRunningApplication.runningApplicationWithProcessIdentifier({w["pid"]}).activateWithOptions(3)'],capture_output=True); time.sleep(1); back(); hit(3,'앱을 오간 뒤'); hit(4,'이어서')
    finally: S.kill(); subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); __import__('shutil').rmtree(prof,ignore_errors=True); time.sleep(1)
print('통과' if good==total else '실패','비활성이 된 뒤 첫 클릭',f'{good}/{total}')
