#!/usr/bin/env python3
"""Core 0's doorbell on the Titanium (ti_door and ti_ring, from titanium.inc as
they are) on QEMU's "virt" machine: two Cortex-A15s and a GICv2. RISC OS's part
(device vectors, the HAL's IRQ calls) is a small stand-in, written from what
ROOL's Titanium HAL does. Five cases: all well, and four ways it can fail.
Then ti_rate, which times the counter against the centisecond clock: a wrong
rate is put right, a right one is left exactly as it was, and a clock that
stands still changes nothing.
Needs arm-none-eabi binutils and qemu-system-arm.
Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE)."""
import os, re, subprocess, sys, tempfile
TOP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, TOP + '/tests'); import source; m = ''.join(source.lines()); t = open(TOP + '/titanium.inc').read()
def cut(s, a, b): i = s.index(a); return s[i:s.index(b, i)]
equ = '\n'.join(l for l in m.split('\n') if re.match(r'\s*\.equ (MW_|EX_|SC_|XOS_)\w*,', l) and not re.search(r'SC_A15|EX_PHMODE', l))
equ += '\n' + '\n'.join(l for l in t.split('\n') if re.match(r'\s*\.equ TI_(DOOR|SGI)', l))
code = cut(t, 'ti_rate:', '        ERR e_ti_stopping') + cut(t, 'ti_door:', '@ ---- Cortex-A15 errata') + cut(t, 'ti_ring:', '@ Once on core 1')
N = 20000
src = '''.syntax unified
.arch armv7ve
.fpu neon-vfpv4
.arm
.equ PLMAX, 16
''' + equ + '''
 .macro RDCNT lo, hi
 mrrc p15, 1, \\lo, \\hi, c14
 .endm
 .macro CLRV
 msr cpsr_f, #0
 .endm
 .equ N, %d
''' % N + r'''
 .global _start
_start: cps #0x12
 ldr sp, =stki
 cps #0x13
 ldr sp, =stk0
 ldr r0, =vecs
 mcr p15, 0, r0, c12, c0, 0
 ldr r11, =mw
 ldr r5, =0x08000000
 str r5, [r11, #MW_DB]
 mov r0, #1
 str r0, [r5]                    @ GICD_CTLR
 ldr r1, =0x01010101             @ as the HAL: all SPIs to core 0
 add r2, r5, #0x820
 mov r3, #40
1: str r1, [r2], #4
 subs r3, r3, #1
 bne 1b
 ldr r1, =0x08010000
 mov r0, #0xF0
 str r0, [r1, #4]
 mov r0, #1
 str r0, [r1]
 ldr r0, =sc
 str r0, [r11, #MW_SC]
 ldr r0, =62500
 str r0, [r11, #MW_TPMS]
 cpsie i
 mov r10, #0                     @ the case
next: ldr r0, =mode
 str r10, [r0]
 mov r0, #0
 str r0, [r11, #MW_CLAIMED]
 str r0, [r11, #MW_IRQS]
 ldr r1, =claims
 str r0, [r1]
 mov r0, #1
 str r0, [r11, #MW_NODB]
 ldr r1, =sc
 str r0, [r1, #SC_NODB]
 cmp r10, #1                     @ case 1: another driver has the line on
 moveq r0, #0x80000000
 streq r0, [r5, #0x114]
 ldr r6, =0x66666666
 ldr r7, =0x77777777
 bl ti_door
 ldr r0, =0x66666666
 cmp r6, r0
 ldreq r0, =0x77777777
 cmpeq r7, r0
 ldrne r1, =sreg
 blne say
 add r1, r11, #MW_EXT
 ldr r0, [r1, #EX_TI_DOOR]
 ldr r1, =sstep
 bl say
 ldr r0, [r11, #MW_CLAIMED]
 ldr r1, =scl
 bl say
 ldr r0, [r11, #MW_NODB]
 ldr r1, =snodb
 bl say
 ldr r1, =claims                 @ claims less releases
 ldr r0, [r1]
 ldr r1, =sheld
 bl say
 ldr r0, [r5, #0x114]            @ the line on?
 lsr r0, r0, #31
 ldr r1, =son
 bl say
 mov r0, #0x80000000             @ off again for the next
 cmp r10, #0
 strne r0, [r5, #0x194]
 cmp r10, #0
 bne 5f
@ case 0: core 1 rings N times, each after core 0 answered the last
 ldr r0, =0x84000003
 mov r1, #1
 ldr r2, =core1
 mov r3, #0
 hvc #0
 ldr r0, =done
4: ldr r1, [r0]
 cmp r1, #0
 beq 4b
 ldr r0, =late
 ldr r0, [r0]
 ldr r1, =slate
 bl say
 ldr r0, [r11, #MW_IRQS]
 ldr r1, =sirqs
 bl say
 mov r0, #0x80000000
 str r0, [r5, #0x194]
5: add r10, r10, #1
 cmp r10, #5
 blo next
 ldr r7, =rates
6: ldmia r7!, {r0, r1}           @ MW_FREQ to start with, does the clock run?
 cmp r0, #0
 beq 7f
 str r0, [r11, #MW_FREQ]
 ldr r0, =runs
 str r1, [r0]
 mov r0, #0
 add r1, r11, #MW_EXT
 str r0, [r1, #EX_TI_RATE]
 bl ti_rate
 ldr r0, [r11, #MW_FREQ]
 ldr r1, =srate
 bl say
 b 6b
7:
 ldr r0, =0x84000008
 hvc #0

core1: ldr sp, =stk1
 ldr r11, =mw
 ldr r4, =N
1: ldr r5, [r11, #MW_IRQS]
 ldr r0, =0x08000000
 mov r1, #1
 bl ti_ring
 mrrc p15, 1, r6, r1, c14
2: ldr r0, [r11, #MW_IRQS]
 cmp r0, r5
 bne 3f
 mrrc p15, 1, r0, r1, c14
 sub r0, r0, r6
 ldr r1, =62500*50
 cmp r0, r1
 blo 2b
 ldr r0, =late                    @ 50 ms and no answer
 ldr r1, [r0]
 add r1, r1, #1
 str r1, [r0]
3: subs r4, r4, #1
 bne 1b
 ldr r0, =done
 mov r1, #1
 str r1, [r0]
4: wfe
 b 4b

@ RISC OS: IRQs
irq: sub lr, lr, #4
 push {r0-r12, lr}
 ldr r4, =0x08010000
 ldr r5, [r4, #12]
 sub r0, r5, #32
 cmp r0, #159
 bne 1f
 ldr r1, =mode
 ldr r1, [r1]
 cmp r1, #4                       @ case 4: it never reaches the claimant
 ldrne r12, =mw
 blne hub_irq
1: ldr r0, [r4, #-0]
 ldr r1, =0x08000000              @ HAL_IRQClear's EOI
 str r5, [r4, #16]
 pop {r0-r12, lr}
 movs pc, lr
hub_irq: ldr r0, [r12, #MW_IRQS]
 add r0, r0, #1
 str r0, [r12, #MW_IRQS]
 bx lr
@ RISC OS: SWIs. X form: V set for an error
svch: push {r0-r4, lr}
 mrs r4, spsr
 bic r4, r4, #0x10000000
 ldr r2, [lr, #-4]
 bic r2, r2, #0xFF000000
 bic r2, r2, #0x20000
 cmp r2, #0x42                    @ OS_ReadMonotonicTime
 bne 7f
 ldr r2, =runs
 ldr r2, [r2]
 cmp r2, #0
 mrrc p15, 1, r0, r1, c14
 ldr r1, =625000                  @ QEMU's counter: 62.5 MHz
 udiv r0, r0, r1
 mulne r0, r2, r0
 moveq r0, #0
 str r0, [sp]
 b 9f
7:
 ldr r3, =claims
 cmp r2, #0x4B
 beq 1f
 cmp r2, #0x4C
 beq 2f
 cmp r8, #1                       @ OS_Hardware 1: an entry's address
 beq 9f
 ldr r3, =0x08000000
 mov r1, #0x80000000
 ldr r2, =mode
 ldr r2, [r2]
 cmp r9, #1
 bne 3f
 cmp r2, #3                       @ case 3: the HAL turns on another line
 moveq r1, #0x40000000
 str r1, [r3, #0x114]
 b 9f
3: str r1, [r3, #0x194]
 b 9f
1: ldr r1, =mode
 ldr r1, [r1]
 cmp r1, #2                       @ case 2: refused
 orreq r4, r4, #0x10000000
 beq 9f
 ldr r1, [r3]
 add r1, r1, #1
 str r1, [r3]
 b 9f
2: ldr r1, [r3]
 sub r1, r1, #1
 str r1, [r3]
9: msr spsr_cxsf, r4
 pop {r0-r4, lr}
 movs pc, lr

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
sreg: .asciz "REGISTERS CHANGED "
sstep: .asciz "step="
scl: .asciz "claimed="
snodb: .asciz "ticker="
sheld: .asciz "held="
son: .asciz "on="
slate: .asciz "late="
sirqs: .asciz "irqs="
srate: .asciz "rate="
 .balign 4
rates: .word 32000000, 1, 62500000, 1, 62000000, 1, 6144000, 0, 0, 0
 .balign 4
''' + re.sub(r'adrl(\s+)(\w+), hub_irq', r'ldr\1\2, =hub_irq', code) + r'''
 .ltorg
 .balign 32
vecs: b . ; b . ; b svch ; b . ; b . ; b . ; b irq ; b .
 .bss
 .balign 64
mw: .space 8192
sc: .space 2048
mode: .space 64
claims: .space 64
late: .space 64
done: .space 64
runs: .space 64
 .space 4096
stk0: .space 4096
stk1: .space 4096
stki: .space 16
'''
d = tempfile.mkdtemp(); f = d + '/t'
open(f + '.s', 'w').write(src)
for c in (['arm-none-eabi-as', f + '.s', '-o', f + '.o'], ['arm-none-eabi-ld', '-Ttext=0x40010000', f + '.o', '-o', f + '.elf']):
    r = subprocess.run(c, capture_output=True, text=True)
    if r.returncode: sys.exit(r.stderr[:3000])
