@ MWC, platform.s: macros for what differs between the Pi and the i.MX6: the counter, the timer and divides.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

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
        .ifdef PLAT_TI
        mcr     p15, 0, \r, c14, c3, 1
        .else
        mcr     p15, 0, \r, c14, c2, 1
        .endif
        .endif
        .endm
        .macro  TMRVAL r                  @ ... r ticks from now
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptval
        pop     {r0-r3, r12, lr}
        .else
        .ifdef PLAT_TI
        mcr     p15, 0, \r, c14, c3, 0
        .else
        mcr     p15, 0, \r, c14, c2, 0
        .endif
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
