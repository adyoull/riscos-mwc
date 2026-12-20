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

        .equ BUILD,      61                @ test build number (worker image)
        .equ VERSION,    47               @ 0.47 (keep str_vval in step)
        .equ SWIBASE,    0x5E700          @ NOT ALLOCATED: placeholder chunk
        .equ ERRBASE,    0x81A500         @ NOT ALLOCATED: placeholder errors
        .equ MAXLIVE,    255              @ (0.33; 63 before) live threads in all, all tasks


        .text
        .global _start
_start: ldr sp, =0x10800000
        mov r11, #0
        ldr r0, =a9_epva
        ldr r3, =fake
        str r3, [r0]
        ldr r0, =a9_cxblk
        ldr r1, =blk
        str r1, [r0]
        @ CNR = ~100 -> up 100
        mvn r0, #100
        str r0, [r3, #12]
        bl a9_cntupd
        RDCNT r4, r5
        cmp r4, #100
        addne r11, r11, #1
        cmp r5, #0
        addne r11, r11, #1
        @ up = &FFFFFFF0
        mov r0, #0xF
        str r0, [r3, #12]
        bl a9_cntupd
        RDCNT r4, r5
        cmn r4, #16
        addne r11, r11, #1
        cmp r5, #0
        addne r11, r11, #1
        @ wrap without an update: up 5 -> top 1
        mvn r0, #5
        str r0, [r3, #12]
        msr cpsr_f, #0x50000000
        RDCNT r4, r5
        mrs r6, apsr
        and r6, r6, #0xF0000000
        cmp r6, #0x50000000
        addne r11, r11, #1
        cmp r4, #5
        addne r11, r11, #1
        cmp r5, #1
        addne r11, r11, #1
        @ the update sees it too
        bl a9_cntupd
        RDCNT r4, r5
        cmp r5, #1
        addne r11, r11, #1
        ldr r0, =blk
        ldr r1, [r0]
        cmp r1, #6             @ three updates, two steps each
        addne r11, r11, #1
        mov r4, r11
        bl phex
        mov r0, #0x18
        ldr r1, =0x20026
        svc 0x123456
        .ltorg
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
        .balign 4
blk:    .word 0, 0, 0
fake:   .word 0, 0, 0, 0
@ (b61, A9) The platform layer's routines, called by the macros (RDCNT,
@ DIVU, TMRCTL, TMRVAL) from core 0 and the workers alike. They may
@ corrupt r0-r3 and r12 (the macros keep them), never lr's caller's flags.
a9_gtva: .word  0                         @ the global timer's logical address (CBAR+&200; set at init)
a9_epva: .word  0                         @ EPIT2's logical address
a9_cxblk: .word 0                         @ MW_CXSEQ: the counter's top word and the last bottom word

@ -> r0, r1 the counter: EPIT2 counted up (it counts down from &FFFFFFFF),
@ its top word from the block a9_cntupd keeps (a seqlock: a9_cntupd on
@ core 0 every 2 cs; the bottom word wraps every 65 s at 66 MHz).
a9_rdcnt:
        mrs     r12, apsr
        push    {r4}
1:      adr     r3, a9_cxblk
        ldr     r3, [r3]
        ldr     r4, [r3, #0]              @ seq
        tst     r4, #1
        bne     1b
        dmb
        ldr     r1, [r3, #4]              @ top word
        ldr     r2, [r3, #8]              @ bottom word then
        adr     r0, a9_epva
        ldr     r0, [r0]
        ldr     r0, [r0, #12]             @ CNR
        mvn     r0, r0
        dmb
        ldr     r3, [r3, #0]
        cmp     r3, r4
        bne     1b
        cmp     r0, r2
        addlo   r1, r1, #1                @ it wrapped since
        pop     {r4}
        msr     apsr_nzcvq, r12
        bx      lr

@ (core 0: init, and smp_tick every 2 cs, IRQs off) the counter's top word
@ kept up. Keeps every register and the flags.
a9_cntupd:
        push    {r0-r4, lr}
        mrs     r4, apsr
        adr     r3, a9_cxblk
        ldr     r3, [r3]
        ldr     r0, [r3, #0]
        add     r0, r0, #1                @ seq odd: being changed
        str     r0, [r3, #0]
        dmb
        adr     r1, a9_epva
        ldr     r1, [r1]
        ldr     r1, [r1, #12]
        mvn     r1, r1
        ldr     r2, [r3, #8]
        cmp     r1, r2
        ldrlo   r2, [r3, #4]
        addlo   r2, r2, #1
        strlo   r2, [r3, #4]
        str     r1, [r3, #8]
        dmb
        add     r0, r0, #1                @ even: settled
        str     r0, [r3, #0]
        msr     apsr_nzcvq, r4
        pop     {r0-r4, pc}

@ r0 / r1 -> r0 (0 if r1 is 0), unsigned: shift and subtract.
a9_udiv:
        mrs     r12, apsr
        mov     r2, r0
        mov     r0, #0
        cmp     r1, #0
        beq     9f
        mov     r3, #1
1:      cmp     r1, #0x80000000           @ divisor up to just below the dividend
        cmplo   r1, r2
        lsllo   r1, r1, #1
        lsllo   r3, r3, #1
        blo     1b
2:      cmp     r2, r1
        subhs   r2, r2, r1
        orrhs   r0, r0, r3
        lsr     r1, r1, #1
        lsrs    r3, r3, #1
        bne     2b
9:      msr     apsr_nzcvq, r12
        bx      lr

@ This core's private timer (the global timer's address + &400; banked per
@ core): r0 = 1 on (IRQ on reaching 0), 0 off. The event flag is cleared
@ either way (the IRQ follows it, as the generic timer's ISTATUS).
a9_ptctl:
        adr     r3, a9_gtva
        ldr     r3, [r3]
        add     r3, r3, #0x400
        mov     r1, #0
        str     r1, [r3, #8]              @ control: off
        mov     r1, #1
        str     r1, [r3, #12]             @ the event flag cleared
        add     r1, r0, r0, lsl #2        @ 1 -> 5: enable, IRQ
        str     r1, [r3, #8]
        dsb
        bx      lr

@ r0 = ticks from now (the load register: the counter starts from it).
a9_ptval:
        adr     r3, a9_gtva
        ldr     r3, [r3]
        add     r3, r3, #0x400
        str     r0, [r3, #0]
        bx      lr

        .ltorg