try:
    o = subprocess.run(['qemu-system-arm', '-M', 'virt', '-cpu', 'cortex-a15', '-smp', '2', '-m', '128', '-nographic', '-monitor', 'none', '-kernel', f + '.elf'],
                       capture_output=True, text=True, timeout=90).stdout
except subprocess.TimeoutExpired as e: sys.exit('FAIL: stuck after\n' + (e.stdout or b'').decode())
v = [(k, int(x, 16)) for k, x in re.findall(r'(\w+)=([0-9A-F]{8})', o)]
def case(step, claimed, ticker, held, on): return [('step', step), ('claimed', claimed), ('ticker', ticker), ('held', held), ('on', on)]
want = (case(0, 1, 0, 1, 1) + [('late', 0), ('irqs', N + 1)] +     # works; every ring answered
        case(1, 0, 1, 0, 1) +                                      # in use: left alone
        case(2, 0, 1, 0, 0) + case(3, 0, 1, 0, 0) + case(4, 0, 1, 0, 0))
rates = [x for k, x in v if k == 'rate']; v = [i for i in v if i[0] != 'rate']
right = len(rates) == 4 and abs(rates[0] - 62500000) < 625000 and rates[1:] == [62500000, 62000000, 6144000]
print('rates', rates)
for i in v: print('%s=%d' % i, end=' ')
print(); ok = v == want and right and 'CHANGED' not in o
print('PASS' if ok else 'FAIL'); sys.exit(not ok)
