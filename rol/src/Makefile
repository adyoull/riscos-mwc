# MWC for RISC OS on Linux (MWCL): the module, on the ROL test bed's C module
# framework (common/, from riscos-linux modules/common). Needs the
# riscos-crossdev toolchain: RISCOS_TOOLCHAIN=.../riscos-crossdev-toolchain-...
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
RISCOS_TOOLCHAIN ?= /opt/rcd/riscos-crossdev-toolchain-1.15-mwc4-x86_64-linux
T := $(RISCOS_TOOLCHAIN)/bin/arm-riscos-gnueabihf-
CC := $(T)gcc
AS := $(T)as
OBJCOPY := $(T)objcopy
NM := $(T)nm
OUT ?= out
CFLAGS := -O2 -marm -march=armv7-a -mno-unaligned-access -fpie -fvisibility=hidden \
          -mgeneral-regs-only -ffreestanding -fno-common -fno-stack-protector \
          -fno-asynchronous-unwind-tables -fno-unwind-tables -nostdinc \
          -isystem $(shell $(CC) -print-file-name=include) \
          -Wall -Wextra -Werror -Icommon
LDFLAGS := -nostdlib -static -Wl,--no-dynamic-linker -Wl,-T,common/module.ld \
           -Wl,--build-id=none -Wl,-z,norelro
OBJS := $(OUT)/header.o $(OUT)/mwcl.o $(OUT)/helper.o $(OUT)/cmodule.o

all: $(OUT)/MWC,ffa

$(OUT):
	mkdir -p $@
$(OUT)/header.o: header.s common/cmodule.inc | $(OUT)
	$(AS) -I common -o $@ $<
$(OUT)/%.o: %.c mwcl.h common/cmodule.h | $(OUT)
	$(CC) $(CFLAGS) -c -o $@ $<
$(OUT)/cmodule.o: common/cmodule.c common/cmodule.h | $(OUT)
	$(CC) $(CFLAGS) -c -o $@ $<
$(OUT)/MWC.elf: $(OBJS) common/module.ld
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $(OBJS) -lgcc
$(OUT)/MWC-at64k.elf: $(OBJS) common/module.ld
	$(CC) $(CFLAGS) $(LDFLAGS) -Wl,--defsym=__link_base=0x10000 -o $@ $(OBJS) -lgcc
$(OUT)/MWC,ffa: $(OUT)/MWC.elf $(OUT)/MWC-at64k.elf common/check-pic.py
	$(OBJCOPY) -O binary $(OUT)/MWC.elf $(OUT)/m0.bin
	$(OBJCOPY) -O binary $(OUT)/MWC-at64k.elf $(OUT)/m1.bin
	python3 -B common/check-pic.py $(OUT)/m0.bin $(OUT)/m1.bin 0x10000 \
	  0x$$($(NM) $(OUT)/MWC.elf | awk '$$3=="__got_start"{print $$1}') \
	  0x$$($(NM) $(OUT)/MWC.elf | awk '$$3=="__got_end"{print $$1}')
	cp $(OUT)/m0.bin $@
clean:
	rm -rf $(OUT)
