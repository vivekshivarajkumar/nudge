#!/bin/sh
# Builds the Tor part (app/tor) for Android phones, or for this Mac with "mac",
# which only the tests use. Needs Rust with the Android targets, and the NDK.
set -eu
cd "$(dirname "$0")/.."
OWN="$PWD/build/olm-rustup/toolchains/stable-aarch64-apple-darwin/bin"
[ -d "$OWN" ] && export PATH="$OWN:$PATH" RUSTUP_TOOLCHAIN=
export CARGO_TARGET_DIR="$PWD/build/tor/target" CARGO_HOME="$PWD/build/tor/cargo" CARGO_INCREMENTAL=0
# No names of folders on this computer in what people install.
export RUSTFLAGS="--remap-path-prefix=$PWD=. --remap-path-prefix=$HOME=."
build() { (cd tor && cargo build --release --locked --target "$1"); }
if [ "${1:-}" = mac ]; then
  build aarch64-apple-darwin
  exit
fi
NDK=${NDK:-$HOME/Library/Android/sdk/ndk/28.2.13676358}
BIN=$(echo "$NDK"/toolchains/llvm/prebuilt/*/bin)
one() { # Rust's name, clang's name, Android's name
  up=$(echo "$1" | tr 'a-z-' 'A-Z_'); low=$(echo "$1" | tr - _)
  export "CC_$low=$BIN/${2}26-clang" "AR_$low=$BIN/llvm-ar" \
    "CARGO_TARGET_${up}_LINKER=$BIN/${2}26-clang"
  RUSTFLAGS="$RUSTFLAGS -C link-arg=-Wl,-z,max-page-size=16384" build "$1"
  mkdir -p "android/app/src/main/jniLibs/$3"
  cp "$CARGO_TARGET_DIR/$1/release/libnudge_tor.so" "android/app/src/main/jniLibs/$3/"
}
one aarch64-linux-android aarch64-linux-android arm64-v8a
one armv7-linux-androideabi armv7a-linux-androideabi armeabi-v7a
