# 2026-12 전수조사에서 나온 것: 묻지 않던 이름과 Enter, 여러 줄 입력, 최소화한 창, 늦게 켜지는 앱, 자판, 파일 창, 긴 표, 취소, 연결 끊김. ./build.sh test 뒤에 실행한다.
import json,subprocess,time,os,tempfile,threading,shutil,select,base64,struct
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data'); fails=[]
CFT=os.path.expanduser('~/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app')
def ok(n,c,i=''): print('통과' if c else '실패',n,'' if c else str(i)[:500],flush=True); c or fails.append(n)
def sh(c): return subprocess.run(c,shell=True,capture_output=True,text=True).stdout.strip()
class Srv:
    def __init__(s): s.p=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); s.n=0; s.said=[]
    def send(s,t,a,token=None):
        s.n+=1; s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=s.n,method='tools/call',params=dict(name=t,arguments=a,**({'_meta':{'progressToken':token}} if token else {}))))+'\n'); s.p.stdin.flush(); return s.n
    def stop(s,i): s.p.stdin.write(json.dumps(dict(jsonrpc='2.0',method='notifications/cancelled',params=dict(requestId=i)))+'\n'); s.p.stdin.flush()
    def get(s):
        while True:
            r=json.loads(s.p.stdout.readline())
            if 'result' in r: return r['result']
            s.said.append(r)
    def raw(s,t,**a): s.send(t,a); return s.get()
    def __call__(s,t,**a): b=time.time(); r=s.raw(t,**a); s.ms=(time.time()-b)*1000; return '\n'.join(c.get('text','') for c in r['content'])
    def asks(s,t,**a):   # 물으면 취소하고 참
        i=s.send(t,a,token='p'); s.said=[]
        end=time.time()+4; s.said=[]
        while time.time()<end and select.select([s.p.stdout],[],[],max(0,end-time.time()))[0]:
            r=json.loads(s.p.stdout.readline())
            if 'result' in r: s.last=r['result']['content'][0]['text']; return False
            s.said.append(r['params']['message'])
            if 'waiting for the user' in r['params']['message']: s.stop(i); s.last=s.get()['content'][0]['text']; time.sleep(.3); return True
        s.stop(i); s.last='답 없음 '+str(s.get()); return False
