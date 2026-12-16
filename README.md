# vmouse

내 마우스를 움직이지 않고 AI가 쓰는 가상 마우스(macOS). 시스템 커서를 거치지 않고 창 하나에만 마우스 이벤트를 보낸다.

## 쓰는 법

```bash
./build.sh                                  # 만들기
./vmouse windows Safari                     # 창 번호 찾기
./vmouse shot 1234 /tmp/a.png               # 그 창만 찍기(이미지 1픽셀 = 좌표 1)
./vmouse click 1234 100 80 --button right   # 우클릭. --count 2 는 더블클릭, --mods cmd+shift
./vmouse drag 1234 30 110 200 110
./vmouse scroll 1234 250 200 0 -300         # 음수 = 아래로
claude mcp add --scope user vmouse -- "$PWD/vmouse" mcp   # Claude Code 에 등록
```

AI 커서는 MCP 로 쓸 때만 보인다. 마지막 동작 뒤 3초쯤 지나면 사라진다.
실행하는 앱(터미널, Orca 등)에 손쉬운 사용과 화면 기록 권한이 있어야 한다.

## 안 되는 것

- 마우스를 올리기만 하는 호버(뒤에 있는 앱은 반응하지 않는다)
- 하드웨어 마우스를 직접 읽는 게임류는 안 될 수 있다(시험하지 않음)
- 최소화한 창
- 웹 드래그앤드롭을 놓으면 대상 앱이 잠깐 앞으로 나온다. 곧바로 원래 창으로 되돌린다
- 비공개 시스템 함수(SkyLight)를 쓰므로 macOS 업데이트로 깨질 수 있다

## 확인

`./build.sh test` 뒤에 `test/run.sh`(일반 앱), `TITLE=88 test/chrome.sh`(Chromium), `python3 test/mcp.py`(MCP), `python3 test/ghost.py`(커서 모양 촬영).
커서 시안은 `design/cursor-options.html`.

이벤트 구성은 [trycua/cua](https://github.com/trycua/cua)(MIT)의 cua-driver 를 참고했다.
