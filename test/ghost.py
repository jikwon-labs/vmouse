# 실제 AI 커서를 동작 도중에 찍는다: python3 test/ghost.py → out/ghost-*.png
import json,subprocess,time,os,threading
os.chdir(os.path.dirname(os.path.abspath(__file__))+'/..'); os.environ['VMOUSE_DATA']=os.path.abspath('out/data')
T=subprocess.Popen(['./out/target','front'],stdout=open('out/g.log','w')); time.sleep(1.5)
S=subprocess.Popen(['./out/vmouse-testing','mcp'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True); n=0
W=subprocess.Popen(['./out/watch','22'],stdout=subprocess.PIPE,text=True); time.sleep(1.2)
def rpc(m,p={}):
    global n; n+=1; S.stdin.write(json.dumps(dict(jsonrpc='2.0',id=n,method=m,params=p))+'\n'); S.stdin.flush(); return json.loads(S.stdout.readline())
def tool(t,**a): return rpc('tools/call',dict(name=t,arguments=a))['result']['content'][0]['text']
ls=lambda app: json.loads(subprocess.run(['./vmouse','windows',app],capture_output=True,text=True).stdout)
try:
    t=[w for w in ls('target') if w['title']=='vmouse-target'][0]; W0=t['window_id']
    def snap(name,delay):
        def f():
            time.sleep(delay)
            g=[w for w in ls('vmouse') if w['app'].startswith('vmouse') and w['width']>300 and w['x']<=t['x']<w['x']+w['width'] and w['y']<=t['y']<w['y']+w['height']]
            if not g: print(name,'표시 창 없음'); return
            g=g[0]; print(name,subprocess.run(['screencapture','-x','-R',','.join(str(int(v)) for v in (t['x'],t['y'],500,432)),f'out/ghost-{name}.png']).returncode,g['width'],g['height'],'창 원점',g['x'],g['y'],'시험 창',t['x'],t['y'])
        x=threading.Thread(target=f); x.start(); return x
    tool('click',window_id=W0,x=80,y=68); time.sleep(.2)
    x=snap('drag',1.6); tool('drag',window_id=W0,path=[[60,200],[300,160],[420,320]],duration_ms=3000); x.join()
    x=snap('down',1.0); tool('scroll',window_id=W0,x=250,y=250,dy=-9000); x.join()
    x=snap('up',1.0); tool('scroll',window_id=W0,x=250,y=250,dy=9000); x.join()
    for d in (.45,.55,.65):
        x=snap(f'right{int(d*100)}',d); tool('click',window_id=W0,x=400,y=300,button='right'); x.join(); time.sleep(.3)
    x=snap('idle',.8); x.join(); time.sleep(3.2); print('숨김 확인: 남은 표시 창',len([w for w in ls('vmouse') if w['app'].startswith('vmouse') and w['width']>300]))
    print(W.communicate()[0])
finally: S.stdin.close(); T.kill()
