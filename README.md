# vmouse

내 마우스와 키보드를 건드리지 않고 AI가 쓰는 가상 마우스와 키보드(macOS). 창 하나에만 이벤트를 보낸다.

## 쓰는 법

```bash
./build.sh                                  # 만들기
./vmouse windows Safari                     # 창 번호 찾기
./vmouse read 1234                          # 접근성으로 요소 이름과 위치 읽기. 뒤에 글자를 붙이면 찾기
./vmouse shot 1234 /tmp/a.png               # 그 창만 찍기(이미지 1픽셀 = 좌표 1)
./vmouse click 1234 100 80 --button right   # 우클릭. --count 2 는 더블클릭, --mods cmd+shift
./vmouse drag 1234 30 110 200 110
./vmouse scroll 1234 250 200 0 -300         # 음수 = 아래로
claude mcp add --scope user vmouse -- "$PWD/vmouse" mcp   # Claude Code 에 등록
```

## 무엇을 보고 누르나

1. 먼저 접근성으로 읽는다(`read`). 데스크톱 앱의 버튼과 웹 문서 안의 요소가 번호, 이름, 위치로 나온다. AI 는 번호로 누른다.
2. 읽을 내용이 없거나 이름 없는 버튼이 절반을 넘으면 "접근성 부실"로 보고 그 창의 화면 캡처를 함께 준다. 이때는 좌표로 누른다.
3. 어느 쪽이든 실제로 누르는 것은 마우스 이벤트다. 번호로 누르기 직전에 이름과 위치를 다시 확인하고, 바뀌었으면 누르지 않는다.

웹은 Chromium 과 Electron 을 따로 깨운다. Electron 에는 `AXManualAccessibility` 를 켜고 끝나면 되돌린다.

## 글자 입력

`type` 은 글자를, `key` 는 Enter, Tab, 단축키를 그 창에만 보낸다. 한글 자판이 켜져 있어도 완성된 글자로 들어간다.

- 줄바꿈은 ⇧Enter 로 보낸다. 채팅 앱에서 Enter 는 전송이기 때문이다.
- 비밀번호 칸과 터미널 앱에는 입력하지 않는다.
- 사용자가 같은 앱에서 타이핑 중이거나 글자 커서가 다른 칸으로 옮겨가면 멈춘다.
- 전송될 수 있는 Enter, 삭제 키, 앱 종료, 이름이 위험한 메뉴의 단축키는 먼저 묻는다.

## 허락 받기

보내기, 결제, 삭제, 로그인, 게시 같은 이름의 버튼을 왼쪽 클릭하거나 AI 가 `ask` 를 주면 커서 옆에 질문과 체크(수락), 엑스(거절)가 뜬다.

- 수락해야만 누른다. 거절, 2분 무응답, 요청 취소는 모두 누르지 않는다.
- 사람이 직접 누른 클릭만 받는다. 프로그램이 만든 클릭과 접근성 "누르기"로는 수락할 수 없다.
- 버튼 이름은 `src/Access.swift` 의 `Risk` 에 있다. 이름을 알 수 없는 버튼(그림으로만 된 화면)은 AI 가 `ask` 를 줘야 묻는다.
- 명령줄에서는 이런 버튼을 누르지 않는다.

## 어사이드에서 쓰기

`aside/README.md` 를 본다.

AI 커서는 MCP 로 쓸 때만 보인다. 마지막 동작 뒤 3초쯤 지나면 사라진다.
실행하는 앱(터미널, Orca 등)에 손쉬운 사용과 화면 기록 권한이 있어야 한다.

## 안 되는 것

- 마우스를 올리기만 하는 호버(뒤에 있는 앱은 반응하지 않는다)
- 하드웨어 마우스를 직접 읽는 게임류는 안 될 수 있다(시험하지 않음)
- 최소화한 창
- 끄는 동안 웹페이지는 "누른 버튼 없음"으로 받는다. 이 값을 보는 페이지에서는 끌기가 안 된다. 웹 슬라이더는 끝 지점을 눌러 옮긴다
- 브라우저는 웹 슬라이더의 새 값을 한 박자 늦게 알려 준다. 캡처로 확인한다
- 웹 체크박스와 라디오가 켜졌는지 읽으려면 브라우저의 전체 접근성 모드가 필요하다. 그런 칸이 보일 때만 켜고(처음 한 번 약 2초) 1분 동안 읽지 않으면 끈다. 켜진 동안 창 관리 앱의 창 이동이 어색할 수 있다
- 웹 드래그앤드롭을 놓으면 대상 앱이 잠깐 앞으로 나온다. 곧바로 원래 창으로 되돌린다
- 비공개 시스템 함수(SkyLight)를 쓰므로 macOS 업데이트로 깨질 수 있다

## 확인

`./build.sh test` 뒤에 `test/run.sh`(일반 앱), `TITLE=88 test/chrome.sh`(Chromium), `python3 test/mcp.py`(MCP), `python3 test/ghost.py`(커서 모양 촬영), `python3 test/approve.py`(번호로 누르기, 허락), `python3 test/web.py`(웹 요소), `python3 test/menu.py 10`(메뉴 반복), `python3 test/type.py`(글자와 단축키), `python3 test/save.py`(실제 앱에서 저장), `python3 test/form.py`(켜져 있는 어사이드에서 체크박스, 선택 상자, 슬라이더).
`out/vmouse-testing` 은 프로그램 클릭으로도 수락되는 시험용이라 실제로 쓰지 않는다.
시안은 `design/cursor-options.html`(커서), `design/approve-options.html`(수락/거절, B 로 정함).

이벤트 구성은 [trycua/cua](https://github.com/trycua/cua)(MIT)의 cua-driver 를 참고했다.
