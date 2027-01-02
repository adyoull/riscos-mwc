# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# From the top of the repository, after build.sh: python3 tests/dips/dips_test.py (needs unicorn)
# Runs volt_tick, and volt_show's print, of the real A9 build in an emulator
import subprocess,struct
import random
from unicorn import *; from unicorn.arm_const import *
E='build/a9.elf'
sym={l.split()[2]:int(l.split()[0],16) for l in subprocess.check_output(['arm-none-eabi-nm',E],text=True).splitlines() if len(l.split())==3}
subprocess.check_call(['arm-none-eabi-objcopy','-O','binary',E,'build/MWC-A9.bin'])
code=open('build/MWC-A9.bin','rb').read()
eq={}
import re
import sys; sys.path.insert(0, 'tests'); from source import lines       # (the whole source, mwc.s and src/)
for l in lines():
    m=re.match(r'\s+\.equ\s+(\w+),\s*([0-9A-Fa-fx]+)\s*(@|$)',l)
    if m: eq.setdefault(m[1],int(m[2],0))
B=min(v for k,v in sym.items() if k in('volt_tick',))
base=0
print('volt_tick',hex(sym['volt_tick']))
u=Uc(UC_ARCH_ARM,UC_MODE_ARM); u.ctl_set_cpu_model(UC_CPU_ARM_CORTEX_A9)
load=0x200000 if False else 0
u.mem_map(0,0x40000); u.mem_write(0,code)
MW,HB,ANA,SC,ST=0x100000,0x110000,0x130000,0x140000,0x150000
for a in (MW,HB,ANA,SC,ST): u.mem_map(a,0x10000)
w=lambda a,v:u.mem_write(a,struct.pack('<I',v)); r=lambda a:struct.unpack('<I',u.mem_read(a,4))[0]
w(MW+eq['MW_HIST'],HB); w(MW+eq['MW_SC'],SC); w(HB+eq['HB_VANA'],ANA); u.mem_map(0x160000,0x10000); w(MW+eq['MW_EXT']+eq['EX_CCMVA'],0x160000); w(MW+eq['MW_EXT']+eq['EX_ANAVA'],ANA)
def tick(capped,bits,div,podf=0,ccsr=0,byp=0):
    w(0x160010,podf); w(0x16000C,ccsr)
    w(SC+eq['SC_CAPPED'],capped); w(ANA+0x170,0xFF606060|0 if 0 else bits); w(ANA,0x80002000|div|(byp<<16))
    regs=[0x1111*(i+1) for i in range(12)]
    for i,v in enumerate(regs): u.reg_write(UC_ARM_REG_R0+i,v)
    u.reg_write(UC_ARM_REG_R12,MW); u.reg_write(UC_ARM_REG_SP,ST+0x8000); u.reg_write(UC_ARM_REG_LR,0x3FF00)
    u.reg_write(UC_ARM_REG_CPSR,0x1D3|random.getrandbits(4)<<28); f=u.reg_read(UC_ARM_REG_CPSR); u.emu_start(sym['volt_tick'],0x3FF00,count=500)
    assert [u.reg_read(UC_ARM_REG_R0+i) for i in range(12)]==regs and u.reg_read(UC_ARM_REG_SP)==ST+0x8000 and u.reg_read(UC_ARM_REG_CPSR)==f
random.seed(1); exp=[0]*6
for i in range(20000):
    c=random.random()<.4; b=random.random()<.01; d=79 if c else 85
    bits=0xFF676767&~0x80808|(random.choice([8,0x800,0x80000,0x80800]) if b else 0)
    tick(int(c),bits,d); exp[0]+=1; exp[1]+=c
    if b: exp[2]+=1; exp[3]+=c; exp[4]=exp[0]; exp[5]=d*12
got=[r(HB+eq[k]) for k in('HB_VTK','HB_VTKCAP','HB_VBO','HB_VBOCAP','HB_VBOLAST','HB_VBOMHZ')]
print(got,exp)
for d,pf,cs,by,want in((85,0,0,0,1020),(79,0,0,0,948),(54,1,0,0,324),(85,0,0,1,24),(85,0,4,0,24),(85,0,0x104,0,396)):
    tick(0,0x800,d,pf,cs,by); assert r(HB+eq['HB_VBOMHZ'])==want,(want,r(HB+eq['HB_VBOMHZ']))
print('clock right in all 6 states'); T=r(HB+eq['HB_VTK']); w(HB+eq['HB_VTK'],T+180049); 
assert got==[int(x) for x in exp]
w(MW+eq['MW_SC'],0); u.mem_unmap(SC,0x10000)
# no control block: must count and not fault
w(ANA+0x170,0)
u.reg_write(UC_ARM_REG_R12,MW); u.reg_write(UC_ARM_REG_SP,ST+0x8000); u.reg_write(UC_ARM_REG_LR,0x3FF00); u.emu_start(sym['volt_tick'],0x3FF00,count=500)
assert r(HB+eq['HB_VTK'])==T+180050
# the print: from the entry's label 50 in *MWCVoltage (found by its first string)
s=code.index(b'i.MX6 CPU clock: PLL_ARM &')-4
out=[]
def swi(u,n,_):
    pc=u.reg_read(UC_ARM_REG_PC); op=struct.unpack('<I',u.mem_read(pc-4,4))[0]&0xDFFFF
    g=lambda i:u.reg_read(UC_ARM_REG_R0+i)
    if op==0x02:
        a=g(0); 
        while u.mem_read(a,1)[0]: out.append(chr(u.mem_read(a,1)[0])); a+=1
        u.reg_write(UC_ARM_REG_R0,a+1)
    elif op==0x03: out.append('\n')
    elif op==0xD8 or op==0xD4:
        t=(str(g(0)) if op==0xD8 else '%08X'%g(0)).encode(); u.mem_write(g(1),t+b'\0'); u.reg_write(UC_ARM_REG_R0,g(1)); u.reg_write(UC_ARM_REG_R1,g(1)+len(t))
    elif op==0: out.append(chr(g(0)&255))
    else: print('swi',hex(op),'at',hex(pc)); u.emu_stop()
u.hook_add(UC_HOOK_INTR,swi)
def show():
    out.clear(); w(ANA+0x140,0x00542A15); w(ANA+0x170,0xFF676767)
    sp=ST+0x7000
    for i in range(6): w(sp+4*i,0x3FF00)
    u.reg_write(UC_ARM_REG_SP,sp); u.reg_write(UC_ARM_REG_R9,HB); u.reg_write(UC_ARM_REG_R10,ANA); u.reg_write(UC_ARM_REG_R11,MW)
    u.emu_start(s,0x3FF00,count=200000); print(''.join(out))
show(); assert ', 3601 s ago' in ''.join(out) or ', 3600 s ago' in ''.join(out)
w(HB+eq['HB_VBO'],0); w(HB+eq['HB_VBOCAP'],0); w(HB+eq['HB_VBOMHZ'],0); show()