wins=lambda q:json.loads(subprocess.check_output(['./vmouse','windows',q])); front=lambda:sh('lsappinfo info -only name $(lsappinfo front)').split('"')[-2]
prof=os.path.abspath(tempfile.mkdtemp(dir='out')); s=Srv(); app=None; keep=sh('./out/extra keyboard')
subprocess.run(['open','-g','-n','-a',CFT,'--args','--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--window-size=900,700','--window-position=100,60','--app=file://'+os.path.abspath('test/extra.html')]); time.sleep(5)
try:
    W=[w for w in wins('Google Chrome for Testing') if w['layer']==0 and w['height']>200][0]['window_id']; s('read',window_id=W)
    def out(): time.sleep(.35); return next((l.split('"기록 ')[1].split('"')[0] for l in s('read',window_id=W,query='기록').split('\n') if '"기록 ' in l),'?')
    print('== 허락')
    ok('흔한 이름의 버튼',s.asks('click',window_id=W,find='등록',role='버튼'),s.last); ok('화면과 다른 접근성 이름',s.asks('click',window_id=W,element=int([l for l in s('read',window_id=W,query='담기').split('\n') if '"담기"' in l][0].split(']')[0][1:])),s.last)
    ok('버튼처럼 쓰는 링크',s.asks('click',window_id=W,find='등록하기'),s.last); ok('다른 나라 말',s.asks('click',window_id=W,find='Löschen'),s.last)
    ok('진행 알림에 무엇을 묻는지 나온다','Löschen' in str(s.said),s.said)
    ok('이메일 주소 칸의 Enter',s.asks('key',window_id=W,find='이메일 주소',key='enter'),s.last); ok('한 줄 칸의 ⇧Enter',s.asks('key',window_id=W,find='이메일 주소',key='enter',modifiers=['shift']),s.last)
    ok('검색 칸의 Enter 는 그냥',not s.asks('key',window_id=W,find='상품 검색',key='enter'),s.last); ok('여러 줄 칸의 ⇧Enter 는 그냥',not s.asks('key',window_id=W,find='메모',key='enter',modifiers=['shift']),s.last)
    ok('버튼에 초점을 두고 Space',s.asks('key',window_id=W,find='등록',role='Button',key='space'),s.last); ok('남이 복사한 것을 붙여 넣기는 묻는다',s.asks('key',window_id=W,find='메모',key='v',modifiers=['cmd']),s.last); ok('복사 단축키는 AI 전용 클립보드라 묻지 않는다',not s.asks('key',window_id=W,find='메모',key='c',modifiers=['cmd']),s.last)
    ok('한 줄 칸에 여러 줄',s.asks('type',window_id=W,find='한 줄',text='가\n나'),s.last); ok('여러 줄 칸에 여러 줄',not s.asks('type',window_id=W,find='메모',text='가\n나',replace='yes') and 'typed' in s.last,s.last)
    for n in ('비밀번호 확인','카드번호'): r=s('type',window_id=W,find=n,text='1234'); ok('입력하지 않는 칸: '+n,'never types there' in r,r)
    r=s('type',window_id=W,find='Terminal size',text='80'); ok('터미널이 아닌 칸','says "80"' in r,r)
    ok('허락 없이 바뀐 것이 없다',out() in ('-','제출'),out())
    print('== 찾기와 누르기')
    r=s('click',window_id=W,find='장바구니 담기'); ok('줄바꿈 안 되는 빈칸이 든 이름',out()=='빈칸',r); r=s('click',window_id=W,find='배'); ok('여러 개 고르는 목록',out()=='여럿 배',r)
    r=s('click',window_id=W,find='보통단추',role='AXButton'); ok('접근성 이름으로 적은 종류',out()=='보통',r); r=s('click',window_id=W,find='보통단추',role='Link'); ok('종류가 다르면 알려 준다','With that name there is only' in r,r)
    r=s('drag',window_id=W,**{'from':'끌것','to':'놓을곳'}); ok('이름으로 끌기',out()=='놓임',r)
    r=s('steps',window_id=W,steps=[dict(action='click',find='느린 저장'),dict(action='wait',text='저장 중'),dict(action='wait',text='저장 중',gone=True,timeout=5)],then_read='끝남'); ok('사라질 때까지 기다리기','"끝남"' in r,r)
    r=s('click',window_id=W,names=['보통단추','장바구니 담기']); ok('click 에 바로 준 names',out()=='빈칸',r)
    print('== 긴 표'); s('read',window_id=W); t=s.ms; r=s('read',window_id=W); ok('읽기 0.8초 안',min(t,s.ms)<800 and '고치기3"' in r,(t,s.ms)); print('  읽기',round(s.ms),'ms')
    r=s('click',window_id=W,find='고치기3'); ok('화면의 한 줄을 둘로 세지 않는다',out()=='줄 3',r); r=s('click',window_id=W,find='고치기1500'); t=s.ms; ok('안 보이는 줄',out()=='줄 1500' and t<2500,(t,r)); print('  누르기',round(t),'ms')
    r=s('click',window_id=W,find='수정',near='상품 1200호'); t=s.ms; ok('2천 개 가운데 그 줄의 버튼',out()=='수정 1200',(t,r)); print('  줄로 찾기',round(t),'ms')
    r=s('read',window_id=W,query='상품 1999호'); ok('안 보이는 글자 찾기','상품 1999호' in r,r)
    s('steps',window_id=W,steps=[dict(action='key',key='home')]); time.sleep(.5)
    print('== 취소와 연결'); i=s.send('scroll',dict(window_id=W,dy=-9000)); time.sleep(.4); s.stop(i); b=time.time(); r=s.get(); ok('스크롤 도중 취소','cancelled after scrolling' in str(r) and time.time()-b<.5,r); s('key',window_id=W,key='home'); time.sleep(.5)
    s('click',window_id=W,find='장바구니 담기'); q=Srv(); q('read',window_id=W); q.send('click',dict(window_id=W,find='등록',role='Button')); time.sleep(1); q.send('click',dict(window_id=W,find='보통단추')); time.sleep(.5); q.p.stdin.close(); time.sleep(2); ok('연결이 끊기면 줄 선 클릭도 안 한다',out()=='빈칸',out())
    print('== 그림'); big=s.raw('screenshot',window_id=W)['content']; d=base64.b64decode(big[-1]['data']); x,y=struct.unpack('>II',d[16:24]); ok('그림이 줄지 않는 크기',max(x,y)<=1568 and -(-x//28)*-(-y//28)<=1568,(x,y)); z=s.raw('screenshot',window_id=W,region=[40,300,200,100])['content']; open('out/zoom.png','wb').write(base64.b64decode(z[-1]['data'])); sh('sips -s format bmp out/zoom.png --out out/zoom.bmp'); m=open('out/zoom.bmp','rb').read(); at=struct.unpack('<I',m[10:14])[0]; zw,zh,_,bits=struct.unpack('<iiHH',m[18:30]); step=(zw*bits//8+3)//4*4; px=m[at+(0 if zh>0 else step*(-zh-1))+(zw-1)*bits//8:][:3]; ok('확대한 그림이 끝까지 차 있다',(zw,abs(zh))==(600,300) and 'enlarged 3x' in z[0]['text'] and min(px)>60,(zw,zh,list(px),z[0]['text']))
    r=s('screenshot',window_id=W,region=[0,0,5]); ok('잘못 적은 영역','region must' in r,r)
    print('== 자판')
    for k in ('French','German','Dvorak'):
        sh(f'./out/extra keyboard com.apple.keylayout.{k}'); time.sleep(.6); s('type',window_id=W,find='메모',text='abc',replace=True); s('key',window_id=W,find='메모',key='a',modifiers=['cmd']); time.sleep(.2); s('type',window_id=W,text='x'); r=s('read',window_id=W,query='메모'); a='value="x"' in r
        s('key',window_id=W,key='z',modifiers=['cmd']); time.sleep(.5); ok(f'{k} 자판의 ⌘A 와 ⌘Z',a and any(w['window_id']==W for w in wins('Google Chrome for Testing')),r[-200:])
        sh(f'./out/extra keyboard {keep}'); sh(f'./out/extra keyboard com.apple.keylayout.{k} off')
    time.sleep(.5); print('== 파일 창'); open('/tmp/vmouse-extra.txt','w').write('x'); f0=front(); s('click',window_id=W,find='파일칸')
    for _ in range(40):
        time.sleep(.2)
        if 'dialog Button "열기"' in s('read',window_id=W): break
    time.sleep(.5)
    r=s('steps',window_id=W,steps=[dict(action='key',key='cmd+shift+g')]); time.sleep(1.2); r2=s.asks('type',window_id=W,text='/tmp/vmouse-extra.txt'); r3=s.last; time.sleep(.8); ok('파일 창에 경로 넣기','vmouse-extra.txt' in r3 and not r2,(r,r3))
    r=s.asks('key',window_id=W,key='enter'); time.sleep(1); r=s('click',window_id=W,find='열기',role='Button'); time.sleep(1); ok('파일 고르기',out()=='파일 vmouse-extra.txt',(r,s.last)); ok('파일 창을 써도 앞 앱은 그대로',front()==f0,(f0,front()))
    print('== 데스크톱 앱'); app=subprocess.Popen(['./out/extra']); time.sleep(1.5)
    r=s('steps',app='extra',steps=[dict(action='click',find='바꾸기')],then_read='상태'); ok('0.6초 늦은 결과','상태 바뀜' in r,r)
    E=[w for w in wins('extra') if w['title']=='extra'][0]['window_id']; s('click',app='extra',find='접기'); time.sleep(1.5); r=s('read',window_id=E); ok('최소화한 창을 번호로','minimized' in r and 'Give app' in r,r)
    f0=front(); r=s('read',app='extra'); ok('최소화한 창을 이름으로','was minimized' in r and '상태' in r and front()==f0,(f0,front(),r)); app.kill(); app=None
    print('== 늦게 켜지는 앱'); B=os.path.abspath('out/Slowpoke.app'); sh(f'rm -rf "{B}"; mkdir -p "{B}/Contents/MacOS" ~/Applications; cp out/extra "{B}/Contents/MacOS/Slowpoke"; echo 14 > "{B}/Contents/MacOS/wait.txt"')
    open(B+'/Contents/Info.plist','w').write('<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Slowpoke</string><key>CFBundleIdentifier</key><string>vmouse.test.slowpoke</string><key>CFBundleName</key><string>Slowpoke</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>')
    sh(f'codesign -s - -f --deep "{B}"; rm -rf ~/Applications/Slowpoke.app; cp -R "{B}" ~/Applications/'); f0=front(); t=time.time(); r=s('read',app='Slowpoke'); s('read',window_id=W); took=0; seen=False
    while time.time()-t<20:
        if front()!=f0: took+=.1; seen=True
        time.sleep(.1)
    ok('14초 뒤에 나온 앱도 되돌린다',front()==f0 and took<1.5,(f0,front(),took)); print('  앞자리를 잃은 시간',round(took,1),'초')
finally:
    s.p.kill(); app and app.kill(); sh(f'./out/extra keyboard {keep}; pkill -x Slowpoke; rm -rf ~/Applications/Slowpoke.app out/Slowpoke.app /tmp/vmouse-extra.txt'); subprocess.run(['pkill','-f','user-data-dir='+prof]); time.sleep(1); shutil.rmtree(prof,ignore_errors=True)
print('실패:',fails or '없음')
