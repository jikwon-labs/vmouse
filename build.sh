#!/bin/bash
# ./build.sh        vmouse 를 만든다
# ./build.sh test   시험용 프로그램까지 만든다
set -e; cd "$(dirname "$0")"; mkdir -p out
swiftc -swift-version 5 -O src/*.swift -o vmouse
[ "$1" = test ] && for t in target watch control; do swiftc -swift-version 5 -O test/$t.swift -o out/$t; done
echo "완료: $PWD/vmouse"
