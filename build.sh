#!/bin/bash
# ./build.sh        vmouse 를 만든다
# ./build.sh test   시험용 프로그램까지 만든다
set -e; cd "$(dirname "$0")"; mkdir -p out
# 켜져 있는 vmouse 가 쓰는 파일을 그 자리에서 덮어쓰면 맥이 그 프로그램을 끈다. 새 파일로 만들어 바꿔 끼운다
swiftc -swift-version 5 -O src/*.swift -o out/vmouse.new
# 임시 서명은 빌드할 때마다 달라져 맥이 준 권한이 풀린다. 개발자 인증서가 있으면 그것으로 서명한다
if security find-identity -v -p codesigning | grep -q '"Apple Development'; then codesign -f -s "Apple Development" --identifier vmouse out/vmouse.new || echo "서명하지 못해 임시 서명으로 둔다"; fi
mv -f out/vmouse.new vmouse
if [ "$1" = test ]; then
  for t in target watch control fields user dialogs hide extra hover; do swiftc -swift-version 5 -O test/$t.swift -o out/$t; done
  swiftc -swift-version 5 -D TESTING $(ls src/*.swift | grep -v main.swift) test/unit.swift -o out/unit
  # 수락 버튼을 시험하려고 프로그램 클릭도 받는 판. 시험에만 쓴다
  swiftc -swift-version 5 -O -D TESTING src/*.swift -o out/vmouse-testing
fi
echo "완료: $PWD/vmouse"
