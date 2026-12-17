# 뒤에서 막 켜진 실제 앱(텍스트 편집기)에 글을 쓰고 cmd+s 로 저장한다. 텍스트 편집기가 켜져 있으면 실행하지 않는다.
import json,subprocess,time,tempfile,os,sys,user
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
if subprocess.run(['pgrep','-x','TextEdit'],capture_output=True).stdout: sys.exit('텍스트 편집기가 켜져 있어 건너뜀')
nm=f'vm{int(time.time())}.txt'; f=tempfile.mkdtemp()+'/'+nm; open(f,'w').write('처음\n')
subprocess.run(['open','-g','-a','TextEdit',f]); time.sleep(2.5)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def tool(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())['result']['content'][0]['text']
try:
    W=user.until(lambda:[x for x in json.loads(tool('windows',app=nm)) if x['layer']==0][0]['window_id'])
    e=int([l for l in tool('read',window_id=W).split('\n') if 'TextArea' in l][0].split(']')[0][1:])
    print(tool('type',element=e,text='새 글',replace=True)); print(tool('key',window_id=W,key='s',modifiers=['cmd'])); time.sleep(1.5)
    print('통과' if open(f).read()=='새 글' else '실패','막 켜진 앱에서 저장')
finally: S.kill(); subprocess.run(['osascript','-e','quit app "TextEdit"'])
