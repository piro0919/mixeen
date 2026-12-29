#!/bin/bash
# Mixeen をビルドして Mixeen.app を作る。Xcode 本体は不要（Command Line Tools のみで動く）。
set -euo pipefail

cd "$(dirname "$0")"

APP="Mixeen.app"
# プロセスの音を取り出す API が 14.2 から
TARGET="arm64-apple-macos14.2"
VERSION="${MIXEEN_VERSION:-0.0.0}"

# 署名は固定した証明書で行う。暫定署名（`-`）だとビルドのたびに同一性が変わり、
# システムオーディオ録音の許可が毎回外れて開発が進まない。
# 証明書がなければ暫定署名に落とすが、そのときは許可を入れ直す必要がある
SIGN_IDENTITY="${MIXEEN_SIGN_IDENTITY:-Okigae Dev}"
if ! security find-identity -v -p codesigning | grep -q "$SIGN_IDENTITY"; then
  echo "警告: 証明書「${SIGN_IDENTITY}」が見つかりません。暫定署名にします（許可が外れます）" >&2
  SIGN_IDENTITY="-"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc \
  -parse-as-library \
  -target "$TARGET" \
  -swift-version 6 \
  -O \
  -framework AppKit \
  -framework CoreAudio \
  -framework ServiceManagement \
  -o "$APP/Contents/MacOS/Mixeen" \
  Sources/*.swift

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Mixeen</string>
  <key>CFBundleDisplayName</key><string>Mixeen</string>
  <key>CFBundleExecutable</key><string>Mixeen</string>
  <key>CFBundleIdentifier</key><string>io.kkweb.mixeen</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.2</string>
  <!-- Dock とアプリ切替に出さず、メニューバーだけに常駐させる -->
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key>
  <array><string>en</string><string>ja</string></array>
  <!-- 許可を求める画面の文言。.lproj を持たないので（Sources/Localization.swift 冒頭）
       日本語の環境でもこの英語が出る -->
  <key>NSAudioCaptureUsageDescription</key>
  <string>Mixeen captures the sound of the apps you turn down and plays it back at the volume you set. Nothing is recorded.</string>
</dict>
</plist>
PLIST

codesign --force --sign "$SIGN_IDENTITY" "$APP"

echo "できました: $(pwd)/${APP} — 署名 ${SIGN_IDENTITY}"
