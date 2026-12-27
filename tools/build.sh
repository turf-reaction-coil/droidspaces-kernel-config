#!/usr/bin/env bash
# build.sh <stock|patches> [kasan]: builds a test kernel from the source tree ./linux
set -euo pipefail
variant=$1 kasan=${2:-}
repo=$(cd "$(dirname "$0")/.." && pwd)
cd linux
[ "$variant" = stock ] || for p in "$repo/$variant"/5.10/*.patch; do git apply --verbose "$p"; done
export ARCH=arm64 LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu- KCFLAGS=-Wno-error
make -s gki_defconfig
# LTO and CFI only cost build time here. /dev and the PL011 console are for QEMU.
./scripts/config -d LTO_CLANG_FULL -d LTO_CLANG_THIN -e LTO_NONE -d CFI_CLANG \
  -e DEVTMPFS -e SERIAL_AMBA_PL011 -e SERIAL_AMBA_PL011_CONSOLE
if [ "$variant" != stock ]; then ./scripts/config -e CFS_BANDWIDTH -e CGROUP_PIDS; fi
if [ "$variant" = patches ]; then
  # As in the real build, only listed symbols are exported: the patch hides the new ones from genksyms.
  cat android/abi_gki_aarch64* 2>/dev/null | grep -E '^ +[A-Za-z_0-9]+$' | sort -u | sed '1i [abi_symbol_list]' > "$PWD/symbols.list"
  ./scripts/config -e CGROUP_DEVICE -e CGROUP_PERF -e CGROUP_NET_CLASSID \
    -e TRIM_UNUSED_KSYMS --set-str UNUSED_KSYMS_WHITELIST "$PWD/symbols.list"
fi
if [ -n "$kasan" ]; then
  ./scripts/config -e KASAN -e KASAN_GENERIC -d KASAN_HW_TAGS -d KASAN_SW_TAGS -e DEBUG_LIST -d DEBUG_INFO -d DEBUG_INFO_BTF
fi
make -s olddefconfig
[ "$variant" = stock ] || { grep -x CONFIG_CFS_BANDWIDTH=y .config; grep -x CONFIG_CGROUP_PIDS=y .config; }
if [ -n "$kasan" ]; then grep -x CONFIG_KASAN_GENERIC=y .config; fi
make -s -j"$(nproc)" Image
mkdir -p ../out
cp .config vmlinux.symvers arch/arm64/boot/Image ../out/
[ -n "$kasan" ] || python3 "$repo/tools/layout.py" vmlinux > ../out/layout.txt
wc -l ../out/vmlinux.symvers
