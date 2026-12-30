#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
WORK_DIR="$PWD"
KERNEL_DIR="$WORK_DIR/hollywood-kernelsu-next"
CLANG_DIR="$WORK_DIR/toolchain/clang-r450784e"
OBJ_DIR="$WORK_DIR/build/obj"
OUT_DIR="$WORK_DIR/build/hollywood-kernelsu-next"
CLANG_URL="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/master-kernel-build-2022/clang-r450784e.tar.gz"

deps() {
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    build-essential bc bison flex libssl-dev libelf-dev dwarves cpio rsync kmod ccache \
    gcc-aarch64-linux-gnu device-tree-compiler python3
}

toolchain() {
  [ -x "$CLANG_DIR/bin/clang" ] && return
  mkdir -p "$CLANG_DIR"
  curl -fsSL --retry 3 "$CLANG_URL" | tar -xz -C "$CLANG_DIR"
}

source_tree() {
  [ -d "$KERNEL_DIR" ] && return
  git clone -q --depth 1 https://github.com/URFAVF3MBOY/hollywood-kernelsu-next.git "$KERNEL_DIR"
}

deps & P1=$!
toolchain & P2=$!
source_tree & P3=$!
wait $P1
wait $P2
wait $P3

export PATH="$CLANG_DIR/bin:$PATH"
export KBUILD_BUILD_USER=fish KBUILD_BUILD_HOST=hollywood
export CCACHE_DIR="${CCACHE_DIR:-$WORK_DIR/ccache}" CCACHE_MAXSIZE=2G CCACHE_COMPILERCHECK=content
MAKE=(make -k -C "$KERNEL_DIR" O="$OBJ_DIR" -j"$(nproc)" ARCH=arm64 LLVM=1 LLVM_IAS=1 "REAL_CC=ccache clang"
  CROSS_COMPILE=aarch64-linux-gnu-)

mkdir -p "$OBJ_DIR"
cp kernelsu.config "$OBJ_DIR/.config"
"${MAKE[@]}" olddefconfig
for opt in CONFIG_KSU=y CONFIG_KSU_SYSCALL_TABLE_HOOK=y CONFIG_MODVERSIONS=y; do
  grep -qx "$opt" "$OBJ_DIR/.config" || { echo "$opt missing"; exit 1; }
done
diff <(sort kernelsu.config) <(sort "$OBJ_DIR/.config") || true

ccache -z
"${MAKE[@]}" Image
ccache -s

mkdir -p "$OUT_DIR"
cd "$OBJ_DIR"
cp arch/arm64/boot/Image System.map Module.symvers .config "$OUT_DIR/"
grep -c ' ksu_' System.map
