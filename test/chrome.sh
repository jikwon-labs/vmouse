#!/bin/bash
cd "$(dirname "$0")/.."
CFT="$HOME/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app"
PROF=$(mktemp -d "$PWD/out/prof.XXXX")
PREV=$(lsappinfo info -only bundleid $(lsappinfo front) | grep -o 'bundleID="[^"]*"' | cut -d\" -f2); echo "prev=$PREV"
open -g -n -a "$CFT" --stderr "$PWD/out/chrome.log" --args --user-data-dir="$PROF" --no-first-run --no-default-browser-check --enable-logging=stderr --window-size=700,600 --window-position=150,150 --app="file://$PWD/test/page.html"
sleep 5; [ -n "$PREV" ] && open -b "$PREV"; sleep 1
./out/watch ${SECS:-22} > out/watch-c.log & P=$!; sleep 1.2
W=$(./vmouse windows "for Testing" | python3 -I -c "import json,sys; print([w for w in json.load(sys.stdin) if w['layer']==0 and w['height']>200][0]['window_id'])")
./vmouse windows "for Testing"; echo "W=$W"
T=${TITLE:-28}
run(){ echo "## $(python3 -c "import time;print(time.time())") $*"; n=$(wc -l < out/chrome.log); c=$1; shift; ./vmouse $c $W "$@"; sleep 0.6; tail -n +$((n+1)) out/chrome.log | grep -o 'VM [^"]*'; }
run click 100 $((100+T))
run click 100 $((100+T)) --count 2
run click 100 $((100+T)) --button right
run click 100 $((100+T)) --button middle

run drag 50 $((50+T)) 180 $((180+T))
run click 300 $((198+T))
run drag 270 $((130+T)) 460 $((150+T))
run scroll 300 $((400+T)) 0 -400
./out/focus; ./vmouse shot $W out/page.png; wait $P; cat out/watch-c.log; grep -o 'VM [r][^"]*' out/chrome.log
[ -z "$KEEP" ] && { pkill -f "user-data-dir=$PROF"; sleep 1; rm -r "$PROF"; }
