#!/usr/bin/env bash
# Builds the Rust core for iOS and packages it for the app:
#   ios/WorkoutCoreBindings/Frameworks/WorkoutCoreFFI.xcframework
#   ios/WorkoutCoreBindings/Sources/WorkoutCore/WorkoutCore.swift (generated)
# Run from anywhere. Requires the Rust toolchain (see rust-toolchain.toml) and Xcode.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export IPHONEOS_DEPLOYMENT_TARGET=17.0
LIB=libworkout_ffi
TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim)
BIND_DIR=ios/WorkoutCoreBindings
OUT=target/uniffi-swift
XCF="$BIND_DIR/Frameworks/WorkoutCoreFFI.xcframework"

echo "==> Building static libraries for iOS"
for t in "${TARGETS[@]}"; do
  cargo build --release --lib -p workout-ffi --target "$t"
done

echo "==> Building host library and uniffi-bindgen"
cargo build --release -p workout-ffi

echo "==> Generating Swift bindings"
rm -rf "$OUT"
mkdir -p "$OUT/headers"
target/release/uniffi-bindgen generate \
  --library "target/release/$LIB.dylib" \
  --language swift \
  --out-dir "$OUT"

mkdir -p "$BIND_DIR/Sources/WorkoutCore"
cp "$OUT/WorkoutCore.swift" "$BIND_DIR/Sources/WorkoutCore/WorkoutCore.swift"
cp "$OUT/WorkoutCoreFFI.h" "$OUT/headers/"
cp "$OUT/WorkoutCoreFFI.modulemap" "$OUT/headers/module.modulemap"

echo "==> Creating XCFramework"
rm -rf "$XCF"
mkdir -p "$(dirname "$XCF")"
xcodebuild -create-xcframework \
  -library "target/aarch64-apple-ios/release/$LIB.a" -headers "$OUT/headers" \
  -library "target/aarch64-apple-ios-sim/release/$LIB.a" -headers "$OUT/headers" \
  -output "$XCF"

echo "==> Done: $XCF"
