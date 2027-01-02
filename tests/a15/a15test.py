#!/usr/bin/env python3
"""The Titanium build's erratum 798181 routines (a15_tlb, a15_dummy, ti_ring,
l1_answer), taken from titanium.inc and src/ as they are, on QEMU's "virt"
machine with two Cortex-A15s. It checks the handshake between the cores. On a busy computer a virtual core
can be held up for over 5 ms, and "noanswer" isn't 0: run it again on a quiet one. QEMU
doesn't have the erratum, so it can't show that the erratum is cured.
Needs arm-none-eabi binutils and qemu-system-arm. Run: python3 tests/a15/a15test.py
Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE)."""
import os, re, subprocess, sys, tempfile
TOP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, TOP + '/tests'); import source; m = ''.join(source.lines()); t = open(TOP + '/titanium.inc').read()
def cut(s, a, b): i = s.index(a); return s[i:s.index(b, i)]
equ = '\n'.join(l for l in m.split('\n') if re.match(r'\s*\.equ (MW_|EX_|SC_|D2_|WH_|DOORBELL)\w*,', l)
                and not re.search(r'SC_A15|EX_PHMODE', l))
equ += '\n' + '\n'.join(l for l in m.split('\n') if re.search(r'\.equ SC_A15', l))
equ += '\n' + '\n'.join(l for l in t.split('\n') if re.match(r'\s*\.equ TI_DOOR', l))
rd = '.macro RDCNT lo, hi\n mrrc p15, 1, \\lo, \\hi, c14\n .endm\n'
code = cut(t, 'a15_tlb:', '@ *MWCInfo: what') + cut(t, 'ti_ring:', '@ Once on core 1') + cut(m, 'l1_answer:', '@ (b120) This core')
# QEMU's A15 says it is a fixed chip (its REVIDR has bit 4 set); the AM5728's is 0
rev = 'mrc     p15, 0, r0, c0, c0, 6'
assert code.count(rev) == 1
code = code.replace(rev, 'ldr r0, =revidr\n ldr r0, [r0]')
src = '.syntax unified\n.arch armv7ve\n.fpu neon-vfpv4\n.arm\n.equ PLAT_TI, 1\n.equ TI_SGI, 1\n.equ PLMAX, 16\n' + equ + '\n' + rd + r'''
 .equ N, 200000
 .global _start
_start: ldr sp, =stk0
 ldr r0, =vecs
 mcr p15, 0, r0, c12, c0, 0
 ldr r11, =mw
 ldr r0, =0x08000000            @ QEMU's distributor
 str r0, [r11, #MW_DB]
 mov r1, #1
 str r1, [r0]
 ldr r1, =sc
 str r1, [r11, #MW_SC]
 ldr r1, =wb
 str r1, [r11, #MW_WB]
 ldr r2, =d2
 str r2, [r1, #WH_D2 + 4]
 ldr r1, =62500                 @ QEMU's counter: 62.5 MHz
 str r1, [r11, #MW_TPMS]
 add r1, r11, #MW_EXT
 mov r0, #1
 str r0, [r1, #EX_TI_ACTIVE]
 ldr r0, =sc
 str r0, [r2, #D2_SCHED]
 mov r0, #1
 str r0, [r2, #D2_CORE]
 dsb
 ldr r0, =0x84000003            @ PSCI CPU_ON
 mov r1, #1
 ldr r2, =core1
 mov r3, #0
 hvc #0
 ldr r0, =d2
1: ldr r1, [r0, #D2_READY]
 cmp r1, #0
 beq 1b
@ 1: N calls, with exclusives on both cores
 ldr r10, =N
2: ldr r0, =0x11111111
 ldr r1, =0x22222222
 ldr r7, =0x77777777
 msr cpsr_f, #0xA0000000        @ N, C
 push {lr}
 bl a15_tlb
 pop {lr}
 mrs r2, cpsr
 lsr r2, r2, #28
 cmp r2, #0xA
 bne bad
 ldr r3, =0x11111111
 cmp r0, r3
 ldreq r3, =0x22222222
 cmpeq r1, r3
 ldreq r3, =0x77777777
 cmpeq r7, r3
 bne bad
 ldr r4, =count
3: ldrex r0, [r4]
 add r0, r0, #1
 strex r1, r0, [r4]
 cmp r1, #0
 bne 3b
 subs r10, r10, #1
 bne 2b
 ldr r0, =stop
 mov r1, #1
 str r1, [r0]
 dsb
4: ldr r1, [r0, #4]
 cmp r1, #0
 beq 4b
 ldr r0, =count
 ldr r0, [r0]
 ldr r1, =mine
 ldr r1, [r1]
 ldr r2, =N
 add r1, r1, r2
 sub r0, r0, r1
 adr r1, s1
 bl say                          @ lost increments
 add r4, r11, #MW_EXT
 ldr r0, [r4, #EX_A15N]
 adr r1, s2
 bl say
 ldr r0, [r4, #EX_A15BAD]
 adr r1, s3
 bl say
 ldr r0, =irqs
 ldr r0, [r0]
 adr r1, s4
 bl say
@ 2: core 1 now has interrupts off: we must come back after 5 ms
 mrrc p15, 1, r5, r1, c14
 bl a15_tlb
 mrrc p15, 1, r6, r1, c14
 sub r0, r6, r5
 ldr r1, =62500
 udiv r0, r0, r1
 adr r1, s5
 bl say
 ldr r0, [r4, #EX_A15BAD]
 adr r1, s3
 bl say
@ 3: core 1 stopped at a fault: no wait
 ldr r0, =d2
 mov r1, #1
 str r1, [r0, #D2_FAULT]
 bl a15_tlb
 ldr r0, [r4, #EX_A15N]
 adr r1, s2
 bl say
@ 4: a fixed chip: the dummy only
 ldr r0, =d2
 mov r1, #0
 str r1, [r0, #D2_FAULT]
 ldr r0, =revidr
 mov r1, #0x10
 str r1, [r0]
 bl a15_tlb
 ldr r1, =revidr
 mov r0, #0
 str r0, [r1]
@ 5: before the worker exists
 mov r0, #0
 str r0, [r11, #MW_WB]
 bl a15_tlb
 str r0, [r11, #MW_SC]
 bl a15_tlb
 ldr r0, [r4, #EX_A15N]
 adr r1, s2
 bl say
 b off
bad: adr r1, s9
 mov r0, #0
 bl say
off: ldr r0, =0x84000008
 hvc #0
s1: .asciz "lost="
s2: .asciz "asked="
s3: .asciz "noanswer="
s4: .asciz "core1irqs="
s5: .asciz "waited_ms="
s9: .asciz "REGISTERS OR FLAGS CHANGED "
 .balign 4
say: push {r0-r5, lr}
 ldr r2, =0x09000000
1: ldrb r3, [r1], #1
 cmp r3, #0
 strne r3, [r2]
 bne 1b
 mov r4, #28
2: lsr r3, r0, r4
 and r3, r3, #15
 cmp r3, #10
 addlo r3, r3, #48
 addhs r3, r3, #55
 str r3, [r2]
 subs r4, r4, #4
 bpl 2b
 mov r3, #10
 str r3, [r2]
 pop {r0-r5, pc}

core1: cps #0x12
 ldr sp, =stk1i
 cps #0x13
 ldr sp, =stk1
 ldr r0, =vecs
 mcr p15, 0, r0, c12, c0, 0
 ldr r12, =d2
 ldr r0, =0x08000000
 mov r1, #2
 str r1, [r0, #0x100]
 ldr r0, =0x08010000
 mov r1, #0xF0
 str r1, [r0, #4]
 mov r1, #1
 str r1, [r0]
 str r1, [r12, #D2_READY]
 dsb
 cpsie i
 ldr r4, =count
 ldr r5, =mine
 ldr r6, =stop
1: ldrex r0, [r4]
 add r0, r0, #1
 strex r1, r0, [r4]
 cmp r1, #0
 bne 1b
 ldr r0, [r5]
 add r0, r0, #1
 str r0, [r5]
 ldr r0, [r6]
 cmp r0, #0
 beq 1b
 cpsid i
 dsb
 str r0, [r6, #4]
2: wfe
 b 2b

irq: sub lr, lr, #4
 push {r0-r12, lr}
 ldr r11, =0x08010000
 ldr r10, [r11, #12]
 ldr r0, =irqs
 ldr r1, [r0]
 add r1, r1, #1
 str r1, [r0]
 ldr r12, =d2
 bl l1_answer
 str r10, [r11, #16]
 pop {r0-r12, lr}
 movs pc, lr
l1_clean: bx lr
''' + code + r'''
 .ltorg
 .balign 32
vecs: b . ; b . ; b . ; b . ; b . ; b . ; b irq ; b .
 .bss
 .balign 64
mw: .space 8192
sc: .space 2048
wb: .space 1024
d2: .space 1024
count: .space 64
mine: .space 64
stop: .space 64
irqs: .space 64
revidr: .space 64
 .space 4096
stk0: .space 4096
stk1: .space 4096
stk1i: .space 16
'''
d = tempfile.mkdtemp(); f = d + '/t'
open(f + '.s', 'w').write(src)
for c in (['arm-none-eabi-as', f + '.s', '-o', f + '.o'], ['arm-none-eabi-ld', '-Ttext=0x40010000', f + '.o', '-o', f + '.elf']):
    r = subprocess.run(c, capture_output=True, text=True)
    if r.returncode: sys.exit(r.stderr[:3000])
o = subprocess.run(['qemu-system-arm', '-M', 'virt', '-cpu', 'cortex-a15', '-smp', '2', '-m', '128', '-nographic', '-monitor', 'none', '-kernel', f + '.elf'],
                   capture_output=True, text=True, timeout=100).stdout
v = [(k, int(x, 16)) for k, x in re.findall(r'(\w+)=([0-9A-F]{8})', o)]
print(o)
N = 200000
want = [('lost', lambda x: x == 0), ('asked', lambda x: x == N), ('noanswer', lambda x: x == 0), ('core1irqs', lambda x: 0 < x <= N),
        ('waited_ms', lambda x: 5 <= x <= 20), ('noanswer', lambda x: x == 1), ('asked', lambda x: x == N + 1), ('asked', lambda x: x == N + 1)]
ok = len(v) == len(want) and 'CHANGED' not in o and all(a[0] == b[0] and b[1](a[1]) for a, b in zip(v, want))
print('PASS' if ok else 'FAIL'); sys.exit(not ok)
