#!/bin/sh
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Build the MWC modules from mwc.s (GNU as, arm-none-eabi).
#   dist/MWC,ffa     Raspberry Pi 4 (Cortex-A72, generic timer)
#   dist/MWC-A9,ffa  Cortex-A9 (i.MX6, e.g. ARMX6): global/private timers
set -e
mkdir -p build dist
# The version is the build number: BUILD 105 -> "1.05", dated today.
B=$(sed -n 's/^ *\.equ BUILD, *\([0-9]*\).*/\1/p' mwc.s)
V="$((B / 100)).$(printf %02d $((B % 100)))"
D=${MWC_BUILD_DATE:-$(LC_ALL=C date +"%d %b %Y")}
cat > build/version.inc <<EOV
        .macro VER_HELP
        .ifdef TI_POWER
        .asciz "MWC\t\t$V Titanium CPU1 power test ($D) Andrew Youll"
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
ls -l dist/MWC,ffa dist/MWC-A9,ffa
# Titanium target. Additions By Martin Eastwood
# SPDX-License-Identifier: MIT
arm-none-eabi-as --defsym PLAT_TI=1 --defsym TI_POWER=1 mwc.s -o build/power.o
arm-none-eabi-ld -T mwc.ld build/power.o -o build/power.elf
arm-none-eabi-objcopy -O binary build/power.elf dist/MWC-Power,ffa
ls -l dist/MWC-Power,ffa
