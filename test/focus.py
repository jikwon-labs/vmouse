# 어느 앱이 언제 사용자의 키보드나 맨 앞자리를 가져갔는지 맥의 기록에서 찾는다. 화면은 건드리지 않는다. 인자: 시작 시각("2026-12-17 11:42:15")
# 뒤에 있는 앱이 메뉴를 펼치면 맨 앞 앱은 그대로인 채 키보드만 넘어간다(StealKeyFocus). 그래서 맨 앞 앱만 봐서는 알 수 없다.
import subprocess,sys,re
OURS=('Google Chrome for Testing','Aside','target','fields','Calculator','TextEdit','Finder')   # 시험이 쓰는 앱. 사용자가 직접 연 다른 앱의 메뉴는 판정에 넣지 않는다
LIMIT=1.0   # 메뉴 하나를 펼쳐 고르는 동안 허용하는 시간(초)
s=subprocess.run(['/usr/bin/log','show','--start',sys.argv[1],'--style','compact','--predicate','process == "WindowServer" AND subsystem == "com.apple.SkyLight.processes" AND (eventMessage CONTAINS "KeyFocus" OR eventMessage CONTAINS "Updating policy")'],capture_output=True,text=True).stdout
sec=lambda t:sum(float(a)*b for a,b in zip(t.split(':'),(3600,60,1)))
took=[]; fronts=[]; now=None
for r in re.split(r'\n(?=\d{4}-\d\d-\d\d )',s):
    if 'Updating policy' not in r: continue
    t=r[11:23]; f=re.search(r'frontmostProcess: \S+ \(([^)]*)\)',r); k=re.search(r'key thief updated (\w+)(?: \S+ \(([^)]*)\))?',r)
    if f and (not fronts or fronts[-1][1]!=f[1]): fronts.append((t,f[1]))
    if k and k[1]!='0': now=now or (t,k[2])
    elif now and (k or 'advicePolicy: .frontmost' in r): took.append((now[0],now[1],round((sec(t)-sec(now[0]))%86400,2))); now=None
for t in took: print('   키보드',*t,'초')
for a,b in zip(fronts,fronts[1:]): print('   맨 앞',a[0],a[1],'->',b[1])
long=[t for t in took if t[2]>LIMIT and t[1] in OURS]
print('실패' if long else '통과',f'키보드를 {LIMIT:g}초 넘게 쥔 앱 없음',f'({len(took)}번, 합계 {sum(t[2] for t in took):.1f}초)',long or '')
print('실패:',['키보드'] if long else '없음')
