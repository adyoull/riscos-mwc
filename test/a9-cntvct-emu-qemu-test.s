@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
        .syntax unified
        .arch armv7-a
        .fpu neon
        .arm
        .equ PLAT_A9, 1
        .equ MW_RUS, 0
        .equ MW_TPUS, 0
@ ---- (b61) the platform layer. Each keeps every register but its outputs,
@ and the flags. The A9 forms call routines in the worker image (a9_*), which
@ both core 0 and the workers run (pc-relative, so in either copy).
        .macro  RDCNT lo, hi              @ the 64-bit counter
        .ifdef  PLAT_A9
        sub     sp, sp, #8
        push    {r0-r3, r12, lr}
        bl      a9_rdcnt
        str     r0, [sp, #24]
        str     r1, [sp, #28]
        pop     {r0-r3, r12, lr}
        ldr     \lo, [sp], #4
        ldr     \hi, [sp], #4
        .else
        mrrc    p15, 1, \lo, \hi, c14
        .endif
        .endm
        .macro  DIVU rd, rn, rm           @ rd = rn / rm (0 if rm is 0)
        .ifdef  PLAT_A9
        sub     sp, sp, #4
        push    {r0-r3, r12, lr}
        str     \rm, [sp, #-4]!
        str     \rn, [sp, #-4]!
        ldr     r0, [sp], #4
        ldr     r1, [sp], #4
        bl      a9_udiv
        str     r0, [sp, #24]
        pop     {r0-r3, r12, lr}
        ldr     \rd, [sp], #4
        .else
        udiv    \rd, \rn, \rm
        .endif
        .endm
        .macro  DIVUNE rd, rn, rm
        .ifdef  PLAT_A9
        beq     .Lud\@
        DIVU    \rd, \rn, \rm
.Lud\@:
        .else
        udivne  \rd, \rn, \rm
        .endif
        .endm
        .macro  T2US rd, rs, rt, mw       @ rd = rs counter ticks in µs (rt corrupted)
        .ifdef  PLAT_A9
        ldr     \rt, [\mw, #MW_RUS]       @ 2^32 / (ticks a µs): a multiply,
        umull   \rt, \rd, \rs, \rt          @ not a software divide
        .else
        ldr     \rt, [\mw, #MW_TPUS]
        udiv    \rd, \rs, \rt
        .endif
        .endm
        .macro  TMRCTL r                  @ this core's slice timer: r = 1 on, 0 off
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptctl
        pop     {r0-r3, r12, lr}
        .else
        mcr     p15, 0, \r, c14, c2, 1
        .endif
        .endm
        .macro  TMRVAL r                  @ ... r ticks from now
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptval
        pop     {r0-r3, r12, lr}
        .else
        mcr     p15, 0, \r, c14, c2, 0
        .endif
        .endm
        .macro  SPIRQ rd                  @ rd = the IRQ mode's sp
        .ifdef  PLAT_A9
        sub     sp, sp, #4
        push    {r0, r1}
        mrs     r0, cpsr
        orr     r1, r0, #0xC0             @ (I and F masked while in IRQ mode)
        bic     r1, r1, #0x1F
        orr     r1, r1, #0x12
        msr     cpsr_c, r1
        mov     r1, sp
        msr     cpsr_c, r0
        str     r1, [sp, #8]
        pop     {r0, r1}
        ldr     \rd, [sp], #4
        .else
        mrs     \rd, sp_irq
        .endif
        .endm

        .equ BUILD,      69                @ test build number (worker image)
        .equ VERSION,    47               @ 0.47 (keep str_vval in step)
        .equ SWIBASE,    0x5E700          @ NOT ALLOCATED: placeholder chunk
        .equ ERRBASE,    0x81A500         @ NOT ALLOCATED: placeholder errors
        .equ MAXLIVE,    255              @ (0.33; 63 before) live threads in all, all tasks

        .text
        .global _start
_start: ldr sp, =0x10800000
        cps #0x1B
        ldr sp, =0x10700000          @ UND stack
        cps #0x13
        adr r0, vtab
        mcr p15, 0, r0, c12, c0, 0   @ VBAR
        ldr r0, =a9e_start
        ldr r1, =fake
        str r1, [r0, #12]
        ldr r1, =prevh
        str r1, [r0, #16]
        ldr r1, =0xFFFFEDCB           @ CNR -> up = 0x1234
        ldr r2, =fake
        str r1, [r2, #16]
        mov r11, #0
        @ (b80) E: the handler entered as for a trapped MRRCEQ whose
        @ condition fails (Z clear): it must do nothing and go on after it
        mov r2, #0x55
        mov r3, #0x66
        cps #0x1B
        ldr lr, =fakeins+4
        mov r0, #0x10                @ USR, ARM, flags clear (Z=0)
        msr spsr_cxsf, r0
        ldr pc, =a9e_h
fakeins: .word 0x0C532F1E            @ MRRCEQ p15, 1, r2, r3, c14
        cmp r2, #0x55                @ (now USR mode)
        addne r11, r11, #1
        cmp r3, #0x66
        addne r11, r11, #2
        ldr r5, =0x1234
        @ C: MRRCEQ with Z set: traps, condition passes, emulated
        mov r2, #0
        mov r3, #7
        cmp r2, r2
        .word 0x0C532F1E
        cmp r2, r5
        addne r11, r11, #4
        cmp r3, #0
        addne r11, r11, #8
        @ D: MRRCNE with Z set (fails): nothing changes, trapped or not
        mov r2, #9
        mov r3, #9
        cmp r2, r2
        .word 0x1C532F1E             @ MRRCNE
        cmp r2, #9
        addne r11, r11, #16
        cmp r3, #9
        addne r11, r11, #16
        @ the b69 cases
        ldr r4, =0x44
        mov r2, #0
        mov r3, #0
        mrrc p15, 1, r2, r3, c14     @ ARM form
        cmp r2, r5
        addne r11, r11, #32
        cmp r3, #0
        addne r11, r11, #32
        cmp r4, #0x44
        addne r11, r11, #32
        blx thumbpart
        cmp r6, r5
        addne r11, r11, #64
        cmp r7, #0
        addne r11, r11, #64
        mov r0, #0
        .word 0xE7F000F0             @ UDF: not ours -> prev
        cmp r10, #1                  @ prev set r10
        addne r11, r11, #128
        svc 0                        @ back to SVC via our svc stub
        .thumb
thumbpart:
        mov r6, #0
        mov r7, #0
        mrrc p15, 1, r6, r7, c14
        bx lr
        .arm
        .balign 32
vtab:   b .
        b und
        b svch
        b .
        b .
        b .
        b .
        b .
und:    ldr pc, =a9e_h
svch:   mov r4, r11
        bl phex
        mov r0, #0x18
        ldr r1, =0x20026
        svc 0x123456
prevh:  mov r10, #1
        movs pc, lr                  @ (UDF: return after it, ARM)
phex:   push {r0-r5, lr}
        mov r5, #8
1:      lsr r1, r4, #28
        cmp r1, #10
        addlo r1, r1, #48
        addhs r1, r1, #55
        sub sp, sp, #4
        str r1, [sp]
        mov r1, sp
        mov r0, #3
        svc 0x123456
        add sp, sp, #4
        lsl r4, r4, #4
        subs r5, r5, #1
        bne 1b
        mov r1, #10
        sub sp, sp, #4
        str r1, [sp]
        mov r1, sp
        mov r0, #3
        svc 0x123456
        add sp, sp, #4
        pop {r0-r5, pc}
        .ltorg
fake:   .word 0,0,0,0,0
        .balign 4
a9e_start:
        .word   0                         @ +0 seq
        .word   0                         @ +4 top word
        .word   0                         @ +8 last bottom word
        .word   0                         @ +12 EPIT2's logical address
a9e_prev: .word 0                         @ +16 the handler before this one
        .word   0x45435745                @ +20 "EWCE"
        .word   0                         @ +24 reads answered
a9e_h:  push    {r0-r12, lr}
        mrs     r0, spsr                  @ (b70) any mode but UND and FIQ (whose
        and     r1, r0, #0x1F             @ r8-r12 aren't these): the Pi lets
        cmp     r1, #0x1B                 @ privileged code read CNTVCT too, and
        cmpne   r1, #0x11                 @ UnixLib may in a callback
        beq     .Le_no
        movw    r1, #0xFC00
        movt    r1, #0x0600
        tst     r0, r1
        bne     .Le_no
        tst     r0, #0x20
        bne     .Le_t
        ldr     r2, [lr, #-4]             @ ARM: MRRC p15, 1, Rt, Rt2, c14
        movw    r3, #0x0FFF
        movt    r3, #0x0FF0
        and     r3, r2, r3
        movw    r1, #0x0F1E
        movt    r1, #0x0C50
        cmp     r3, r1
        bne     .Le_no
        lsr     r7, r2, #28               @ (b80) its condition: AL, or
        cmp     r7, #0xE                  @ tested against the caller's flags
        beq     .Lec_go                 @ (a conditional MRRC that fails
        cmp     r7, #0xF                  @ may still trap: then it does
        beq     .Le_no                  @ nothing). &F: not this instruction
        mov     r9, #0
        msr     cpsr_f, r0
        adr     r8, .Lec_tab
        add     pc, r8, r7, lsl #3
.Lec_tab:
        moveq   r9, #1
        b       .Lec_chk
        movne   r9, #1
        b       .Lec_chk
        movhs   r9, #1
        b       .Lec_chk
        movlo   r9, #1
        b       .Lec_chk
        movmi   r9, #1
        b       .Lec_chk
        movpl   r9, #1
        b       .Lec_chk
        movvs   r9, #1
        b       .Lec_chk
        movvc   r9, #1
        b       .Lec_chk
        movhi   r9, #1
        b       .Lec_chk
        movls   r9, #1
        b       .Lec_chk
        movge   r9, #1
        b       .Lec_chk
        movlt   r9, #1
        b       .Lec_chk
        movgt   r9, #1
        b       .Lec_chk
        movle   r9, #1
        b       .Lec_chk
.Lec_chk:
        cmp     r9, #0
        ldmfdeq sp!, {r0-r12, pc}^      @ condition failed: on to the next
.Lec_go:
        ubfx    r4, r2, #12, #4
        ubfx    r5, r2, #16, #4
        mov     r6, #0
        b       .Le_go
.Le_t:    ldrh    r2, [lr, #-2]             @ Thumb-2: EC5x xF1E
        ldrh    r3, [lr]
        bic     r1, r2, #0xF
        movw    r7, #0xEC50
        cmp     r1, r7
        bne     .Le_no
        movw    r1, #0x0FFF
        and     r1, r3, r1
        movw    r7, #0x0F1E
        cmp     r1, r7
        bne     .Le_no
        and     r5, r2, #0xF
        ubfx    r4, r3, #12, #4
        mov     r6, #2
.Le_go:   cmp     r4, #13                   @ r0-r12 only, two different ones
        bhs     .Le_no
        cmp     r5, #13
        bhs     .Le_no
        cmp     r4, r5
        beq     .Le_no
        adr     r7, a9e_start
        ldr     r3, [r7, #12]
        ldr     r0, [r3, #16]             @ EPITCNR
        mvn     r0, r0
        ldr     r1, [r7, #4]
        ldr     r2, [r7, #8]
        cmp     r0, r2
        addlo   r1, r1, #1                @ it wrapped since the last look
        ldr     r8, [r7, #0]              @ (a writer, as a9_cntupd: IRQs are
        add     r8, r8, #1                @ off here, so not inside it)
        str     r8, [r7, #0]
        dmb
        str     r1, [r7, #4]
        str     r0, [r7, #8]
        dmb
        add     r8, r8, #1
        str     r8, [r7, #0]
        ldr     r8, [r7, #24]
        add     r8, r8, #1
        str     r8, [r7, #24]
        str     r0, [sp, r4, lsl #2]
        str     r1, [sp, r5, lsl #2]
        ldr     lr, [sp, #52]
        add     lr, lr, r6
        str     lr, [sp, #52]
        ldmfd   sp!, {r0-r12, pc}^
.Le_no: pop     {r0-r12, lr}
        ldr     pc, a9e_prev
        .balign 4
a9e_end:
        .equ    A9E_SIZE, a9e_end - a9e_start
        .equ    A9E_H, a9e_h - a9e_start

        .ltorg
