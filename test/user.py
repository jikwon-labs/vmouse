# 시험에서 함께 쓰는 것: 사용자 역할을 하는 앱(out/user)을 맨 앞에 두고, 그 앱에 사람처럼 글자를 친다.
import subprocess,time,os,sys,ctypes
G=ctypes.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices')
G.CGEventCreateKeyboardEvent.restype=ctypes.c_void_p; G.CGEventCreateKeyboardEvent.argtypes=[ctypes.c_void_p,ctypes.c_uint16,ctypes.c_bool]; G.CGEventPost.argtypes=[ctypes.c_uint32,ctypes.c_void_p]
G.CGEventSourceCreate.restype=ctypes.c_void_p; G.CGEventSourceCreate.argtypes=[ctypes.c_int32]; G.CGEventSourceSecondsSinceLastEventType.restype=ctypes.c_double; G.CGEventSourceSecondsSinceLastEventType.argtypes=[ctypes.c_int32,ctypes.c_uint32]
HID=G.CGEventSourceCreate(1)   # 실제 키보드의 줄기. 그래야 vmouse 가 사람이 친 것으로 본다
KEYS=dict(zip('asdfhgzxcv',range(10))); LOG='out/user.log'
VM=subprocess.run(['sysctl','-n','kern.hv_vmm_present'],capture_output=True,text=True).stdout.strip()=='1'
def only_vm():
    if not VM: sys.exit('가상 맥에서만 돌린다. 실제 키 입력을 보내므로 쓰던 앱에 글자가 들어간다. 건너뜀')
def until(f,s=15):
    """창이 늦게 뜨는 것을 기다린다. f 가 값을 돌려줄 때까지 부른다."""
    end=time.time()+s
    while True:
        try:
            r=f()
            if r: return r
        except (IndexError,StopIteration,ValueError): pass
        if time.time()>end: raise SystemExit(f'실패 {s}초 안에 창이 뜨지 않음')
        time.sleep(.2)
def lines(): return open(LOG).read().split('\n')
def active(): return ([l.split()[1] for l in lines() if l.endswith(('active',))] or [''])[-1]=='active'
def up(*a):
    p=subprocess.Popen(['./out/user',*a],stdout=open(LOG,'w'),stderr=subprocess.DEVNULL); until(active); time.sleep(.5); return p
def text(): return ([l.split('text=',1)[1] for l in lines() if 'text=' in l] or [''])[-1]
def typed(): return G.CGEventSourceSecondsSinceLastEventType(1,10)   # 사람이 마지막으로 친 뒤 지난 초
G.CGEventCreateMouseEvent.restype=ctypes.c_void_p
class P(ctypes.Structure): _fields_=[('x',ctypes.c_double),('y',ctypes.c_double)]
G.CGEventCreateMouseEvent.argtypes=[ctypes.c_void_p,ctypes.c_uint32,P,ctypes.c_uint32]
def click(x,y):
    """사용자의 진짜 커서로 누른다."""
    only_vm()
    for k in (5,1,2): G.CGEventPost(0,G.CGEventCreateMouseEvent(HID,k,P(x,y),0)); time.sleep(.08)
def key(c):
    only_vm()
    for d in (True,False): G.CGEventPost(0,G.CGEventCreateKeyboardEvent(HID,KEYS[c],d)); d and time.sleep(.05)   # 사람은 키를 잠깐 누르고 있는다

G.CGEventSetFlags.argtypes=[ctypes.c_void_p,ctypes.c_uint64]
def command_tab():
    """사용자가 손으로 치는 ⌘Tab."""
    only_vm()
    for k,d,f in ((55,True,1<<20),(48,True,1<<20),(48,False,1<<20),(55,False,0)):
        e=G.CGEventCreateKeyboardEvent(HID,k,d); G.CGEventSetFlags(e,f); G.CGEventPost(0,e); time.sleep(.08)
