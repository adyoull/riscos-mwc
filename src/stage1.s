@ MWC, stage1.s: the first code another core runs.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

wk_end:

@ =========================================================================
@ Stage 1: copied into the bootstrap page (PCI RAM), entered at its
@ physical address with the MMU off, in Hyp or SVC mode.
        .balign 0x200
s1_start:
        adr     r12, s1data
        mov     r0, #1
        str     r0, [r12, #D1_PROG]
        mrs     r0, cpsr
        str     r0, [r12, #D1_CPSR]
        .ifndef PLAT_A9                   @ (an A9 has no Hyp mode)
        and     r0, r0, #0x1f
        cmp     r0, #0x1a                 @ Hyp?
        bne     1f
        mov     r0, #1
        str     r0, [r12, #D1_STEP]
        .ifndef PLAT_TI                   @ (an A15 has another register there, and no
                                          @ room: the Titanium sets ACTLR.SMP below)
        mrc     p15, 0, r0, c0, c0, 0     @ (b119) a Cortex-A7 (Pi 2) has no
        ubfx    r0, r0, #4, #12           @ CPUECTLR: its SMP bit is ACTLR's
        movw    r1, #0xC07
        cmp     r0, r1
        beq     5f
        mrrc    p15, 1, r0, r1, c15       @ CPUECTLR (Cortex-A72, A53)
        str     r0, [r12, #D1_ECTLR]
        str     r1, [r12, #D1_ECTLRH]
        mrc     p15, 0, r2, c1, c0, 1
        str     r2, [r12, #D1_ACTLR]
        mov     r2, #2
        str     r2, [r12, #D1_STEP]
        tst     r0, #0x40                 @ SMPEN
        bne     3f
        orr     r0, r0, #0x40
        mcrr    p15, 1, r0, r1, c15
        isb
        mov     r2, #3
        str     r2, [r12, #D1_STEP]
3:      mrrc    p15, 1, r0, r1, c15
        str     r0, [r12, #D1_ECTLR2]
        mrc     p15, 0, r0, c0, c0, 0     @ (b136) a Cortex-A53 from r0p3 (the
        ubfx    r1, r0, #4, #12           @ Pi 3 and Zero 2), erratum 855873: an
        movw    r2, #0xD03                @ eviction may pass a cache clean.
        cmp     r1, r2                    @ CPUACTLR.ENDCCASCI (bit 44) makes a
        bne     6f                        @ clean by address clean and invalidate.
        and     r0, r0, #15               @ The Pi's boot code lets us set it, but
        cmp     r0, #3                    @ doesn't (Arm's firmware for it does)
        blo     6f
        mrrc    p15, 0, r0, r1, c15
        orr     r1, r1, #0x1000
        mcrr    p15, 0, r0, r1, c15
        isb
        b       6f
5:      mrc     p15, 0, r0, c1, c0, 1     @ (b119) Cortex-A7: ACTLR.SMP
        str     r0, [r12, #D1_ACTLR]
        tst     r0, #0x40
        orreq   r0, r0, #0x40
        mcreq   p15, 0, r0, c1, c0, 1
        isb
        .endif
6:      mov     r0, #0
        mcr     p15, 4, r0, c1, c1, 0     @ HCR = 0
        movw    r0, #0x33ff
        mcr     p15, 4, r0, c1, c1, 2     @ HCPTR: no CP10/11 traps
        mov     r0, #0
        mcr     p15, 4, r0, c1, c1, 3     @ HSTR = 0
        mov     r0, #3
        mcr     p15, 4, r0, c14, c1, 0    @ CNTHCTL: PL1 may use the counter and timer
        mov     r0, #0
        mov     r1, #0
        mcrr    p15, 4, r0, r1, c14       @ CNTVOFF = 0
        .ifndef PLAT_TI
        mrc     p15, 0, r2, c0, c0, 0     @ (b136) a Pi 2 or 3: VTTBR = 0, as its
        ubfx    r2, r2, #4, #12           @ VMID must be core 0's for the kernel's TLB
        movw    r3, #0xD08                @ operations to reach here, and nothing sets
        cmp     r2, r3                    @ it. (A Pi 4 is left as it was, proven)
        mcrrne  p15, 6, r0, r1, c2
        .endif
        mrc     p15, 0, r0, c9, c12, 0    @ (0.39) HDCR: no PMU traps, every
        ubfx    r0, r0, #11, #5           @ counter (PMCR.N) to PL1 and PL0
        mcr     p15, 4, r0, c1, c1, 1
        isb
        movw    r0, #0x1d3                @ SVC, A I F masked
        msr     spsr_cxsf, r0
        adr     lr, 2f
        msr     elr_hyp, lr
        eret
        .endif
1:      cpsid   aif, #0x13
2:      adr     r12, s1data
        mov     r0, #2
        str     r0, [r12, #D1_PROG]
        .ifdef PLAT_TI
        mrc     p15, 0, r0, c1, c0, 1    @ ACTLR.SMP before enabling the MMU
        orr     r0, r0, #0x40
        ldr     r1, [r12, #D1_D2]         @ erratum 799270: the L2 must have been
        and     r1, r1, #0                @ used just before. MMU off: strongly
        orr     r0, r0, r1                @ ordered, and the write waits for it
        mcr     p15, 0, r0, c1, c0, 1
        isb
        dsb
        mrc     p15, 0, r0, c1, c0, 1
        str     r0, [r12, #D1_ACTLR]
        tst     r0, #0x40
        bne     .Lti_coherent
.Lti_incoherent:
        wfi                              @ no shared cacheable memory on failure
        b       .Lti_incoherent
.Lti_coherent:
        .endif
        .ifdef  PLAT_A9
        @ (b61) A Cortex-A9 comes out of reset with its L1 data cache holding
        @ junk: invalidate it by set/way before the caches go on. Then SMP
        @ (coherency, bit 6) and FW (maintenance broadcast, bit 0) in ACTLR,
        @ as core 0 has them.
        mov     r0, #0
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4                @ log2(line bytes)
        ubfx    r2, r0, #3, #10           @ ways - 1
        ubfx    r3, r0, #13, #15          @ sets - 1
        clz     r4, r2                    @ the way's shift
3:      mov     r5, r3
4:      lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c6, 2     @ DCISW
        subs    r5, r5, #1
        bge     4b
        subs    r2, r2, #1
        bge     3b
        dsb
        mrc     p15, 0, r0, c1, c0, 1     @ ACTLR
        str     r0, [r12, #D1_ACTLR]      @ (as it came: for *MWCInfo)
        orr     r0, r0, #0x41
        mcr     p15, 0, r0, c1, c0, 1
        isb
        mrc     p15, 0, r0, c15, c0, 1    @ (b95) the Cortex-A9 errata bits in
        str     r0, [r12, #D1_DIAGB]      @ the diagnostic register, as Linux
        ldr     r1, [r12, #D1_DIAGSET]    @ sets them on every core (the boot
        orr     r0, r0, r1                @ loader sets core 0's only)
        mcr     p15, 0, r0, c15, c0, 1
        isb
        mrc     p15, 0, r0, c15, c0, 1
        str     r0, [r12, #D1_DIAGA]
        .endif
        mrc     p15, 0, r0, c9, c12, 0    @ (0.39) PMU: the cycle counter
        orr     r0, r0, #1                @ running (PMCR.E), and user mode
        mcr     p15, 0, r0, c9, c12, 0    @ may read it (PMUSERENR.EN), so a
        mov     r0, #0x80000000           @ thread can time itself in cycles
        mcr     p15, 0, r0, c9, c12, 1    @ (PMCNTENSET.C)
        mov     r0, #1
        mcr     p15, 0, r0, c9, c14, 0
        mov     r0, #0
        mcr     p15, 0, r0, c8, c7, 0
        mcr     p15, 0, r0, c7, c5, 0
        mcr     p15, 0, r0, c7, c5, 6
        dsb
        isb
        ldr     r0, [r12, #D1_DACR]
        mcr     p15, 0, r0, c3, c0, 0
        mov     r0, #0
        mcr     p15, 0, r0, c2, c0, 2     @ TTBCR = 0
        ldr     r0, [r12, #D1_PRRR]
        mcr     p15, 0, r0, c10, c2, 0
        ldr     r0, [r12, #D1_NMRR]
        mcr     p15, 0, r0, c10, c2, 1
        mov     r0, #0
        mcr     p15, 0, r0, c13, c0, 1    @ CONTEXTIDR
        ldr     r0, [r12, #D1_VBAR]
        mcr     p15, 0, r0, c12, c0, 0
        ldr     r0, [r12, #D1_TTTBR]
        mcr     p15, 0, r0, c2, c0, 0
        isb
        mov     r0, #3
        str     r0, [r12, #D1_PROG]
        ldr     r0, [r12, #D1_SCTLR]
        mcr     p15, 0, r0, c1, c0, 0     @ MMU and caches on
        isb
        mov     r0, #4
        str     r0, [r12, #D1_PROG]
        ldr     r2, [r12, #D1_LOGDATA]
        ldr     r3, [r12, #D1_D2]
        ldr     r4, [r12, #D1_OSTTBR2]
        ldr     r1, [r12, #D1_STAGE2]
        bx      r1
        .if     (. - s1_start) > 0x200
        .error  "stage 1 is over &200 bytes: start_cores puts s1data at +&200"
        .endif
        .balign 0x200, 0
s1data:
s1_end:
