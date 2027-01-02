@ MWC, start-cores.s: starting the other cores, or taking them over from an older MWC.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ Is there a worker block from an earlier load? r0 = 1 if so (reused), 0 if not.
find_workers:
        push    {r4-r10, lr}
        adrl    r0, str_var
        add     r1, r11, #MW_BUF
        mov     r2, #60
        mov     r3, #0
        mov     r4, #0
        swi     XOS_ReadVarVal
        bvs     8f
        add     r1, r11, #MW_BUF
        mov     r0, #0
        strb    r0, [r1, r2]
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     8f
        mov     r4, r2
        ldr     r0, [r4, #WH_MAGIC]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        bne     7f
        ldr     r0, [r4, #WH_NW]
        ldr     r1, [r11, #MW_NW]
        cmp     r0, r1
        bne     7f
        .ifdef  PLAT_TI
        b       7f                        @ never take over workers left running
        .endif
        ldr     r1, [r4, #WH_BUILD]
        cmp     r1, #2                    @ (b126) nothing holds the workers as a
        ldrhs   r1, [r4, #WH_SC]          @ module loads: a count left up is an
        movhs   r0, #0                    @ older MWC's, from a page move that
        strhs   r0, [r1, #SC_HOLD]        @ never ended
        ldr     r0, [r4, #WH_BUILD]
        cmp     r0, #BUILD
        beq     6f
        cmp     r0, #2                    @ build 2 on can move to a new block
        blo     7f
        bl      upgrade
        bvs     9f
        mov     r0, #1
        CLRV
        pop     {r4-r10, pc}
6:
        str     r4, [r11, #MW_WB]
        ldr     r0, [r4, #WH_SC]
        str     r0, [r11, #MW_SC]
        ldr     r0, [r4, #WH_IMG]
        str     r0, [r11, #MW_IMG]
        .ifdef  PLAT_A9
        bl      a9_errata                 @ (b99) core 0's bits and the SCU's
        .endif                            @ on a reload too
        mov     r0, #1
        str     r0, [r11, #MW_REUSED]
        ldr     r1, [r11, #MW_NW]         @ (b107, review) this load's view of
        ldr     r2, [r11, #MW_MONO]       @ OS_ReadMonotonicTime's word, for
        add     r3, r4, #WH_D2            @ the reused workers too
61:     cmp     r1, #0
        beq     62f
        ldr     r0, [r3, r1, lsl #2]
        str     r2, [r0, #D2_MONO]
        sub     r1, r1, #1
        b       61b
62:     dsb
        ldr     r10, [r11, #MW_SC]        @ tidy what an earlier instance left
        ldr     r0, [r10, #SC_HOLD]
        add     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        mov     r0, #0
        bl      wait_idle
        mov     r0, #0
        str     r0, [r10, #SC_HEAD]
        str     r0, [r10, #SC_TAIL]
        str     r0, [r10, #SC_FWDHEAD]
        str     r0, [r10, #SC_FWDTAIL]
        str     r0, [r10, #SC_WAITHEAD]
        str     r0, [r10, #SC_LIVE]
        str     r0, [r10, #SC_PRIOS]      @ (b118)
        str     r0, [r10, #SC_PREB]
        str     r0, [r10, #SC_L1REQ]      @ (b121, review) this load's cleans of
        str     r0, [r10, #SC_L1ACK+4]    @ the L1s are counted from 1 again:
        str     r0, [r10, #SC_L1ACK+8]    @ the last load's answers aren't its
        str     r0, [r10, #SC_L1ACK+12]
        .ifdef  PLAT_TI
        ldr     r1, [r11, #MW_NODB]       @ this load's core 0 doorbell policy
        str     r1, [r10, #SC_NODB]
        .else
        str     r0, [r10, #SC_NODB]       @ *MWCDoorbell off was the last load's
        .endif
        ldr     r0, [r10, #SC_GEN]        @ and no worker takes a new table for
        add     r0, r0, #1                @ an old one at the same address
        str     r0, [r10, #SC_GEN]
        ldr     r0, [r10, #SC_HOLD]
        sub     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        bl      bump_rel
        mov     r0, #1
        CLRV
        pop     {r4-r10, pc}
7:      adrl    r0, e_old
9:      SETV
        pop     {r4-r10, pc}

8:      mov     r0, #0
        CLRV
        pop     {r4-r10, pc}

@ The cores run an older worker block (r4, build 2 or later) with no threads:
@ make a new block and move them to it. Then free the old one.
upgrade:
        push    {r4-r10, lr}
        mov     r9, r4                    @ old block
        ldr     r10, [r9, #WH_SC]
        str     r10, [r11, #MW_SC]        @ (wait_idle looks at MW_SC)
        ldr     r0, [r10, #SC_HOLD]       @ hold it, and wait for idle cores
        add     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        mov     r0, #0
        bl      wait_idle
        ldr     r1, [r10, #SC_LIVE]
        orr     r0, r0, r1
        cmp     r0, #0
        bne     8f                        @ threads still there: can't move
        bl      build_block               @ MW_WB, MW_SC, MW_IMG = the new one
        bvs     10f
        ldr     r8, [r11, #MW_WB]
        str     r8, [r10, #SC_MOVETO]     @ move, cores
        dsb
        sev
        RDCNT    r4, r5
        mov     r7, #1
1:      add     r1, r8, #WH_D2
        ldr     r1, [r1, r7, lsl #2]
        dmb
        ldr     r0, [r1, #D2_READY]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        beq     2f
        RDCNT    r0, r1
        sub     r0, r0, r4
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1
        blo     1b
        b       5f                        @ (b90) didn't move: undo, or refuse later loads
2:      add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     1b
        mov     r0, #7                    @ every core has moved: free the old block
        ldr     r2, [r9, #WH_RAW]
        swi     XOS_Module
        mov     r0, r8                    @ MWC$Workers = the new block
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertHex8
        adrl    r0, str_var
        add     r1, r11, #MW_BUF
        mov     r2, #8
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
        .ifdef  PLAT_A9
        bl      a9_errata                 @ (b99) core 0's bits and the SCU's
        .endif
        mov     r0, #2
        str     r0, [r11, #MW_REUSED]
        CLRV
        pop     {r4-r10, pc}
8:      ldr     r0, [r10, #SC_HOLD]
        sub     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb                               @ (0.33)
        sev
        adrl    r0, e_old
9:      SETV
        pop     {r4-r10, pc}
10:     ldr     r1, [r10, #SC_HOLD]       @ (b124) no memory for it: the hold off
        sub     r1, r1, #1                @ (it stayed, and the old block's next
        str     r1, [r10, #SC_HOLD]       @ load ran no threads). r0 = the error
        dsb
        sev
        b       9b
@ (b90) Core r7 didn't move within a second. Before b90 the old block
@ kept SC_MOVETO and SC_HOLD set, so a later load reused it with every
@ idle core leaving for the abandoned block: no threads ran. Now: take
@ the move back; if no core had moved (and none has by now), the old
@ block works as before and the new one is freed; if some had, the
@ cores are split, so mark the old block unusable (a later load then
@ says "restart the machine") and leave the new block alone.
5:      mov     r0, #0
        str     r0, [r10, #SC_MOVETO]
        dsb
        mov     r6, #1                    @ any core on the new block now?
        ldr     r5, [r11, #MW_NW]
51:     add     r1, r8, #WH_D2
        ldr     r1, [r1, r6, lsl #2]
        dmb
        ldr     r0, [r1, #D2_READY]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        beq     52f
        add     r6, r6, #1
        cmp     r6, r5
        bls     51b
        ldr     r0, [r10, #SC_HOLD]       @ none: the old block as it was
        sub     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        sev
        mov     r0, #7
        ldr     r2, [r8, #WH_RAW]
        swi     XOS_Module
        b       53f
52:     mov     r0, #0                    @ split: no load may use the old block
        str     r0, [r9, #WH_MAGIC]
        dsb
53:     ldr     r0, [r9, #WH_SC]          @ MW_WB/MW_SC back to the old block
        str     r9, [r11, #MW_WB]
        str     r0, [r11, #MW_SC]
        ldr     r0, [r9, #WH_IMG]
        str     r0, [r11, #MW_IMG]
        adrl    r0, e_start
        SETV
        pop     {r4-r10, pc}

@ Make a new worker block (header, image, scheduler, per-core data, stacks):
@ MW_WB, MW_SC, MW_IMG point at it. Frame: +20 D2 base, +24 stacks, +28 image size
build_block:
        push    {r4-r10, lr}
        sub     sp, sp, #64
        adrl    r0, wk_start
        adrl    r1, wk_end
        sub     r0, r1, r0
        add     r0, r0, #63
        bic     r0, r0, #63
        str     r0, [sp, #28]
        ldr     r7, [r11, #MW_NW]
        mov     r1, #(D2_SIZE + STK_SIZE)
        mul     r3, r7, r1
        add     r3, r3, r0
        add     r3, r3, #(WH_SIZE + SC_SIZE)
        mov     r6, r3                    @ bytes used
        add     r3, r3, #4096
        mov     r0, #6
        swi     XOS_Module
        bvs     99f
        mov     r5, r2                    @ raw block
        add     r10, r2, #4096
        sub     r10, r10, #1
        lsr     r10, r10, #12
        lsl     r10, r10, #12             @ WB
        mov     r0, #0                    @ zero it
        mov     r1, #0
1:      str     r0, [r10, r1]
        add     r1, r1, #4
        cmp     r1, r6
        blo     1b
        movw    r0, #(MAGIC & 0xFFFF)
        movt    r0, #(MAGIC >> 16)
        str     r0, [r10, #WH_MAGIC]
        mov     r0, #BUILD
        str     r0, [r10, #WH_BUILD]
        str     r7, [r10, #WH_NW]
        str     r5, [r10, #WH_RAW]
        add     r4, r10, #WH_SIZE         @ the image
        str     r4, [r10, #WH_IMG]
        adrl    r1, wk_start
        ldr     r2, [sp, #28]
        mov     r3, #0
2:      ldr     r0, [r1, r3]
        str     r0, [r4, r3]
        add     r3, r3, #4
        cmp     r3, r2
        blo     2b
        add     r9, r4, r2                @ SC
        str     r9, [r10, #WH_SC]
        mov     r0, #255                  @ (0.33) the run queue's mask: 256 slots
        str     r0, [r9, #SC_MASK]
        str     r7, [r9, #SC_NWK]         @ (b118)
        str     r10, [r11, #MW_WB]
        str     r9, [r11, #MW_SC]
        str     r4, [r11, #MW_IMG]
        ldr     r0, [r11, #MW_DB]         @ (b75) for sc_push's doorbells
        str     r0, [r9, #SC_DBDEV]
        .ifdef PLAT_TI
        mov     r0, #1
        str     r0, [r9, #SC_NODB]
        .endif
        add     r8, r9, #SC_SIZE          @ D2 base
        str     r8, [sp, #20]
        mov     r0, #D2_SIZE
        mul     r0, r7, r0
        add     r0, r8, r0
        str     r0, [sp, #24]             @ stacks base
        @ per-core data
        mov     r6, #1
3:      sub     r0, r6, #1
        ldr     r8, [sp, #20]
        mov     r1, #D2_SIZE
        mla     r8, r0, r1, r8
        add     r1, r10, #WH_D2
        str     r8, [r1, r6, lsl #2]
        ldr     r2, [sp, #24]
        mov     r1, #STK_SIZE
        mla     r2, r0, r1, r2
        add     r1, r2, #1024
        str     r1, [r8, #D2_STK_FIQ]
        add     r1, r2, #2048
        str     r1, [r8, #D2_STK_IRQ]
        add     r1, r2, #3072
        str     r1, [r8, #D2_STK_UND]
        add     r1, r2, #4096
        str     r1, [r8, #D2_STK_ABT]
        add     r1, r2, #8192
        str     r1, [r8, #D2_STK_SVC]
        ldr     r1, [r11, #MW_OSTTBR]
        str     r1, [r8, #D2_OSTTBR]
        str     r9, [r8, #D2_SCHED]
        str     r6, [r8, #D2_CORE]
        .ifdef  PLAT_A9                   @ (A9: the private timer's ticks a ms,
        ldr     r1, [r11, #MW_PTFREQ]     @ at load)
        mov     r2, #1000
        DIVU    r1, r1, r2
        add     r2, r11, #MW_EXT          @ (b111) or the CPU clock's now, once
        ldr     r2, [r2, #EX_SLICE]       @ slice_track has one
        cmp     r2, #0
        movne   r1, r2
        .else
        ldr     r1, [r11, #MW_TPMS]       @ (b61) freq / 1000, worked out once
        .endif
        str     r1, [r8, #D2_SLICE]
        ldr     r1, [r11, #MW_FREQ]       @ (b61) for MWC_ReadCounter on a worker
        str     r1, [r8, #D2_FREQ]
        ldr     r1, [r11, #MW_MONO]       @ (b107) OS_ReadMonotonicTime on a worker
        str     r1, [r8, #D2_MONO]
        ldr     r1, [r11, #MW_DB]
        str     r1, [r8, #D2_DBELL]
        ldr     r1, [r11, #MW_HALSB]
        str     r1, [r8, #D2_HALSB]
        ldr     r1, [r11, #MW_IRQSRC]
        str     r1, [r8, #D2_IRQSRC]
        ldr     r1, [r11, #MW_IRQCLR]
        str     r1, [r8, #D2_IRQCLR]
        ldr     r1, [r11, #MW_IRQEN]
        str     r1, [r8, #D2_IRQEN]
        movw    r1, #(SWIBASE & 0xFFFF)
        movt    r1, #(SWIBASE >> 16)
        str     r1, [r8, #D2_SWIBASE]
        .ifdef PLAT_TI
        mov     r1, #TI_TIMER_PPI
        str     r1, [r8, #D2_TIMERDEV]
        mov     r1, #TI_SGI
        str     r1, [r8, #D2_DBDEV]
        .else
        .ifdef  PLAT_A9                   @ the private timer, PPI 29: the i.MX6
        mov     r1, #157                  @ HAL numbers core n's (n > 0) own
        add     r1, r1, r6, lsl #5        @ interrupts 128 + 32n + ID (probe6:
        .else                             @ the doorbells, SGI 0, are 160/192/224)
        push    {r0, lr}                  @ (b119) the timer (CNTP, non-secure):
        bl      pi_kind
        cmp     r0, #1
        moveq   r1, #222                  @ Pi 4, GIC: PPI 30, 192 + 32*core + 30
        addeq   r1, r1, r6, lsl #5
        movne   r1, #89                   @ Pi 2/3, BCM2836: iDev_QA7_CNTPNSIRQ +
        addne   r1, r1, r6                @ core, (64 + 21) + 4 + core
        pop     {r0, lr}
        .endif
        str     r1, [r8, #D2_TIMERDEV]
        .ifdef  PLAT_A9
        sub     r1, r1, #29               @ (b65) SGI 0 on this core: the
        str     r1, [r8, #D2_DBDEV]       @ doorbell new work rings
        .else
        push    {r0-r3, r12, lr}          @ (b109) this core's doorbell, as
        ldr     r0, [r11, #MW_DB]         @ the HAL numbers it (GetIRQ): a
        mov     r1, r6                    @ hold rings it to stop a thread now
        ldr     r3, [r0, #64]             @ (8-byte aligned stack: 6 words)
        blx     r3
        cmn     r0, #1                    @ (review) none: 0; else without
        moveq   r0, #0                    @ the flag in bit 31, as MW_DEV0
        bicne   r0, r0, #0x80000000
        str     r0, [r8, #D2_DBDEV]
        pop     {r0-r3, r12, lr}
        .endif
        .endif
        add     r6, r6, #1
        cmp     r6, r7
        bls     3b
        @ make the code visible to every core
        mov     r0, #0
        swi     XOS_SynchroniseCodeAreas
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        add     sp, sp, #64
        CLRV
        pop     {r4-r10, pc}
99:     add     sp, sp, #64
        SETV
        pop     {r4-r10, pc}

@ Start the worker cores on a new worker block. Frame: [sp] l1log, +4 l1phys,
@ +8 bplog, +12 bpphys, +16 entry, +40 error
start_cores:
        push    {r4-r10, lr}
        sub     sp, sp, #64
        .ifdef PLAT_TI
        bl      ti_prepare_core
        bvs     90f
        str     r0, [sp, #44]             @ MPU_WUGEN mapping
        .endif
        bl      build_block
        bvs     90f
        ldr     r10, [r11, #MW_WB]
        @ bootstrap memory
        ldr     r12, [r11, #MW_SWIRAMA]
        orr     r12, r12, #0x20000
        mov     r0, #17408
        mov     r1, #16384
        mov     r2, #0
        swi     XOS_CallASWIR12
        bvs     90f
        str     r0, [sp, #0]
        str     r1, [sp, #4]
        ldr     r12, [r11, #MW_SWIRAMA]
        orr     r12, r12, #0x20000
        mov     r0, #4096
        mov     r1, #4096
        mov     r2, #0
        swi     XOS_CallASWIR12
        bvs     88f
        str     r0, [sp, #8]
        str     r1, [sp, #12]
        ldr     r4, [r11, #MW_IMG]        @ stage 2 entry, and its megabyte
        ldr     r0, [r4, #IMG_ENTRY]
        add     r4, r4, r0
        str     r4, [sp, #16]
        lsr     r5, r4, #20
        add     r0, r4, #512
        cmp     r5, r0, lsr #20
        bne     86f
        ldr     r0, [sp, #8]
        cmp     r5, r0, lsr #20
        beq     86f
        ldr     r0, [sp, #12]
        cmp     r5, r0, lsr #20
        beq     86f
        @ the temporary table
        ldr     r6, [sp, #0]
        mov     r0, #0
        mov     r1, #0
4:      str     r0, [r6, r1]
        add     r1, r1, #4
        cmp     r1, #17408
        blo     4b
        ldr     r0, [sp, #4]
        add     r0, r0, #16384
        orr     r0, r0, #1                @ L1 entry: the one L2 table
        ldr     r1, [sp, #8]
        lsr     r1, r1, #20
        str     r0, [r6, r1, lsl #2]
        ldr     r1, [sp, #12]
        lsr     r1, r1, #20
        str     r0, [r6, r1, lsl #2]
        add     r2, r6, #16384
        ldr     r3, [sp, #12]
        movw    r0, #0x452
        orr     r0, r3, r0                @ the bootstrap page, at both addresses
        ldr     r1, [sp, #8]
        ubfx    r1, r1, #12, #8
        str     r0, [r2, r1, lsl #2]
        ubfx    r1, r3, #12, #8
        str     r0, [r2, r1, lsl #2]
        ldr     r0, [r11, #MW_L1PT]       @ stage 2's megabyte as the OS maps it
        ldr     r0, [r0, r5, lsl #2]
        str     r0, [r6, r5, lsl #2]
        @ stage 1 code and data
        ldr     r6, [sp, #8]
        adrl    r1, s1_start
        adrl    r2, s1_end
        sub     r2, r2, r1
        mov     r3, #0
5:      ldr     r0, [r1, r3]
        str     r0, [r6, r3]
        add     r3, r3, #4
        cmp     r3, r2
        blo     5b
        add     r6, r6, #0x200
        mrc     p15, 0, r0, c3, c0, 0
        str     r0, [r6, #D1_DACR]
        mrc     p15, 0, r0, c10, c2, 0
        str     r0, [r6, #D1_PRRR]
        mrc     p15, 0, r0, c10, c2, 1
        str     r0, [r6, #D1_NMRR]
        ldr     r0, [r11, #MW_IMG]
        ldr     r1, [r0, #IMG_VTAB]
        add     r0, r0, r1
        str     r0, [r6, #D1_VBAR]
        ldr     r0, [sp, #4]
        ldr     r1, [r11, #MW_OSTTBR]
        and     r1, r1, #0x7F
        orr     r0, r0, r1
        str     r0, [r6, #D1_TTTBR]
        mrc     p15, 0, r0, c1, c0, 0
        bic     r0, r0, #0x2000           @ VBAR, not high vectors
        str     r0, [r6, #D1_SCTLR]
        str     r4, [r6, #D1_STAGE2]
        str     r6, [r6, #D1_LOGDATA]
        ldr     r0, [r11, #MW_OSTTBR]
        str     r0, [r6, #D1_OSTTBR2]
        .ifdef  PLAT_A9
        bl      a9_errata                 @ (b95) -> r0 the bits (core 0's done)
        str     r0, [r6, #D1_DIAGSET]
        .endif
        @ start each core
        mov     r7, #1
6:      mov     r0, #0
        str     r0, [r6, #D1_PROG]
        add     r1, r10, #WH_D2
        ldr     r0, [r1, r7, lsl #2]
        str     r0, [r6, #D1_D2]
        dsb
        mov     r0, r7
        ldr     r1, [sp, #12]
        mov     r8, #0
        .ifdef PLAT_TI
        ldr     r0, [sp, #44]
        bl      ti_start_core
        .else
        mov     r9, #58                   @ HAL_SMPStartup
        swi     XOS_Hardware
        .endif
        bvs     84f
        RDCNT    r4, r5       @ wait up to a second
7:      dmb
        ldr     r0, [r6, #D1_PROG]
        cmp     r0, #6
        bge     8f
        RDCNT    r0, r1
        sub     r0, r0, r4
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1
        blo     7b
        adrl    r0, e_start
        b       84f
8:      dmb                               @ (b118: READY is stored first)
        add     r1, r10, #WH_D2
        ldr     r0, [r1, r7, lsl #2]
        ldr     r0, [r0, #D2_READY]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        adrlne  r0, e_start
        bne     84f
        .ifdef  PLAT_TI
        bl      ti_unboot                 @ the ROM mustn't send core 1 here again
        .endif
        .ifdef  PLAT_A9
        ldr     r0, [r6, #D1_DIAGB]       @ (b95) for *MWCInfo
        add     r1, r11, #4032
        add     r1, r1, #MW_DIAG-4032
        str     r0, [r1, r7, lsl #3]
        add     r1, r1, #4
        ldr     r0, [r6, #D1_DIAGA]
        str     r0, [r1, r7, lsl #3]
        .endif
        add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     6b
        bl      free_boot
        @ MWC$Workers: a reload finds the running cores again
        mov     r0, r10
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertHex8
        adrl    r0, str_var
        add     r1, r11, #MW_BUF
        mov     r2, #8
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
        add     sp, sp, #64
        CLRV
        pop     {r4-r10, pc}
84:
        .ifdef  PLAT_TI
        bl      ti_failed                 @ stop it again if it can be
        .endif
        b       90f                       @ error after starting some cores
                                          @ (b118) the bootstrap memory stays
                                          @ claimed: a core that comes late
                                          @ still runs in it and on its table
                                          @ (it's PCI RAM: USB's DMA would have
                                          @ had it next)
86:     bl      free_boot
        adrl    r0, e_layout
        b       90f
88:     str     r0, [sp, #40]
        ldr     r12, [r11, #MW_SWIRAMF]
        orr     r12, r12, #0x20000
        ldr     r0, [sp, #0]
        swi     XOS_CallASWIR12
        ldr     r0, [sp, #40]
90:     add     sp, sp, #64
        SETV
        pop     {r4-r10, pc}

@ Free the bootstrap memory (frame of start_cores, one word deeper: lr pushed)
free_boot:
        push    {r0-r3, lr}
        ldr     r12, [r11, #MW_SWIRAMF]
        orr     r12, r12, #0x20000
        ldr     r0, [sp, #20+0]
        swi     XOS_CallASWIR12
        ldr     r12, [r11, #MW_SWIRAMF]
        orr     r12, r12, #0x20000
        ldr     r0, [sp, #20+8]
        swi     XOS_CallASWIR12
        pop     {r0-r3, pc}
