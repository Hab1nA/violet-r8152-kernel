#!/bin/bash
# Build Image.gz for Xiaomi Redmi Note 7 Pro (violet) with RTL8152 enabled.
# Usage: ./build.sh <kernel-source-dir>
# The source dir must be Justadeayo/android_kernel_xiaomi_violet at commit
# 8bd37b072076bac61855ab3164aa25707dea23b5 (branch sixteen).
set -euo pipefail

SRC=${1:?usage: $0 <kernel-source-dir>}
CONFIG=${CONFIG:-$(cd "$(dirname "$0")" && pwd)/config/4.14.366-openela-violet-r8152.config}
OUT=${OUT:-out}

cd "$SRC"
export ARCH=arm64
export PATH=/usr/lib/llvm-14/bin:$PATH

command -v clang >/dev/null || { echo "clang not found (apt install clang-14 lld-14 llvm-14)"; exit 1; }
command -v aarch64-linux-gnu-gcc >/dev/null || { echo "aarch64-linux-gnu-gcc not found"; exit 1; }

mkdir -p "$OUT"
cp "$CONFIG" "$OUT/.config"
make O="$OUT" ARCH=arm64 olddefconfig

make -j"$(nproc)" O="$OUT" ARCH=arm64 \
    CC=clang \
    CLANG_TRIPLE=aarch64-linux-gnu- \
    CROSS_COMPILE=aarch64-linux-gnu- \
    CROSS_COMPILE_ARM32=arm-linux-gnueabi- \
    LLVM=1 LLVM_IAS=1 \
    Image.gz

ls -lh "$OUT/arch/arm64/boot/Image.gz"
grep -i r8152 "$OUT/System.map" | head -3
