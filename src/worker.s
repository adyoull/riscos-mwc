@ MWC, worker.s: the worker cores: where they start, choosing a thread, and running it.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ The worker image: copied into the worker block, run by the worker cores
@ (and its sc_ routines by core 0 too). Position independent; each worker
@ finds its own data through TPIDRPRW.
        .balign 32
wk_start:
        .word   wk_entry - wk_start
        .word   wk_vtab - wk_start
        .word   wk_exit - wk_start
        .word   sc_lock - wk_start
        .word   sc_unlock - wk_start
        .word   sc_push - wk_start
        .word   sc_wake - wk_start
        .word   sc_reap - wk_start
        .word   sc_qremove - wk_start
        .word   sc_unlink_wait - wk_start
        .word   sc_unlink_fwd - wk_start
        .word   wk_adopt - wk_start

@ From stage 1, MMU on with the temporary table: r2 = stage 1 data
@ (logical), r3 = this core's D2, r4 = the OS's TTBR0.
wk_entry:
        mcr     p15, 0, r4, c2, c0, 0
        isb
        mov     r0, #0
        mcr     p15, 0, r0, c8, c7, 0     @ TLBIALL
        mcr     p15, 0, r0, c7, c5, 0     @ ICIALLU
        mcr     p15, 0, r0, c7, c5, 6     @ BPIALL
        dsb
        isb
        mov     r0, #5
        str     r0, [r2, #D1_PROG]
        mov     r5, r2
        b       wk_common

@ From an older worker image (a reload of MWC): SVC mode, IRQs off, MMU on,
@ r3 = this core's D2 in the new block.
wk_adopt:
        mov     r5, #0
@ r3 = this core's D2, r5 = stage 1's progress word (0 when adopting).
wk_common:
        mcr     p15, 0, r3, c13, c0, 4    @ TPIDRPRW = this core's data
        mov     r12, r3
        str     r5, [r12, #D2_PROGLOG]
        ldr     r0, [r12, #D2_STK_ABT]
        cps     #0x17
        mov     sp, r0
        ldr     r0, [r12, #D2_STK_UND]
        cps     #0x1b
        mov     sp, r0
        ldr     r0, [r12, #D2_STK_IRQ]
        cps     #0x12
        mov     sp, r0
        ldr     r0, [r12, #D2_STK_FIQ]
        cps     #0x11
        mov     sp, r0
        cps     #0x13
        ldr     sp, [r12, #D2_STK_SVC]
        adrl    r0, wk_vtab
        mcr     p15, 0, r0, c12, c0, 0    @ VBAR: this image's vectors
        isb
        mov     r0, #0xf00000
        mcr     p15, 0, r0, c1, c0, 2     @ CPACR: VFP/NEON
        isb
        mov     r0, #0x40000000
        vmsr    fpexc, r0
        vmrs    r0, fpexc
        str     r0, [r12, #D2_FPEXC]
        .ifndef PLAT_A9
        mrc     p15, 0, r1, c14, c0, 0    @ CNTKCTL: user mode may read the counters;
        mov     r0, #0xF7                 @ an event every 2^16 ticks (deadlines):
        cmp     r1, #0x2000000            @ 1.2 ms on a Pi 4. (b136) Every 2^14 at
        movlo   r0, #0xD7                 @ a Pi 2's and 3's 19.2 MHz, 0.85 ms
        mcr     p15, 0, r0, c14, c1, 0
        .endif
        mrc     p15, 0, r0, c1, c0, 0
        str     r0, [r12, #D2_SCTLR]
        mrc     p15, 0, r0, c2, c0, 0
        str     r0, [r12, #D2_TTBR0]
        mrc     p15, 0, r0, c0, c0, 5
        str     r0, [r12, #D2_MPIDR]
        mrs     r0, cpsr
        str     r0, [r12, #D2_CPSR]
        mov     r0, #0
        TMRCTL     r0    @ timer off
        .ifdef PLAT_TI
        bl      ti_worker_enable
        .else
        ldr     r0, [r12, #D2_TIMERDEV]   @ this core's timer PPI (banked: enabled here)
        ldr     r9, [r12, #D2_HALSB]
        ldr     r3, [r12, #D2_IRQEN]
        blx     r3
        mrc     p15, 0, r12, c13, c0, 4
        str     r0, [r12, #D2_ENRES]
        ldr     r0, [r12, #D2_DBDEV]      @ (b65) and its doorbell (SGI 0;
        cmp     r0, #0                    @ b109 the Pi's too, for holds)
        ble     1f
        ldr     r9, [r12, #D2_HALSB]
        ldr     r3, [r12, #D2_IRQEN]
        blx     r3
        mrc     p15, 0, r12, c13, c0, 4
1:
        .endif
        movw    r0, #(MAGIC & 0xFFFF)
        movt    r0, #(MAGIC >> 16)
        str     r0, [r12, #D2_READY]
        dsb                               @ (b118) then this, the last thing done
        mov     r0, #6                    @ to the bootstrap page: core 0 frees it
        cmp     r5, #0
        strne   r0, [r5, #D1_PROG]
        dsb
        sev

@ Look for a thread. SVC mode, IRQs off.
sched_idle:
        cpsid   if, #0x13                 @ (0.45: FIQ too)
        mrc     p15, 0, r12, c13, c0, 4
        ldr     sp, [r12, #D2_STK_SVC]
        mov     r0, #0
        TMRCTL     r0    @ timer off
        isb
        str     r0, [r12, #D2_CUR]
        str     r0, [r12, #D2_STATE]
        ldr     r10, [r12, #D2_SCHED]
        ldr     r1, [r12, #D2_CORE]
        add     r1, r10, r1, lsl #2
        str     r0, [r1, #SC_CUR]
        ldr     r1, [r10, #SC_PUSHES]     @ look at the queue once whatever we
        mvn     r1, r1                    @ saw last time: we may have taken
        str     r1, [r12, #D2_SEENP]      @ one thread and left ours queued
1:
        .ifdef  PLAT_TI
        ldr     r1, [r10, #SC_RSTPARK]
        cmp     r1, #0
        bne     ti_reset_park
        .endif
        ldr     r1, [r10, #SC_MOVETO]     @ a newer MWC wants this core
        cmp     r1, #0
        bne     rehome
        ldr     r1, [r10, #SC_NDLLO]      @ a futex deadline passed?
        ldr     r2, [r10, #SC_NDLHI]
        orrs    r3, r1, r2
        beq     2f
        RDCNT    r3, r4
        subs    r3, r3, r1
        sbcs    r4, r4, r2
        blo     2f
        bl      sc_lock
        bl      sc_expire
        bl      sc_unlock
2:      ldr     r1, [r10, #SC_HOLD]       @ look without the lock first: taking
        cmp     r1, #0                    @ it (LDREX/STREX) sets the event
        bne     3f                        @ register, so WFE wouldn't sleep
        ldr     r1, [r10, #SC_HEAD]
        ldr     r2, [r10, #SC_TAIL]
        cmp     r1, r2
        beq     3f
        ldr     r1, [r10, #SC_CAPMODE]    @ (b103) work, but the clock isn't
        cmp     r1, #0                    @ at the cap yet: ask core 0 for it
        beq     23f                       @ and wait (it sevs when it's done)
        ldr     r1, [r10, #SC_CAPPED]
        cmp     r1, #0
        bne     23f
        ldr     r1, [r10, #SC_CAPREQ]
        cmp     r1, #0
        bne     3f
        mov     r1, #1
        str     r1, [r10, #SC_CAPREQ]
        dsb
        ldr     r1, [r10, #SC_NODB]       @ (doorbell off: core 0's ticker sees it)
        cmp     r1, #0
        bne     3f
        ldr     r0, [r12, #D2_DBELL]      @ ring core 0
        mov     r1, #1
        DBRING
        mrc     p15, 0, r12, c13, c0, 4
        b       3f
23:
        ldr     r1, [r10, #SC_PUSHES]     @ anything new since our last look?
        ldr     r2, [r10, #SC_REL]
        ldr     r3, [r12, #D2_SEENP]
        ldr     r4, [r12, #D2_SEENR]
        cmp     r1, r3
        cmpeq   r2, r4
        beq     3f
        str     r1, [r12, #D2_SEENP]
        str     r2, [r12, #D2_SEENR]
        bl      pop
        cmp     r0, #0
        bne     run
3:      ldr     r1, [r12, #D2_TTBDROP]    @ (0.28) core 0 is freeing the
        cmp     r1, #0                    @ private table we're on: the OS's
        beq     4f
        mov     r1, #0
        bl      setttb
        str     r1, [r12, #D2_CURTTB]
        dsb
        str     r1, [r12, #D2_TTBDROP]
4:      bl      l1_answer                 @ (b120: an idle Pi worker takes no IRQs)
        LATEABT D2_LAN                    @ (b121)
        bl      wd_check                  @ (0.25)
        ldr     r1, [r10, #SC_NDLLO]      @ (0.33) the timer's event stream
        ldr     r2, [r10, #SC_NDLHI]      @ (a wake about every 1.2 ms) only
        orr     r1, r1, r2                @ while a futex deadline is pending
        ldr     r2, [r12, #D2_WDMW]       @ or the watchdog is on: otherwise
        orr     r1, r1, r2                @ sleep until a SEV (new work, a
        .ifdef  DOORBELL_WFI              @ deadline, a hold released, a move)
        @ (A9) No event stream: the private timer, 1 ms, with IRQs let in
        @ (the tick SEVs when idle, so one just before the WFE isn't lost).
        @ And on the ARMX6 something keeps setting the event register (WFE
        @ came back about 5 million times a second, first load): after 64
        @ wakes in a row that found nothing, WFI with the 1 ms timer instead,
        @ until there's work again (new work waits up to 1 ms then).
        ldr     r2, [r12, #D2_EMPTY]
        add     r2, r2, #1
        str     r2, [r12, #D2_EMPTY]
        cmp     r2, #64
        bhs     .Lidle_wfi
        cmp     r1, #0
        beq     .Lidle_nowake
        ldr     r1, [r12, #D2_SLICE]
        TMRVAL  r1
        mov     r1, #1
        TMRCTL  r1
.Lidle_nowake:
        ldr     r1, [r12, #D2_WFES]
        add     r1, r1, #1
        str     r1, [r12, #D2_WFES]
        cpsie   i
        wfe
        cpsid   i
        b       1b
.Lidle_wfi:
        mov     r3, r1                    @ (b118) idle for over a second, with no
        ldr     r1, [r12, #D2_SLICE]      @ deadline and no watchdog: a tick each
        cmp     r3, #0                    @ 10 ms, not 1. New work and a table
        bne     .Lidle_t1                 @ drop ring this core's doorbell
        movw    r3, #1064
        cmp     r2, r3
        addhs   r1, r1, r1, lsl #2
        lslhs   r1, r1, #1
.Lidle_t1:
        TMRVAL  r1
        mov     r1, #1
        TMRCTL  r1
        ldr     r1, [r12, #D2_WFES]
        add     r1, r1, #1
        str     r1, [r12, #D2_WFES]
        @ (b65) Asleep in WFI: say so (SC_WFIB, this core's byte), so new
        @ work rings this core's doorbell (sc_push), then look at the queue
        @ once more (work pushed before the byte was seen).
        ldr     r2, [r12, #D2_CORE]
        add     r2, r2, #SC_WFIB
        mov     r1, #1
        strb    r1, [r10, r2]
        dsb
        ldr     r1, [r10, #SC_HEAD]
        ldr     r3, [r10, #SC_TAIL]
        cmp     r1, r3
        bne     .Lidle_up
        ldr     r3, [r12, #D2_TICKS]      @ (b64) WFI comes back early on the
        ldr     r4, [r12, #D2_DBW]        @ ARMX6 too (about 450 times a tick,
.Lidle_w2:                                @ nothing pending: b63's record). So
        dsb                               @ sleep again, looking only at this
        wfi                               @ core's own data, until the timer
        cpsie   i                         @ has ticked or the doorbell rang.
        isb                               @ (b124) IRQs masked at the WFI (one
        cpsid   i                         @ that waits still wakes it): let in
                                          @ before, a doorbell could be taken
                                          @ just ahead of the WFI, which then
                                          @ slept to the timer, up to 10 ms
        ldr     r1, [r12, #D2_WAKEW]
        add     r1, r1, #1                @ (WFI returns, for *MWCInfo)
        str     r1, [r12, #D2_WAKEW]
        ldr     r1, [r12, #D2_DBW]
        cmp     r1, r4
        bne     .Lidle_up
        ldr     r1, [r12, #D2_TICKS]
        cmp     r1, r3
        beq     .Lidle_w2
.Lidle_up:
        ldr     r2, [r12, #D2_CORE]
        add     r2, r2, #SC_WFIB
        mov     r1, #0
        strb    r1, [r10, r2]
        b       1b
        .else
        mrc     p15, 0, r2, c14, c1, 0
        cmp     r1, #0
        biceq   r3, r2, #4                @ CNTKCTL.EVNTEN
        orrne   r3, r2, #4
        cmp     r3, r2
        mcrne   p15, 0, r3, c14, c1, 0
        isb
        ldr     r1, [r12, #D2_WFES]
        add     r1, r1, #1
        str     r1, [r12, #D2_WFES]
        wfe
        b       1b
        .endif

@ Move to a newer worker block (r1): its image adopts this core.
rehome: ldr     r2, [r12, #D2_CORE]
        add     r3, r1, #WH_D2
        ldr     r3, [r3, r2, lsl #2]
        ldr     r4, [r1, #WH_IMG]
        ldr     r5, [r4, #IMG_ADOPT]
        add     r5, r4, r5
        bx      r5

@ (b121) A late abort. The processor reports an access that the memory system
@ refused some time after it (an asynchronous external abort). MWC's own code
@ runs with these masked, so one that comes while this core is idle or in MWC
@ waits; the next thread would take it in its first instructions and be
@ stopped for it. LATEABT looks (ISR.A) as a thread leaves the core (acct:
@ then it's most likely that thread's), as the core idles and before a thread
@ starts (then it's MWC's own, or came in between), and late_take takes it
@ here. r12 = D2, r1 = the record's offset in it; any mode but user's, IRQs
@ off. (In abort mode, from tfault: v_dabt nests, and lr_abt and spsr_abt
@ are saved by then.) Corrupts r1-r3.
late_take:
        push    {r0, r1, r4-r6, lr}
        mov     r1, #0
        str     r1, [r12, #D2_LAGOT]
        dsb
        cpsie   a                         @ v_dabt sees it came in here, puts
late_from:                                @ its FSR in D2_LAGOT and comes back
        isb                               @ with them masked again
        nop
        nop
late_to:
        cpsid   a
        ldr     r1, [r12, #D2_LAGOT]
        cmp     r1, #0
        beq     9f
        ldr     r3, [sp, #4]
        bl      late_note
9:      pop     {r0, r1, r4-r6, pc}

@ (b121) A late abort, FSR r1, counted at the record r3 (an offset in D2,
@ r12). Any mode. Corrupts r0-r6.
late_note:
        push    {lr}
        add     r3, r12, r3
        str     r1, [r3, #(D2_LAFSR - D2_LAN)]
        RDCNT   r1, r2
        str     r1, [r3, #(D2_LALO - D2_LAN)]
        str     r2, [r3, #(D2_LAHI - D2_LAN)]
        ldr     r1, [r3]
        add     r1, r1, #1
        str     r1, [r3]
        add     r0, r12, #D2_LAST
        add     r1, r3, #(D2_LAWHO - D2_LAN)
        bl      who_copy
        pop     {pc}

@ (b121) A late abort has stopped the running thread (r3 = TCB, r12 = D2).
@ It's most likely from an earlier access: the thread's own, or that of the
@ one before it. Corrupts r0-r2, r4-r6; keeps the rest.
late_thr:
        push    {r3, lr}
        ldr     r0, [r3, #T_FSR]
        str     r0, [r12, #D2_LTFSR]
        ldr     r0, [r3, #T_SLICES]
        str     r0, [r12, #D2_LTSL]
        RDCNT   r1, r2
        str     r1, [r12, #D2_LTLO]
        str     r2, [r12, #D2_LTHI]
        ldr     r0, [r12, #D2_LTN]
        add     r0, r0, #1
        str     r0, [r12, #D2_LTN]
        add     r0, r12, #D2_LAST
        add     r1, r12, #D2_LTWHO
        bl      who_copy
        add     r0, r12, #D2_PREV
        add     r1, r12, #D2_LTPREV
        bl      who_copy
        pop     {r3, pc}

@ (b121) Thread r0 is to run on this core (r12 = D2), and isn't the one that
@ ran last: note who it is. Corrupts r1-r6.
who_set:
        push    {r0, lr}
        add     r0, r12, #D2_LAST
        add     r1, r12, #D2_PREV
        bl      who_copy
        ldr     r0, [sp]
        ldr     r2, [r0, #T_TASK]
        cmp     r2, #0
        ldrne   r2, [r2, #TK_WIMP]
        str     r0, [r12, #D2_LAST]
        str     r2, [r12, #D2_LAST+4]
        add     r1, r0, #T_NAME
        ldmia   r1, {r3-r6}
        add     r1, r12, #D2_LAST+8
        stmia   r1, {r3-r6}
        pop     {r0, pc}

@ A WHO from r0 to r1. Corrupts r0-r6.
who_copy:
        ldmia   r0, {r0, r2-r6}
        stmia   r1, {r0, r2-r6}
        bx      lr

@ r0 = TCB (state 1). Install it and drop to user mode.
run:    LATEABT D2_LAN                           @ (b121) not for this thread to take
        ldr     r1, [r12, #D2_LAST]       @ another thread than the last one
        cmp     r1, r0                    @ here (or a new one at its address)?
        bne     1f
        ldr     r1, [r0, #T_SLICES]
        cmp     r1, #0
        bne     2f
1:      bl      who_set
2:      str     r0, [r12, #D2_CUR]
        .ifdef  DOORBELL_WFI
        mov     r1, #0                    @ (A9) back to WFE when next idle
        str     r1, [r12, #D2_EMPTY]
        .endif
        mov     r1, #1
        str     r1, [r12, #D2_STATE]
        ldr     r1, [r12, #D2_RUNS]
        add     r1, r1, #1
        str     r1, [r12, #D2_RUNS]
        ldr     r1, [r12, #D2_CORE]
        ldr     r2, [r0, #T_LAST]
        cmp     r2, r1
        beq     2f
        cmn     r2, #1
        ldrne   r3, [r0, #T_MIGR]
        addne   r3, r3, #1
        strne   r3, [r0, #T_MIGR]
        str     r1, [r0, #T_LAST]
2:      mov     r3, #1
        ldr     r2, [r0, #T_CORES]
        orr     r2, r2, r3, lsl r1
        str     r2, [r0, #T_CORES]
        ldr     r2, [r0, #T_SLICES]
        add     r2, r2, #1
        str     r2, [r0, #T_SLICES]
        ldr     r1, [r0, #T_TTB]
        ldr     r2, [r12, #D2_CURTTB]
        ldr     r3, [r10, #SC_GEN]
        ldr     r5, [r12, #D2_GEN]
        cmp     r3, r5
        cmpeq   r1, r2
        beq     3f
        str     r3, [r12, #D2_GEN]
        mov     r4, r0
        bl      setttb
        mov     r0, r4
        str     r1, [r12, #D2_CURTTB]
3:      ldr     r1, [r12, #D2_TTBDROP]    @ (b124) asked to leave a table: this
        cmp     r1, #0                    @ thread's is another (else it stayed
        movne   r1, #0                    @ set, and every tick went the long way)
        strne   r1, [r12, #D2_TTBDROP]
        ldr     r1, [r0, #T_TP]
        mcr     p15, 0, r1, c13, c0, 3    @ TPIDRURO: the thread pointer
        ldr     r1, [r0, #T_TPRW]
        mcr     p15, 0, r1, c13, c0, 2    @ TPIDRURW: as the thread left it
        ldr     r1, [r12, #D2_SLICE]
        TMRVAL     r1    @ CNTP_TVAL = slice
        mov     r1, #1
        TMRCTL     r1    @ timer on
        isb
        RDCNT    r1, r2       @ when it started (for its time)
        str     r1, [r12, #D2_RUNSTLO]
        str     r2, [r12, #D2_RUNSTHI]
        ldr     r3, [r0, #T_PUSHT]        @ (b74) queued while a worker was
        tst     r3, #1                    @ idle: how long until it ran
        beq     .Lqw9
        bic     r3, r3, #1
        sub     r3, r1, r3
        mov     r4, #0
        str     r4, [r0, #T_PUSHT]
        ldr     r2, [r12, #D2_CORE]
        add     r2, r10, r2, lsl #4
        add     r2, r2, #SC_QW
        ldr     r4, [r2, #0]
        add     r4, r4, #1
        str     r4, [r2, #0]
        ldr     r4, [r2, #4]
        ldr     r5, [r2, #8]
        adds    r4, r4, r3
        adc     r5, r5, #0
        str     r4, [r2, #4]
        str     r5, [r2, #8]
        ldr     r4, [r2, #12]
        cmp     r3, r4
        strhi   r3, [r2, #12]
.Lqw9:
        add     r11, r0, #T_CTX
        add     r1, r11, #80
        vldmia  r1!, {d0-d15}
        vldmia  r1, {d16-d31}
        ldr     r1, [r11, #68]
        vmsr    fpscr, r1
        ldr     r1, [r11, #64]
        msr     spsr_cxsf, r1
        add     r1, r11, #52
        ldmia   r1, {r13, r14}^
        nop
        ldr     r1, [r11, #60]
        stmfd   sp!, {r1}                 @ pc
        ldr     r1, [r11, #48]
        stmfd   sp!, {r1}                 @ r12
        ldr     r1, [r11, #44]
        stmfd   sp!, {r1}                 @ r11
        ldmia   r11, {r0-r10}
        ldmfd   sp!, {r11, r12, pc}^

@ r1 = TTBR0 for application space (0 = the OS's own table). Corrupts r2.
setttb: cmp     r1, #0
        bne     1f
        ldr     r2, [r12, #D2_OSTTBR]     @ (b124) TTBR0 first: with N = 0 it
        mcr     p15, 0, r2, c2, c0, 0     @ covers everything, and the private
        isb                               @ table is only 2K
        mov     r2, #0
        mcr     p15, 0, r2, c2, c0, 2
        b       2f
1:      ldr     r2, [r12, #D2_OSTTBR]
        mcr     p15, 0, r2, c2, c0, 1     @ TTBR1 = the OS's table
        isb
        mov     r2, #3
        mcr     p15, 0, r2, c2, c0, 2     @ TTBCR.N = 3: TTBR0 covers 0-512 MB
        isb
        mcr     p15, 0, r1, c2, c0, 0
2:      isb
        mov     r2, #0
        mcr     p15, 0, r2, c8, c7, 0
        mcr     p15, 0, r2, c7, c5, 0
        mcr     p15, 0, r2, c7, c5, 6
        dsb
        isb
        bx      lr

@ The run queue, with hot-core preference: take the first thread that last
@ ran here, has never run, whose own core is busy, or that has been passed
@ over 4 times. Threads of a held task stay where they are. r12 = D2,
@ r10 = SC -> r0 = TCB (now running here) or 0. Keeps r4-r12.
pop:    push    {r4-r9, lr}
        ldr     r0, [r12, #D2_POPS]
        add     r0, r0, #1
        str     r0, [r12, #D2_POPS]
        bl      sc_lock
        ldr     r5, [r12, #D2_CORE]
        add     r1, r10, r5               @ (b118) this core chooses now
        mov     r0, #0
        strb    r0, [r1, #SC_PREB]
        ldr     r0, [r10, #SC_HOLD]
        cmp     r0, #0
        bne     9f
        ldr     r0, [r10, #SC_CAPMODE]    @ (b103) under the lock: no thread
        cmp     r0, #0                    @ starts while the clock may be
        beq     92f
        ldr     r0, [r10, #SC_CAPPED]     @ above the cap
        cmp     r0, #0
        beq     9f
92:
        ldr     r2, [r10, #SC_HEAD]
        ldr     r3, [r10, #SC_TAIL]
        ldr     r6, [r10, #SC_MASK]
        add     r4, r10, #SC_Q
        mov     lr, #0x80000000           @ (b117) the highest priority queued
        mov     r7, r2                    @ (of a task not held): only those
        ldr     r8, [r10, #SC_PRIOS]      @ (b118: none has one: any thread)
        cmp     r8, #0
        beq     74f
70:     cmp     r7, r3                    @ are taken, unless passed over 16
        beq     74f                       @ times, or none of them suits this
        ldr     r8, [r4, r7, lsl #2]      @ core (then any, as before)
        ldr     r9, [r8, #T_TASK]
        ldr     r9, [r9, #TK_HOLD]
        cmp     r9, #0
        bne     72f
        ldr     r9, [r8, #T_PRIO]
        cmp     r9, lr
        movgt   lr, r9
72:     add     r7, r7, #1
        and     r7, r7, r6
        b       70b
74:     mvn     r0, #0                    @ first thread that last ran here
        mvn     r1, #0                    @ first whose own core is busy
        mov     r7, r2
1:      cmp     r7, r3
        beq     4f
        ldr     r8, [r4, r7, lsl #2]
        ldr     r9, [r8, #T_TASK]
        ldr     r9, [r9, #TK_HOLD]
        cmp     r9, #0
        bne     5f                        @ its task is held
        ldr     r9, [r8, #T_PRIO]         @ (b117) below the highest: only if
        cmp     r9, lr                    @ passed over 16 times
        bge     73f
        ldr     r9, [r8, #T_SKIP]
        cmp     r9, #16
        blt     5f
        b       61f
73:     ldr     r9, [r8, #T_SKIP]         @ passed over 4 times: its turn
        cmp     r9, #4
        bge     61f
        ldr     r9, [r8, #T_LAST]
        cmp     r9, r5
        beq     51f
        cmn     r9, #1
        beq     51f                       @ never run: anywhere
        cmn     r1, #1
        bne     5f
        add     r9, r10, r9, lsl #2
        ldr     r9, [r9, #SC_BUSY]
        cmp     r9, #0
        bne     52f
        ldr     r9, [r8, #T_LAST]         @ (0.35) its own core stopped with a
        sub     r9, r9, #1                @ fault: then any core may take it
        add     r9, r10, r9, lsl #D2_SHIFT @ (D2 = SC + SC_SIZE + (core-1) * D2_SIZE)
        add     r9, r9, #SC_SIZE
        ldr     r9, [r9, #D2_FAULT]
        cmp     r9, #0
        beq     5f
52:     mov     r1, r7
        b       5f
51:     mov     r0, r7                    @ prefer this: warm caches
        b       4f
5:      add     r7, r7, #1
        and     r7, r7, r6
        b       1b
4:      cmn     r0, #1
        movne   r7, r0
        bne     62f
        cmn     r1, #1
        bne     75f
        cmp     lr, #0x80000000           @ (b117) nothing at the top priority
        movne   lr, #0x80000000           @ for this core: any priority then
        bne     74b
        b       9f                        @ nothing for this core
75:
        mov     r7, r1
62:     mov     r1, r2                    @ age the ones passed over
63:     cmp     r1, r7
        beq     61f
        ldr     r8, [r4, r1, lsl #2]
        ldr     r9, [r8, #T_SKIP]
        add     r9, r9, #1
        str     r9, [r8, #T_SKIP]
        add     r1, r1, #1
        and     r1, r1, r6
        b       63b
61:     ldr     r0, [r4, r7, lsl #2]
        mov     r9, #0
        str     r9, [r0, #T_SKIP]
2:      add     r8, r7, #1                @ close the gap
        and     r8, r8, r6
        cmp     r8, r3
        beq     3f
        ldr     r9, [r4, r8, lsl #2]
        str     r9, [r4, r7, lsl #2]
        mov     r7, r8
        b       2b
3:      str     r7, [r10, #SC_TAIL]
        cmp     r2, r7                    @ more left: the others look again
        ldrne   r9, [r10, #SC_REL]        @ (one whose own core is now busy is
        addne   r9, r9, #1                @ theirs to take)
        strne   r9, [r10, #SC_REL]
        mov     r9, #1
        str     r9, [r0, #T_STATE]
        add     r8, r10, r5, lsl #2
        str     r9, [r8, #SC_BUSY]
        str     r0, [r8, #SC_CUR]
        b       8f
9:      add     r8, r10, r5, lsl #2
        mov     r9, #0
        str     r9, [r8, #SC_BUSY]
        mov     r0, #0
8:      mov     r4, r0
        bl      sc_unlock
        cmp     r4, #0
        beq     1f
        ldr     r1, [r10, #SC_HEAD]
        ldr     r2, [r10, #SC_TAIL]
        cmp     r1, r2
        sevne
1:      mov     r0, r4
        pop     {r4-r9, pc}
