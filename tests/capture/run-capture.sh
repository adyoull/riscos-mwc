# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Needs 121/ and 122/ (each with pi.elf and MWC,ffa) here, and qemu-system-arm.
for b in 121 122; do for n in 300 2000 8000; do
cp $b/MWC,ffa img.bin; A=0x$(arm-none-eabi-nm $b/pi.elf | awk '$3=="capture"{print $1}')
arm-none-eabi-as --defsym NPG=$n --defsym B22=$((b-121)) capture.s -o c.o && arm-none-eabi-ld -Ttext=0x40100000 c.o -o c.elf --defsym=capture_a="img+$A"
echo "1.${b#1}, $n pages: $(timeout 20 qemu-system-arm -M virt -cpu cortex-a15 -m 256 -nographic -no-reboot -kernel c.elf 2>&1 | tr -d '\0')"
done; done
