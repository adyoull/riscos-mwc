# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# From the top of the repository, after build.sh: python3 tests/dips/cap_test.py (needs unicorn)
# Runs cap_auto of the real A9 build in an emulator: which *MWCClockCap MWC gives as it starts,
# with MWC$ClockCap unset, set to a speed, and off
import subprocess,struct,random
from unicorn import *; from unicorn.arm_const import *
E='build/a9.elf'
sym={l.split()[2]:int(l.split()[0],16) for l in subprocess.check_output(['arm-none-eabi-nm',E],text=True).splitlines() if len(l.split())==3}
subprocess.check_call(['arm-none-eabi-objcopy','-O','binary',E,'build/MWC-A9.bin'])
code=open('build/MWC-A9.bin','rb').read()
R=UC_ARM_REG_R0
def run(value):
    u=Uc(UC_ARCH_ARM,UC_MODE_ARM); u.ctl_set_cpu_model(UC_CPU_ARM_CORTEX_A9)
    u.mem_map(0,0x40000); u.mem_write(0,code); u.mem_map(0x150000,0x10000)
    u.mem_write(0x150000,bytes(random.getrandbits(8) for _ in range(0x10000)))
    said=[]
    def text(a):
        s=b''
        while u.mem_read(a,1)[0]: s+=u.mem_read(a,1); a+=1
        return s.decode('latin-1')
    def swi(u,n,_):
        op=struct.unpack('<I',u.mem_read(u.reg_read(UC_ARM_REG_PC)-4,4))[0]&0xDFFFF
        f=u.reg_read(UC_ARM_REG_CPSR)&~(1<<28)
        if op==0x23:
            assert text(u.reg_read(R))=='MWC$ClockCap'
            if value is None: f|=1<<28; u.reg_write(R+2,random.getrandbits(32))
            else:
                assert len(value)<=u.reg_read(R+2)
                u.mem_write(u.reg_read(R+1),value.encode()); u.reg_write(R+2,len(value))
        elif op==5: said.append(text(u.reg_read(R)))
        else: raise SystemExit('SWI &%X'%op)
        u.reg_write(UC_ARM_REG_CPSR,f)
    u.hook_add(UC_HOOK_INTR,swi)
    regs=[0x1111*(i+1) for i in range(13)]
    for i,v in enumerate(regs): u.reg_write(R+i,v)
    u.reg_write(UC_ARM_REG_CPSR,0x1D3); u.reg_write(UC_ARM_REG_SP,0x158000); u.reg_write(UC_ARM_REG_LR,0x3FF00)
    u.emu_start(sym['cap_auto'],0x3FF00,count=2000)
    assert u.reg_read(UC_ARM_REG_PC)==0x3FF00 and u.reg_read(UC_ARM_REG_SP)==0x158000
    assert [u.reg_read(R+i) for i in range(13)]==regs and not u.reg_read(UC_ARM_REG_CPSR)>>28&1
    return said
T=' { > null: }'
for v,want in ((None,['MWCClockCap 852'+T]),('',['MWCClockCap 852'+T]),('852',['MWCClockCap 852'+T]),('948',['MWCClockCap 948'+T]),
               ('660',['MWCClockCap 660'+T]),('off',[]),('OFF',[]),('0',[])):
    got=run(v); print(repr(v),got); assert got==want
print('PASS')
