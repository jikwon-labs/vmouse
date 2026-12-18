#!/bin/bash
# 새 버전을 배포한다: 버전 올리기, 시험, 서명과 공증, 커밋과 태그, push, GitHub 릴리스(vmouse.dmg 첨부).
#   scripts/release.sh 0.9.0             예) 0.9.0 배포. 올리기 전에 한 번 묻는다
#   DRY_RUN=1 scripts/release.sh 0.9.0   공증까지만 하고 버전을 되돌린다. 커밋, push, 릴리스는 하지 않는다
# 필요한 것: main 의 깨끗한 작업 트리, Developer ID 인증서, 공증 계정(symboard-notary), 로그인된 gh
# 화면 시험은 여기서 하지 않는다. 배포 전에 가상 맥에서 test/all.sh screen 을 돌린다.
set -euo pipefail
cd "$(dirname "$0")/.."
NEW="${1:-}"; NEW="${NEW#v}"; FILE=src/Update.swift; DRY="${DRY_RUN:-0}"
CUR="$(sed -nE 's/^let version = "([0-9.]+)".*/\1/p' $FILE)"
die(){ echo "release: $*" >&2; exit 1; }
[[ "$NEW" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "버전을 x.y.z 로 준다(지금 $CUR)"
[ "$NEW" != "$CUR" ] && [ "$(printf '%s\n%s\n' "$CUR" "$NEW" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)" = "$NEW" ] || die "$NEW 는 지금 버전 $CUR 보다 높아야 한다"
if [ "$DRY" != 1 ]; then
  [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || die "main 에서 실행한다"
  [ -z "$(git status --porcelain)" ] || die "커밋하지 않은 변경이 있다"
  git fetch --quiet origin main --tags
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "origin/main 과 다르다"
  ! git rev-parse -q --verify "refs/tags/v$NEW" >/dev/null || die "태그 v$NEW 가 이미 있다"
  gh auth status >/dev/null 2>&1 || die "gh 로그인이 필요하다"
fi
put(){ sed -i '' -E "s/^(let version = \")[0-9.]+/\1$1/" $FILE; }
NOTES="$(mktemp)"; KEEP=0; trap '[ $KEEP = 1 ] || { put "$CUR"; ./build.sh >/dev/null 2>&1; }; rm -f "$NOTES"' EXIT   # 올리지 않았으면 이 맥의 vmouse 도 원래 버전으로
echo "== $CUR -> $NEW"; put "$NEW"
echo "== 시험"; test/all.sh
echo "== 서명과 공증(몇 분 걸림)"; NOTARIZE=1 scripts/bundle.sh
if [ "$DRY" = 1 ]; then echo "== DRY_RUN: out/release/vmouse.dmg 까지 만들었다. 올리지 않았다"; exit 0; fi
PREV="$(git describe --tags --abbrev=0 2>/dev/null || true)"
{ echo "## 바뀐 것"; git log --no-merges --pretty='- %s' ${PREV:+"$PREV..HEAD"}
  echo; echo "## 설치"; echo "\`vmouse.dmg\` 를 열어 \`vmouse.app\` 을 Applications 폴더로 끌어 옮기고, 응용 프로그램 폴더에서 한 번 연다. 이미 쓰고 있으면 덮어쓰고 AI 세션을 새로 연다."
  echo; echo "Developer ID 로 서명하고 애플 공증을 받았다. Apple Silicon, macOS 14.2 이상에서 열리며 macOS 27.2 에서 확인했다."; } > "$NOTES"
cat "$NOTES"
if [ "${YES:-0}" != 1 ]; then read -r -p "v$NEW 를 커밋하고 올릴까요? [y/N] " ok; [[ "$ok" = [yY] ]] || die "취소했다"; fi
KEEP=1
git add $FILE; git commit -q -m "chore: v$NEW 배포"; git tag -a "v$NEW" -m "vmouse $NEW"
git push origin main "v$NEW"
gh release create "v$NEW" out/release/vmouse.dmg --title "vmouse $NEW" --notes-file "$NOTES"
