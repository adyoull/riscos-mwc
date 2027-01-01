# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
# run.sh pi2|pi3 FILES.bin : boots one in the background
M=$1; F=$2; rm -f $M.ser
A="-display none -serial file:$M.ser -qmp unix:$M.sock,server,nowait -d guest_errors -D $M.log -device loader,file=$F,addr=0x3e000000,force-raw=on"
if [ $M = pi2 ]; then pkill -f 'M raspi2b'; sleep 1; setsid qemu-system-aarch64 -M raspi2b -kernel q1.img $A >$M.out 2>&1 &
else pkill -f 'M raspi3b'; sleep 1; setsid qemu-system-aarch64 -M raspi3b -device loader,file=stub32.bin,addr=0x300,force-raw=on -device loader,addr=0x300,cpu-num=0 -device loader,addr=0x300,cpu-num=1 -device loader,addr=0x300,cpu-num=2 -device loader,addr=0x300,cpu-num=3 -device loader,file=q1.img,addr=0x8000,force-raw=on $A >$M.out 2>&1 &
fi
