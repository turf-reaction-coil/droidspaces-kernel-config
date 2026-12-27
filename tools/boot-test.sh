#!/usr/bin/env bash
# boot-test.sh <Image>: boots the kernel in QEMU and runs init.sh in it
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); work=$(mktemp -d)
ports=http://ports.ubuntu.com/ubuntu-ports
deb=$(curl -fsSL $ports/dists/jammy/main/binary-arm64/Packages.gz | gzip -dc | sed -n 's/^Filename: \(.*busybox-static_.*\)/\1/p' | head -1)
curl -fsSL -o "$work/busybox.deb" "$ports/$deb" && dpkg-deb -x "$work/busybox.deb" "$work/deb"
mkdir -p "$work/root/bin"; cp "$(find "$work/deb" -name busybox -type f | head -1)" "$work/root/bin/busybox"
install -m755 "$here/init.sh" "$work/root/init"; mkdir "$work/root/dev"
aarch64-linux-gnu-gcc -O2 -static -pthread -o "$work/root/pi_test" "$here/pi_test.c"
(cd "$work/root" && find . | cpio -o -H newc --quiet | gzip) > "$work/initrd.gz"
timeout 900 qemu-system-aarch64 -M virt -cpu cortex-a57 -smp 4 -m 2048 -nographic -no-reboot \
  -kernel "$1" -initrd "$work/initrd.gz" -append "console=ttyAMA0 panic=-1 loglevel=5" | tee boot.log
grep -q "TEST DONE" boot.log
! grep -qE "^FAIL|Kernel panic" boot.log
