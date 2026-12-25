#!/bin/sh
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Runs capture.s against folders holding MWC,ffa and its pi.elf: run-capture.sh FOLDER ...
run() { d=$1; n=$2; m=$3; cp $d/MWC,ffa img.bin
a=0x$(arm-none-eabi-nm $d/pi.elf | awk '$3=="capture"{print $1}'); g=0x$(arm-none-eabi-nm $d/pi.elf | awk '$3=="grown_only"{print $1}')
[ $g = 0x ] && g=0x0
arm-none-eabi-as --defsym NPG=$n --defsym B22=$b22 $m c.S -o c.o && arm-none-eabi-ld -Ttext=0x40100000 c.o -o c.elf --defsym=capture_a="img+$a" --defsym=grown_a="img+$g"
echo "$d, $n pages $m: $(timeout 20 qemu-system-arm -M virt -cpu cortex-a15 -m 256 -nographic -no-reboot -kernel c.elf 2>&1 | tr -d '\0')"; }
for d in "$@"; do b22=1; [ "$d" = 121 ] && b22=0
for n in 300 2000 8000; do run $d $n ""; done
[ $b22 = 1 ] && for m in 1 2 3 4; do run $d 2000 "--defsym MODE=$m"; done; done
