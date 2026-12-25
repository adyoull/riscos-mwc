# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Needs b120/ and b121/ (each with build/pi.elf and dist/MWC,ffa) here, and qemu-system-arm.
for b in ${1:-120 121}; do for c in 4 1 2 3 5 6 7 8; do
S=$(arm-none-eabi-nm b$b/build/pi.elf)
a(){ echo "$S" | awk -v n=$1 '$3==n{print "0x"$1}'; }
cp "b$b/dist/MWC,ffa" img.bin; arm-none-eabi-as --defsym CASE=$c --defsym B21=$((b-120)) lateabort.s -o h.o 2>&1 | grep -i error
arm-none-eabi-ld -Ttext=0x40100000 h.o -o h.elf --defsym=run_a="img+$(a run)" --defsym=sched_idle_a="img+$(a sched_idle)" --defsym=wk_vtab_a="img+$(a wk_vtab)"
rm -f ser; (sleep 2; echo "xp /1xw 0x48003000"; echo "xp /4xw 0x48003180"; echo "xp /38xw 0x48000130"; echo "xp /1xw 0x480000a4"; echo "xp /1xw 0x48000044"; echo quit) | timeout 8 qemu-system-arm -M virt,virtualization=on -cpu cortex-a15 -m 256 -display none -serial file:ser -monitor stdio -kernel h.elf 2>&1 | tr -d '\r' | grep -E '^0*48' > mon
U=$(arm-none-eabi-nm h.elf | awk '$3=="user"{print $1}')
echo "1.${b#1} case $c: $(cat ser)"; echo "   thread at $U"; sed 's/^/   /' mon
done; done
