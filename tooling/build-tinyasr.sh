#!/usr/bin/env bash
# Rebuild the vendored TinyASR JNI library for Android (arm64-v8a and x86_64).
#
# Needs the upstream source at commit 82df8aaa266baacd80f54f80459028dd24e55b31
# (Apache-2.0) and the Rust targets aarch64-linux-android / x86_64-linux-android.
# The upstream source is not committed; point TINYASR_SRC at a checkout, e.g.:
#   git clone https://github.com/dkaraush/tinyasr /path/to/tinyasr-src
#   TINYASR_SRC=/d/V-Coding/_tools/tmp/tinyasr-src bash tooling/build-tinyasr.sh
# Outputs: app/android/app/src/main/jniLibs/<abi>/libtinyasr_jni.so
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${TINYASR_SRC:-/d/V-Coding/_tools/tmp/tinyasr-src}"
NDK="${ANDROID_NDK_HOME:-${ANDROID_HOME:-/c/Users/HAOHAO/AppData/Local/Android/Sdk}/ndk/28.2.13676358}"
HOST_TAG="windows-x86_64"
BIN="$NDK/toolchains/llvm/prebuilt/$HOST_TAG/bin"
JNI_SRC="$ROOT/app/android/app/src/main/cpp/tinyasr_jni.c"

if [ ! -f "$SRC/Cargo.toml" ]; then
  echo "build-tinyasr: upstream source not found at $SRC (set TINYASR_SRC)" >&2
  exit 1
fi

export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$BIN/aarch64-linux-android26-clang.cmd"
export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER="$BIN/x86_64-linux-android26-clang.cmd"

build_abi() {
  local rust_target="$1" abi="$2" clang="$3"
  echo "==> $abi ($rust_target)"
  (cd "$SRC" && cargo build --release --features c-api --target "$rust_target")
  local lib="$SRC/target/$rust_target/release/libtinyasr.a"
  local out="$ROOT/app/android/app/src/main/jniLibs/$abi/libtinyasr_jni.so"
  mkdir -p "$(dirname "$out")"
  "$BIN/$clang" -shared -fPIC -O2 \
    -I "$SRC/include" \
    -I "$NDK/toolchains/llvm/prebuilt/$HOST_TAG/sysroot/usr/include" \
    "$JNI_SRC" \
    -Wl,--whole-archive "$lib" -Wl,--no-whole-archive \
    -llog -lm -o "$out"
  "$BIN/llvm-strip.exe" --strip-unneeded "$out"
  ls -l "$out"
}

build_abi aarch64-linux-android arm64-v8a aarch64-linux-android26-clang.cmd
build_abi x86_64-linux-android x86_64 x86_64-linux-android26-clang.cmd
