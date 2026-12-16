# 어사이드에서 vmouse 쓰기

1. `Settings > Capabilities > MCPs > Add connector` 에서 **Command** 를 고르고 이름은 `vmouse`, 명령은 아래를 넣는다(`<이 레포>` 는 전체 경로로 바꾼다). 추가한 뒤 **Use in new tasks** 를 켠다.

   ```
   <이 레포>/vmouse mcp
   ```

2. `Settings > Capabilities > Skills` 에서 이 폴더의 `vmouse` 폴더를 Import 한다.
3. macOS `시스템 설정 > 개인정보 보호 및 보안` 의 **손쉬운 사용**과 **화면 기록**에서 Aside 를 켜고 Aside 를 다시 실행한다.
4. `Settings > Capabilities > Integration` 의 **Computer Use** 는 끈다. 켜 두면 어사이드가 자체 방식을 쓸 수 있다.

확인: 새 작업에서 "vmouse 로 계산기에서 7 더하기 8 해줘" 라고 시킨다. 파란 커서가 움직이면 된 것이다.
