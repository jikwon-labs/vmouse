#!/bin/bash
# 시험을 한 번에 돌린다. macOS 나 코드를 바꾼 뒤에 쓴다.
#   test/all.sh               화면을 건드리지 않는 시험만
#   test/all.sh screen        전부. 창이 뜨고 포커스를 뺏으므로 가상 맥에서 돌린다
#   test/all.sh screen drop   고른 것만
cd "$(dirname "$0")/.."; mode=$1; shift; bad=()
mkdir -p out
./build.sh test > out/all-build.log 2>&1 || { echo "실패  빌드 (out/all-build.log)"; exit 1; }
# 이름, 걸려도 되는 시간(초), 명령. 마지막 판정을 출력하는 시험만 넣는다. run.sh, chrome.sh, mcp.py, ghost.py 는 눈으로 본다
one(){ local n=$1 s=$2 log=out/all-$1.log t=$SECONDS; shift 2
  perl -e 'alarm shift; exec @ARGV' "$s" "$@" > "$log" 2>&1; local code=$?
  if grep -q 건너뜀 "$log"; then echo "건너뜀 $n: $(grep -m1 건너뜀 "$log")"
  elif [ $code = 0 ] && grep -q '^통과' "$log" && ! grep '^실패' "$log" | grep -qv '^실패: 없음'; then echo "통과  $n ($((SECONDS-t))초)"
  else echo "실패  $n ($log)"; grep '^실패' "$log" | head -5 | cut -c1-200 | sed 's/^/      /'; [ $code = 142 ] && echo "      ${s}초 안에 끝나지 않음"; bad+=("$n"); fi; }
D=$(mktemp -d "$PWD/out/unit.XXXX"); VMOUSE_DATA=$D one unit 30 ./out/unit; rm -rf "$D"
if [ "$mode" = screen ]; then
  # 창이 뜨고 실제 키 입력도 보내므로, 쓰고 있는 맥에서 실수로 돌리지 않게 막는다
  [ "$(sysctl -n kern.hv_vmm_present)" = 1 ] || [ "$VMOUSE_HERE" = 1 ] || { echo "화면 시험은 가상 맥에서 돌립니다. 이 맥에서 꼭 돌리려면 VMOUSE_HERE=1"; exit 1; }
  ./vmouse doctor || { echo "권한이나 시스템 함수가 없어 화면 시험을 하지 않습니다"; exit 1; }
  FROM=$(date '+%Y-%m-%d %H:%M:%S')
  for t in ${*:-drop menu typing steal web keys first steps form type save approve safety keep dialogs hard extra clip hover}; do one "$t" 300 python3 "test/$t.py"; done
  one focus 120 python3 test/focus.py "$FROM"
else echo "화면 시험은 하지 않았습니다. 가상 맥에서 test/all.sh screen"; fi
[ ${#bad[@]} = 0 ] && echo "모두 통과" || { echo "실패: ${bad[*]}"; exit 1; }
