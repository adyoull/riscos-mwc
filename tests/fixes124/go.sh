# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# go.sh VERSIONDIR(MWC,ffa + pi.elf) B24(0|1)
E=$1/pi.elf; cp $1/MWC,ffa img.bin
s(){ echo "img+0x$(arm-none-eabi-nm $E | awk -v s=$1 '$3==s{print $1}')"; }
q="qemu-system-arm -M virt -cpu cortex-a15 -m 256 -nographic -no-reboot"
b(){ arm-none-eabi-as $2 $1.S -o $1.o && arm-none-eabi-ld -Ttext=0x40100000 $1.o -o $1.elf --defsym=wake_a="$(s sc_wake)" --defsym=kill_a="$(s kill_entry)" --defsym=wkstart_a="$(s wk_start)" --defsym=free_a="$(s free_task)" --defsym=exith_a="$(s exit_h)" --defsym=wkcommon_a="$(s wk_common)" --defsym=lock_a="$(s sc_lock)" --defsym=unlock_a="$(s sc_unlock)" --defsym=push_a="$(s sc_push)"; }
for o in 0 1; do b ft "--defsym ORDER=$o --defsym ADDR=0x9a10" && echo "futex $o: $(timeout 10 $q -kernel ft.elf 2>&1|tr -d '\0')"; done
for o in 0 1; do b kt "--defsym BUSY=$o" && echo "kill, busy $o: $(timeout 20 $q -kernel kt.elf 2>&1|tr -d '\0')"; done
for o in 1 0; do b et "--defsym MAPPED=$o" && echo "exit handler, mapped $o: $(timeout 20 $q -kernel et.elf 2>&1|tr -d '\0')"; done
b wt "--defsym B24=$2" && timeout 60 $q -smp 2 -kernel wt.elf 2>&1|tr -d '\0'
