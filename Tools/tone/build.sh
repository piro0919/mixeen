#!/bin/bash
# 確かめるための音を出すアプリを build/ に作る。引数の名前ごとに別のアプリになる: ToneA ToneB …
set -euo pipefail
cd "$(dirname "$0")/../.."
for name in "$@"; do
  app="build/$name.app"
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS"
  swiftc -parse-as-library -O -target arm64-apple-macos14.2 \
    -framework AudioToolbox -framework CoreAudio -o "$app/Contents/MacOS/$name" Tools/tone/main.swift
  /usr/libexec/PlistBuddy \
    -c "Add CFBundleName string $name" -c "Add CFBundleExecutable string $name" \
    -c "Add CFBundleIdentifier string io.kkweb.mixeen.$name" -c "Add CFBundlePackageType string APPL" \
    -c "Add LSUIElement bool true" "$app/Contents/Info.plist" >/dev/null
  codesign --force --sign - "$app"
done
