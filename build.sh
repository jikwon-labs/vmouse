#!/bin/bash
# ./build.sh        vmouse 를 만든다
# ./build.sh test   시험용 프로그램까지 만든다
set -e; cd "$(dirname "$0")"; mkdir -p out
swiftc -swift-version 5 -O src/*.swift -o vmouse
# 임시 서명은 빌드할 때마다 달라져 맥이 준 권한이 풀린다. 개발자 인증서가 있으면 그것으로 서명한다
if security find-identity -v -p codesigning | grep -q '"Apple Development'; then codesign -f -s "Apple Development" --identifier vmouse vmouse || echo "서명하지 못해 임시 서명으로 둔다"; fi
if [ "$1" = test ]; then
  for t in target watch control fields user dialogs hide extra hover; do swiftc -swift-version 5 -O test/$t.swift -o out/$t; done
  swiftc -swift-version 5 -D TESTING $(ls src/*.swift | grep -v main.swift) test/unit.swift -o out/unit
  # 수락 버튼을 시험하려고 프로그램 클릭도 받는 판. 시험에만 쓴다
  swiftc -swift-version 5 -O -D TESTING src/*.swift -o out/vmouse-testing
fi
echo "완료: $PWD/vmouse"
