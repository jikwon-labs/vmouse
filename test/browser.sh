# source 해서 쓴다: open_page 파일 → W(창 번호), close_page
open_page(){ PROF=$(mktemp -d "$PWD/out/prof.XXXX"); open -g -n -a "$HOME/.agent-browser/browsers/chrome-158.0.8127.88/Google Chrome for Testing.app" --args --user-data-dir="$PROF" --no-first-run --no-default-browser-check --window-size=700,600 --window-position=150,150 --app="file://$PWD/test/$1"; sleep 5
W=$(./vmouse windows "for Testing" | python3 -I -c "import json,sys;print(json.load(sys.stdin)[0]['window_id'])"); }
close_page(){ pkill -f "user-data-dir=$PROF"; sleep 1; rm -r "$PROF"; }
