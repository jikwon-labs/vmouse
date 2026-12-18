#!/bin/bash
# 나눠 줄 out/release/vmouse.app 을 만든다. Developer ID 인증서가 있어야 한다.
#   scripts/bundle.sh               서명까지
#   NOTARIZE=1 scripts/bundle.sh    애플 공증까지 받고 vmouse.zip 을 만든다(몇 분 걸림)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(sed -nE 's/^let version = "([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' src/Update.swift)"
[ -n "$VERSION" ] || { echo "src/Update.swift 에서 버전을 읽지 못했다" >&2; exit 1; }
MINOS=14.2   # 딸린 창을 빼고 찍는 설정이 이 버전부터 있다
ID="${SIGN_IDENTITY:-Developer ID Application: jikwon seo (K6599UJ4KM)}"
IDENTITIES="$(security find-identity -v -p codesigning)"; grep -qF "$ID" <<<"$IDENTITIES" || { echo "인증서가 없다: $ID" >&2; exit 1; }

OUT=out/release; APP=$OUT/vmouse.app; ZIP=$OUT/vmouse.zip
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp design/vmouse.icns "$APP/Contents/Resources/"   # 모양은 scripts/icon.swift 로 바꾼다
swiftc -swift-version 5 -O -target "arm64-apple-macos$MINOS" src/*.swift -o "$APP/Contents/MacOS/vmouse"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>vmouse</string>
  <key>CFBundleDisplayName</key><string>vmouse</string>
  <key>CFBundleIdentifier</key><string>local.vmouse.app</string>
  <key>CFBundleExecutable</key><string>vmouse</string>
  <key>CFBundleIconFile</key><string>vmouse</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$(git rev-list --count HEAD)</string>
  <key>LSMinimumSystemVersion</key><string>$MINOS</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --options runtime --timestamp --sign "$ID" "$APP"
codesign --verify --strict "$APP"
echo "만듦: $APP ($VERSION)"
[ "${NOTARIZE:-0}" = 1 ] || exit 0
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "${NOTARY_PROFILE:-symboard-notary}" --wait | tee "$OUT/notary.log"
grep -q 'status: Accepted' "$OUT/notary.log" || { echo "공증을 받지 못했다" >&2; exit 1; }
xcrun stapler staple "$APP"
rm "$ZIP"; ditto -c -k --keepParent "$APP" "$ZIP"   # 공증 결과를 붙인 앱으로 다시 묶는다
spctl -a -vv "$APP"
echo "공증됨: $ZIP"
