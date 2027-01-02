#!/bin/sh
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Build the native MWC binaries from mwc.s, which includes src/*.s (GNU as, arm-none-eabi).
#   dist/MWC,ffa     Raspberry Pi 4 (Cortex-A72, generic timer)
#   dist/MWC-A9,ffa  Cortex-A9 (i.MX6, e.g. ARMX6): global/private timers
#   dist/test/MWC-Ti,ffa  Titanium (Cortex-A15, AM5728): a TEST build, not released
set -e
mkdir -p build dist dist/test
# The version is the build number: BUILD 105 -> "1.05", dated today.
B=$(sed -n 's/^ *\.equ BUILD, *\([0-9]*\).*/\1/p' mwc.s)
V="$((B / 100)).$(printf %02d $((B % 100)))"
D=${MWC_BUILD_DATE:-$(LC_ALL=C date +"%d %b %Y")}   # MWC_BUILD_DATE="28 Dec 2026": build a release again
TITEST=7                                  # the Titanium test build's number
cat > build/version.inc <<EOV
        .macro VER_HELP
        .ifdef PLAT_TI
        .asciz "MWC\\t\\t$V ($D) \\251 Andrew Youll; Titanium port Martin Eastwood (test $TITEST)"
        .else
        .asciz "MWC\\t\\t$V ($D) \\251 Andrew Youll"
        .endif
        .endm
        .macro VER_VAL
        .asciz "$V"
        .endm
        .macro VER_INFO
        PS "MWC $V: "
        .endm
EOV
echo "MWC version $V ($D), build $B"
arm-none-eabi-as mwc.s -o build/pi.o
arm-none-eabi-ld -T mwc.ld build/pi.o -o build/pi.elf
arm-none-eabi-objcopy -O binary build/pi.elf dist/MWC,ffa
arm-none-eabi-as --defsym PLAT_A9=1 mwc.s -o build/a9.o
arm-none-eabi-ld -T mwc.ld build/a9.o -o build/a9.elf
arm-none-eabi-objcopy -O binary build/a9.elf dist/MWC-A9,ffa
arm-none-eabi-as --defsym PLAT_TI=1 mwc.s -o build/ti.o
arm-none-eabi-ld -T mwc.ld build/ti.o -o build/ti.elf
arm-none-eabi-objcopy -O binary build/ti.elf dist/test/MWC-Ti,ffa
ls -l dist/MWC,ffa dist/MWC-A9,ffa dist/test/MWC-Ti,ffa
