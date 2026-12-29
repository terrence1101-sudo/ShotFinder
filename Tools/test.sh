#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build/SwiftCache
if [[ "${1:-}" == "--extended" ]]; then bash Tests/fixtures.sh; fi
shasum -a 256 -c Vendor/SHA256SUMS > Build/test-dependencies.log
clang -O3 -Wall -Wextra -Werror -Wno-deprecated-declarations -mmacosx-version-min=14.0 -I Vendor/include -c Sources/MLBridge.c -o Build/TestBridge.o
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -DTESTING -O -module-cache-path Build/SwiftCache \
  -import-objc-header Sources/MLBridge.h Sources/{Library,Encoders,Detection,Indexer,Search,Playback,Studio}.swift \
  Tests/Regression.swift Build/TestBridge.o -L Vendor/lib -lonnxruntime -lsherpa-onnx-c-api \
  -Xlinker -rpath -Xlinker "$PWD/Vendor/lib" -o Build/Regression
Build/Regression "$@"
