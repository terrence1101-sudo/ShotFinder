#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -m)" != arm64 || "$(uname -s)" != Darwin ]]; then
  echo "请在 Apple 芯片 Mac 上构建。" >&2
  exit 1
fi
mkdir -p Build Build/SwiftCache
if [[ ! -f Vendor/Models/cn_clip_text.onnx ]]; then
  echo "请先运行 bash Tools/fetch.sh 获取离线模型与运行库。" >&2
  exit 1
fi
shasum -a 256 -c Vendor/SHA256SUMS
plutil -lint Info.plist
app="Build/镜头找片.app"
contents="$app/Contents"
res="$contents/Resources"
mkdir -p "$contents/MacOS" "$contents/Frameworks" "$res/Vendor/Models" "$res/Vendor/Notices" "$res/Assets/Covers"
cp Info.plist "$contents/"
swiftc -swift-version 5 -parse-as-library -module-cache-path Build/SwiftCache Tools/Icon.swift -o Build/icon
Build/icon Build/ShotFinder.iconset
iconutil -c icns Build/ShotFinder.iconset -o "$res/ShotFinder.icns"
clang -O3 -Wall -Wextra -Werror -Wno-deprecated-declarations -mmacosx-version-min=14.0 -I Vendor/include -c Sources/MLBridge.c -o Build/MLBridge.o
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O -whole-module-optimization -module-cache-path Build/SwiftCache \
  -import-objc-header Sources/MLBridge.h Sources/*.swift Build/MLBridge.o \
  -L Vendor/lib -lonnxruntime -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' \
  -o "$contents/MacOS/ShotFinder"
cp Assets/旅行片段.{mp4,srt} "$res/Assets/"
cp Assets/Covers/{0,1,2,3,4,5}.jpg "$res/Assets/Covers/"
for lib in libonnxruntime.dylib libsherpa-onnx-c-api.dylib; do
  cp "Vendor/lib/$lib" "$contents/Frameworks/$lib"
  codesign --force --sign - --timestamp=none "$contents/Frameworks/$lib"
done
for model in cn_clip_text.onnx cn_clip_vision.onnx sensevoice.onnx silero_vad.onnx tokens.txt vocab.txt; do
  cp -c "Vendor/Models/$model" "$res/Vendor/Models/$model" 2>/dev/null || cp "Vendor/Models/$model" "$res/Vendor/Models/$model"
done
cp Vendor/Notices/* "$res/Vendor/Notices/"
if [[ -f Docs/NOTICES.md ]]; then cp Docs/NOTICES.md "$res/Vendor/Notices/关于本软件.md"; fi
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
echo "完成  $PWD/$app"
