# 뒤에 있는 일반 앱과 Chromium 창에 글자와 키 보내기. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,tempfile
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
F=subprocess.Popen(['./out/fields'],stdout=open('out/f.log','w')); prof=os.path.abspath(tempfile.mkdtemp(dir='out'))
subprocess.run(['open','-g','-n','-a',os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app'),'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=700,600','--window-position=150,150','--app=file://'+os.path.abspath('test/input.html')]); time.sleep(5)
w=subprocess.Popen(['./out/watch','45'],stdout=subprocess.PIPE,text=True)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); fails=[]
def send(t,**a): S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',params=dict(name=t,arguments=a)))+'\n'); S.stdin.flush()
def get(): r=json.loads(S.stdout.readline())['result']; return ('오류: ' if r.get('isError') else '')+r['content'][0]['text']
def tool(t,**a): send(t,**a); return get()
def ok(n,c,i=''): print('통과' if c else '실패',n,'|',str(i)[:150],flush=True); c or fails.append(n)
def el(W,q): return int([l for l in tool('read',window_id=W,query=q).split('\n') if 'Text' in l and 'Static' not in l or 'ComboBox' in l][0].split(']')[0][1:])
def log(): return open('out/f.log').read()
def asked(yes):   # 질문이 떴으면 답하고 True
    time.sleep(1.2); p=[x for x in json.loads(subprocess.check_output(['./vmouse','windows','vmouse-testing'])) if 48<=x['width']<=50 and 25<=x['height']<=27]
    if p: subprocess.run(['./vmouse','click',str(p[0]['window_id']),'13' if yes else '35','12'])
    return bool(p)
T='안녕 Hi 한글! 👨‍👩‍👧'
try:
    A=json.loads(tool('windows',app='vmouse-fields'))[0]['window_id']; B=json.loads(tool('windows',app='input-page'))[0]['window_id']; tool('read',window_id=B)
    n=el(A,'name'); r=tool('type',element=n,text=T); ok('앱 한 줄 칸',f'field name={T}\n' in log(),r)
    r=tool('type',element=n,text='바꿈',replace=True); ok('앱 바꿔 쓰기','says "바꿈"' in r,r)
    r=tool('type',element=el(A,'memo'),text='첫 줄\n둘째 줄'); ok('앱 여러 줄','area=첫 줄\\n둘째 줄' in log().replace(' ','\\n'),r)
    L='가나다라마바사 abc 123. '*40; r=tool('type',element=el(A,'memo'),text=L,replace=True); ok('긴 글 %d자'%len(L),'area='+L+'\n' in log(),r)
    r=tool('type',element=el(A,'secret'),text='x'); ok('앱 비밀번호 칸 거절','password' in r and 'field secret' not in log(),r)
    r=tool('key',window_id=A,key='s',modifiers=['cmd']); time.sleep(.3); ok('단축키 cmd+s','menu-save' in log(),r)
    r=tool('key',element=n,key='enter'); ok('한 줄 칸 Enter 는 바로','enter name' in log(),r)
    for q,i in (('name',1),('memo',2),('editor',3)):
        r=tool('type',element=el(B,q),text=T); t=json.loads(tool('windows',app='input-page'))[0]['title']; ok('웹 '+q,f'says "{T}' in r,t)
    r=tool('type',element=el(B,'memo'),text='가\n나',replace=True); ok('웹 줄바꿈과 바꿔 쓰기','says "가 나"' in r,r)
    r=tool('key',element=el(B,'memo'),key='a',modifiers=['cmd']); r=tool('type',window_id=B,text='다'); ok('웹 cmd+a 뒤 입력','says "다"' in r,r)
    r=tool('type',element=el(B,'secret'),text='x'); ok('웹 비밀번호 칸 거절','password' in r,r)
    send('key',element=el(B,'name'),key='enter'); y=asked(False); r=get(); t=tool('windows',app='input-page'); ok('웹 Enter 는 묻고 거절하면 안 보냄',y and 'denied' in r and 'submit' not in t)
    send('key',element=el(B,'name'),key='enter'); y=asked(True); r=get(); time.sleep(.3); t=tool('windows',app='input-page'); ok('수락하면 Enter',y and 'submit' in t,r)
    send('type',window_id=B,text='z',ask='메모에 z를 입력할까요?'); y=asked(True); r=get(); ok('수락 뒤 입력',y and 'typed' in r,r)
    r=tool('key',window_id=A,key='a'); ok('글자 키 거절','use type' in r,r)
finally: S.kill(); F.kill(); subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); __import__('shutil').rmtree(prof,ignore_errors=True)
print('실패:',fails or '없음'); print(w.communicate()[0].split('\n')[-2])
