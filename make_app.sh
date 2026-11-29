#!/bin/bash
# AP-U70 Remote.app を build/ に作る。Xcode.app が入っていれば DEVELOPER_DIR で使う。
# UNIVERSAL=1 ./make_app.sh で、配布用の arm64 + x86_64 版を作る。
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
ARGS=(-c release)
[ "${UNIVERSAL:-0}" = 1 ] && ARGS+=(--arch arm64 --arch x86_64)
swift build "${ARGS[@]}" --product APU70Remote 2>&1 | grep -v "ld: warning" | tail -3
BIN="$(swift build "${ARGS[@]}" --show-bin-path 2>/dev/null)/APU70Remote"
APP="build/AP-U70 Remote.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/APU70Remote"
[ -f icon/AppIcon.icns ] || icon/make_icns.sh >/dev/null
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE"
# ビルド環境のパスなどのデバッグ情報を取り除く
strip -S -x "$APP/Contents/MacOS/APU70Remote"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>AP-U70 Remote</string>
  <key>CFBundleDisplayName</key><string>AP-U70 Remote</string>
  <key>CFBundleIdentifier</key><string>local.apu70.remote</string>
  <key>CFBundleExecutable</key><string>APU70Remote</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.1</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>非公式ツール。製造元とは無関係です。</string>
</dict></plist>
P
codesign --force --sign - --identifier local.apu70.remote "$APP" >/dev/null 2>&1 || echo "(ad-hoc署名に失敗。起動時に警告が出る場合があります)"
echo "作成: $PWD/$APP"
