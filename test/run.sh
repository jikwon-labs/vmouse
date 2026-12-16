#!/bin/bash
cd "$(dirname "$0")/.."
: > out/target.log; ./out/target | cat >> out/target.log & T=$!; sleep 1.5
W=$(sed -n 's/window=\([0-9]*\).*/\1/p' out/target.log)
./out/watch 12 > out/watch.log & P=$!; sleep 1.2
while read -r c; do echo "## $c" >> out/target.log; ./vmouse ${c/W/$W}; sleep 0.15; done <<C
move W 250 200
click W 250 200
click W 250 200 --count 2
click W 250 200 --button right
click W 250 200 --button middle
click W 250 200 --mods shift+cmd
drag W 200 200 400 300
drag W 200 200 400 300 --button right
scroll W 250 200 0 -120
click W 80 68
drag W 30 114 200 114
C
echo after-vmouse; ./out/control; wait $P; cat out/watch.log
awk '/Drag/{d++; last=$0; next} d{print "  ...drag x" d " last: " last; d=0} {print}' out/target.log
pkill -f out/target
