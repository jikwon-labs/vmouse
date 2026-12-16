#!/bin/bash
# ./build.sh        vmouse 를 만든다
# ./build.sh test   시험용 프로그램까지 만든다
set -e; cd "$(dirname "$0")"; mkdir -p out
swiftc -swift-version 5 -O src/*.swift -o vmouse
if [ "$1" = test ]; then
  for t in target watch control fields; do swiftc -swift-version 5 -O test/$t.swift -o out/$t; done
  # 수락 버튼을 시험하려고 프로그램 클릭도 받는 판. 시험에만 쓴다
  swiftc -swift-version 5 -O -D TESTING src/*.swift -o out/vmouse-testing
fi
echo "완료: $PWD/vmouse"
