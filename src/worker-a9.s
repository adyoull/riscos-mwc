@ MWC, worker-a9.s: i.MX6 only, every core: the L2 cache, doorbells, timers and divides.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

        .ifdef  PLAT_A9
@ (b61, A9) The platform layer's routines, called by the macros (RDCNT,
@ DIVU, TMRCTL, TMRVAL) from core 0 and the workers alike. They may
@ corrupt r0-r3 and r12 (the macros keep them), never lr's caller's flags.
a9_gtva: .word  0                         @ the global timer's logical address (CBAR+&200; set at init)
a9_epva: .word  0                         @ EPIT2's logical address
a9_cxblk: .word 0                         @ MW_CXSEQ: the counter's top word and the last bottom word
a9_gicdva: .word 0                        @ (b65) the GIC distributor (CBAR+&1000)
a9_l2va: .word  0                         @ (b65) the L2C-310 outer cache (CBAR+&2000)
a9_srcva: .word 0                         @ (b72) the i.MX6 System Reset Controller

@ (b72) A worker stops for good: RISC OS is restarting (Service_PreReset),
@ which on the ARMX6 doesn't reset this core. Its private timer off, its
@ L1 data cache off, cleaned and invalidated (so nothing of its is lost or
@ written later over the new system), out of coherency (b118), said so in
@ the SRC, then WFI for ever with everything masked. Core 0 then holds it in reset
@ through the SRC. r12 = D2.
a9_resetpark:
        cpsid   aif
        mov     r0, #0
        TMRCTL  r0
        ldr     r9, [r12, #D2_CORE]
        adr     r10, a9_srcva
        ldr     r10, [r10]
        cmp     r10, #0                   @ (its translation in the TLB while
        ldrne   r0, [r10, #0x24]          @ the caches are on)
        dsb
        mrc     p15, 0, r0, c1, c0, 0     @ (b118) out of coherency, as Linux
        bic     r0, r0, #4                @ takes a core off line: its data cache
        mcr     p15, 0, r0, c1, c0, 0     @ off first, so nothing more comes in
        isb                               @ (only registers from here)
        mov     r0, #0
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4
        ubfx    r2, r0, #3, #10
        ubfx    r3, r0, #13, #15
        clz     r4, r2
.Lrp_w: mov     r5, r3
.Lrp_s: lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c14, 2    @ DCCISW
        subs    r5, r5, #1
        bge     .Lrp_s
        subs    r2, r2, #1
        bge     .Lrp_w
        dsb
        mrc     p15, 0, r0, c1, c0, 1     @ then out of the SCU's sight
        bic     r0, r0, #0x41             @ (ACTLR.SMP and FW)
        mcr     p15, 0, r0, c1, c0, 1
        isb
        dsb
        cmp     r10, #0                   @ done: say so in the SRC (GPR4, 6, 8
        beq     .Lrp_f                    @ for cores 1-3)
        movw    r0, #0x5041               @ "APRK"
        movt    r0, #0x4B52
        add     r1, r10, r9, lsl #3
        str     r0, [r1, #0x24]
        dsb
.Lrp_f: wfi
        b       .Lrp_f

@ (b65) MWC_CacheOp's outer half: the L2C-310 (PL310), which the CP15
@ operations to the point of coherency don't reach on a Cortex-A9. r0 = 0
@ clean and invalidate, 1 clean, 2 invalidate; r1 start, r2 end
@ (exclusive). By physical address, a line at a time: each page is
@ translated as USR would see it (ATS1CUR, or ATS1CUW to invalidate), so
@ a page the caller couldn't read (write) is left alone. Partial lines at
@ the ends of an invalidate are cleaned too. Then a cache sync. Keeps
@ every register and the flags.
a9_l2op:
        push    {r0-r12, lr}
        mrs     r10, apsr
        adr     r9, a9_l2va
        ldr     r9, [r9]
        cmp     r9, #0
        beq     9f
        cmp     r0, #3                    @ (b92) op 3 (to the point of
        bhs     9f                        @ unification): no outer-cache work
        ldr     r3, [r9, #0x100]          @ control: enabled?
        tst     r3, #1
        beq     9f
        mov     r6, r1                    @ the range as asked (for partial lines)
        mov     r7, r2
        cmn     r7, #32                   @ (b127) past the last line but one: the
        mvncs   r7, #31                   @ line's address would wrap to 0 and never
                                          @ get there (no program's memory is there)
        bic     r4, r1, #31               @ r4 = this line
        cmp     r0, #1
        movweq  r8, #0x7B0                @ clean line by PA
        movwhi  r8, #0x770                @ invalidate line by PA
        movwlo  r8, #0x7F0                @ clean and invalidate line by PA
@ (b120) No line operation may be given to the L2C-310 while one by way is
@ running, and RISC OS's whole-cache clean on core 0 is one, which MWC
@ doesn't hear of. So: wait for it before each page, and look again after:
@ one that began meanwhile is still running (a page takes some 10 us, a
@ whole clean over 100), and then that page is done again.
1:      cmp     r4, r7
        bhs     8f
        bl      l2_waybusy
        bne     1b
        mrs     r12, cpsr                 @ (b92) IRQs off from the ATS to the
        cpsid   i                         @ PAR read: an interrupt handler's own
        bl      l2_waybusy                @ ATS would replace the PAR. (b120)
        msrne   cpsr_c, r12               @ And to the end of the page
        bne     1b
        mov     r11, r4                   @ r11 = this page's first line
        cmp     r0, #2
        mcreq   p15, 0, r4, c7, c8, 3     @ ATS1CUW
        mcrne   p15, 0, r4, c7, c8, 2     @ ATS1CUR
        isb
        mrc     p15, 0, r5, c7, c4, 0     @ PAR
        tst     r5, #1
        bne     6f                        @ not allowed: skip the page
        lsr     r5, r5, #12
        lsl     r5, r5, #12               @ the page's PA
2:      ubfx    r3, r4, #0, #12
        orr     r3, r5, r3                @ this line's PA
        mov     r1, r8
        cmp     r8, #0x770                @ an invalidate's partial line:
        bne     3f                        @ clean it too
        cmp     r4, r6
        movlo   r1, #0x7F0
        add     r2, r4, #32
        cmp     r2, r7
        movhi   r1, #0x7F0
3:      str     r3, [r9, r1]
        add     r4, r4, #32
        cmp     r4, r7
        bhs     4f
        tst     r4, #0xFF0
        tsteq   r4, #0x00F                @ (a new page?)
        bne     2b
4:      dsb
        bl      l2_waybusy                @ (b120) did one begin? This page
        movne   r4, r11                   @ again
        msr     cpsr_c, r12
        b       1b
6:      msr     cpsr_c, r12
        orr     r4, r4, #0xFF0
        orr     r4, r4, #0x00F
        adds    r4, r4, #1                @ the next page
        bne     1b                        @ (b127: the top page was the last)
8:      bl      l2_waybusy
        bne     8b
        mov     r3, #0
        str     r3, [r9, #0x730]          @ cache sync
7:      ldr     r3, [r9, #0x730]
        tst     r3, #1
        bne     7b
9:      msr     apsr_nzcvq, r10
        pop     {r0-r12, pc}

@ (b120) NE: the L2C-310 (r9) is doing an operation by way. Corrupts r2, r3.
l2_waybusy:
        ldr     r2, [r9, #0x7FC]          @ clean and invalidate by way
        ldr     r3, [r9, #0x7BC]          @ clean by way
        orr     r2, r2, r3
        ldr     r3, [r9, #0x77C]          @ invalidate by way
        orr     r2, r2, r3
        lsls    r2, r2, #16
        bx      lr

@ (b111) The doorbells (DBRING): r1 = a mask of cores -> SGI 0 to them,
@ straight to GICD_SGIR. The HAL puts every interrupt in group 1 (IRQ), and
@ RISC OS runs in the secure state here, so the write needs NSATT (bit 15):
@ the HAL's own DBell_Ring writes without it (group 0, FIQ) and then with
@ it. Corrupts r0, r1.
a9_ring:
        adr     r0, a9_gicdva
        ldr     r0, [r0]
        and     r1, r1, #0xFF             @ (review) the target list only: no filter bits
        lsl     r1, r1, #16
        orr     r1, r1, #0x8000
        dsb                               @ what we wrote is out before the ring
        str     r1, [r0, #0xF00]          @ GICD_SGIR
        bx      lr

@ -> r0, r1 the counter: EPIT2 counted up (it counts down from &FFFFFFFF),
@ its top word from the block a9_cntupd keeps (a seqlock: a9_cntupd on
@ core 0 every 2 cs; the bottom word wraps every 65 s at 66 MHz).
a9_rdcnt:
        mrs     r12, apsr
        push    {r4, r5}
        adr     r5, a9_cxblk              @ (b82) the block, once
        ldr     r5, [r5]
1:      ldr     r4, [r5, #0]              @ seq
        tst     r4, #1
        bne     1b
        dmb
        ldr     r1, [r5, #4]              @ top word
        ldr     r2, [r5, #8]              @ bottom word then
        adr     r0, a9_epva
        ldr     r0, [r0]
        ldr     r0, [r0, #16]             @ EPITCNR (+&10; +&0C is the compare register)
        mvn     r0, r0
        dmb
        ldr     r3, [r5, #0]
        cmp     r3, r4
        bne     1b
        cmp     r0, r2
        addlo   r1, r1, #1                @ it wrapped since
        pop     {r4, r5}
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
        ldr     r1, [r1, #16]             @ EPITCNR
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
        .endif
        .ifdef PLAT_TI
        TI_WORKER_CODE
        .endif
        .balign 64
