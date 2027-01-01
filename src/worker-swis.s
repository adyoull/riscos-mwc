@ MWC, worker-swis.s: the worker cores: SWIs done there, and sending the rest to core 0.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ A thread that returns ends here.
wk_exit:
        svc     #(SWIBASE + 0x20000 + 2)  @ XMWC_ThreadExit (r0 = its result)

@ Unlock, mark this core free, wake the others, and look for work.
rel_idle:
        ldr     r1, [r12, #D2_CORE]
        add     r1, r10, r1, lsl #2
        mov     r0, #0
        str     r0, [r1, #SC_BUSY]
        bl      sc_unlock
        ldr     r1, [r10, #SC_HEAD]       @ wake the others only if there's work
        ldr     r2, [r10, #SC_TAIL]
        cmp     r1, r2
        sevne
        b       sched_idle

@ Save the thread from a frame on this mode's stack (r0-r12, pc) into CUR's
@ TCB, and drop the frame. Keeps r7, r12; corrupts r0-r6, r8-r11.
savectx:
        mov     r10, lr
        ldr     r3, [r12, #D2_CUR]
        add     r11, r3, #T_CTX
        ldmia   sp!, {r0-r6}
        stmia   r11!, {r0-r6}
        ldmia   sp!, {r0-r5}
        stmia   r11!, {r0-r5}
        ldmia   sp!, {r2}
        stmia   r11, {r13, r14}^
        nop
        ldr     r3, [r12, #D2_CUR]
        add     r11, r3, #T_CTX
        str     r2, [r11, #60]
        mrs     r0, spsr
        str     r0, [r11, #64]
        vmrs    r0, fpscr
        str     r0, [r11, #68]
        mrc     p15, 0, r0, c13, c0, 2    @ TPIDRURW
        str     r0, [r3, #T_TPRW]
        add     r0, r11, #80
        vstmia  r0!, {d0-d15}
        vstmia  r0, {d16-d31}
        bl      acct
        bx      r10

@ Add the time CUR has run since it started here to it and to this core's
@ busy time (r12 = D2). Corrupts r0-r3.
acct:   ldr     r3, [r12, #D2_CUR]
        cmp     r3, #0
        bxeq    lr
        push    {r3-r5, lr}
        LATEABT D2_LLN                    @ (b121) this thread's, most likely
        pop     {r3-r5, lr}
        push    {r4, r5}
        ldr     r4, [r12, #D2_RUNSTLO]
        ldr     r5, [r12, #D2_RUNSTHI]
        orrs    r2, r4, r5
        beq     9f
        RDCNT    r0, r1
        subs    r0, r0, r4
        sbc     r1, r1, r5
        ldr     r4, [r3, #T_TIMELO]
        ldr     r5, [r3, #T_TIMEHI]
        adds    r4, r4, r0
        adc     r5, r5, r1
        str     r4, [r3, #T_TIMELO]
        str     r5, [r3, #T_TIMEHI]
        ldr     r2, [r12, #D2_CORE]       @ and on this core
        sub     r2, r2, #1
        cmp     r2, #4
        bhs     1f
        add     r2, r3, r2, lsl #3
        ldr     r4, [r2, #T_CTIME]
        ldr     r5, [r2, #T_CTIME+4]
        adds    r4, r4, r0
        adc     r5, r5, r1
        str     r4, [r2, #T_CTIME]
        str     r5, [r2, #T_CTIME+4]
1:
        ldr     r4, [r12, #D2_BUSYLO]
        ldr     r5, [r12, #D2_BUSYHI]
        adds    r4, r4, r0
        adc     r5, r5, r1
        str     r4, [r12, #D2_BUSYLO]
        str     r5, [r12, #D2_BUSYHI]
        mov     r4, #0
        str     r4, [r12, #D2_RUNSTLO]
        str     r4, [r12, #D2_RUNSTHI]
9:      pop     {r4, r5}
        bx      lr

        .balign 32
wk_vtab:
        b       v_reset
        b       v_und
        b       v_svc
        b       v_pabt
        b       v_dabt
        b       v_resv
        b       v_irq
        b       v_fiq

@ SVC from a thread. MWC's ThreadExit, FutexWait, FutexWake and Yield are
@ done here; any other SWI goes to core 0 (the thread waits off the core).
v_svc:  cpsid   af                        @ (0.45) no SError or FIQ in MWC's code
        push    {r0-r12, lr}
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r10, [r12, #D2_SCHED]
        mrs     r9, spsr
        tst     r9, #0x20
        bne     svc_thumb
        ldr     r11, [lr, #-4]
        bic     r11, r11, #0xff000000
        bic     r11, r11, #0x20000
        cmp     r11, #0x71                @ OS_CallASWIR12: the SWI is in its r12
        ldreq   r11, [sp, #48]
        beq     1f
        cmp     r11, #0x6F                @ OS_CallASWI: the SWI is in its r10
        ldreq   r11, [sp, #40]
1:      bic     r11, r11, #0xff000000
        bic     r11, r11, #0x20000
        cmp     r11, #0x6E                @ (0.38) OS_SynchroniseCodeAreas: done
        beq     f_sync                    @ here, for this core's caches
        cmp     r11, #0x42                @ (b107) OS_ReadMonotonicTime: the
        bne     .Lnomono                  @ kernel's own word, read here
        ldr     r9, [r12, #D2_MONO]       @ (forwarded as before if the
        cmp     r9, #0                    @ kernel didn't give its address)
        bne     f_mono
.Lnomono:
        sub     r9, r11, #0x40000         @ (0.47) Wimp_Poll and Wimp_PollIdle
        cmp     r9, #0xC7                 @ from a worker: refused. Served in a
        cmpne   r9, #0xE1                 @ callback they'd switch tasks there
        beq     f_nopoll                  @ and stall the program
        cmp     r11, #0x11                @ (b119) OS_Exit, OS_ExitAndDie and
        cmpne   r11, #0x50                @ OS_LeaveOS: on core 0 they'd end
        cmpne   r11, #0x7C                @ whichever program it is running
        beq     f_noexit
        ldr     r9, [r12, #D2_SWIBASE]
        sub     r9, r11, r9
        cmp     r9, #64
        bhs     fwd
        mrs     r8, spsr                  @ (0.38) MWC's own SWIs done here
        bic     r3, r8, #0x10000000       @ return V clear unless an error
        msr     spsr_cxsf, r3             @ (a woken FutexWait included). (b124)
                                          @ r8 = the PSR as it was, for a SWI
                                          @ that's to be done again (r3 is in
                                          @ the frame)
        cmp     r9, #2
        beq     t_exit
        cmp     r9, #3
        beq     f_wait
        cmp     r9, #4
        beq     f_wake
        cmp     r9, #5
        beq     f_yield
        cmp     r9, #20
        beq     f_cache
        cmp     r9, #21
        beq     f_c0only
        cmp     r9, #25
        beq     f_curcore
        cmp     r9, #14                   @ (b61) MWC_ReadCounter
        beq     f_counter
        cmp     r9, #27
        beq     f_rctx
        b       fwd

@ (0.38) OS_SynchroniseCodeAreas from a worker thread (a JIT), done on this
@ core instead of core 0, whose caches aren't the ones that hold the new
@ code. V clear, registers kept.
@ (0.39) r0 bit 0 set, r1-r2 (inclusive), up to 1 MB: by address only
@ (DCCMVAU, ICIMVAU, BPIMVA, broadcast), so no core loses the rest of its
@ instruction cache or predictor. A bigger range, or one with a page USR
@ can't read: cleaned by address as far as it can be, then the whole
@ form's ICIALLUIS. r0 bit 0 clear: this core's L1 data cache cleaned by
@ set/way, then ICIALLUIS and BPIALLIS (every core). Counted for *MWCInfo.
@ (b124) By address it stops at a page boundary when an interrupt waits, as
@ MWC_CacheOp does: it used to run to the end with interrupts off, however
@ big the range, so this core answered no doorbell (MWC_CacheOp 4 gave up on
@ it after 5 ms). And the whole form also goes to core 0, which has every
@ core clean its L1 (serve_body): the code may have been written on another
@ core, by another thread or before this one moved, and set/way operations
@ reach only this core's.
f_sync: ldmia   sp, {r0-r2}
        mrs     r8, spsr
        ldr     r11, [r12, #D2_CUR]
        tst     r0, #1
        beq     1f
        add     r2, r2, #1                @ (cacheop's end is exclusive)
        sub     r3, r2, r1
        cmp     r3, #0x100000
        movls   r0, #3                    @ code sync by address
        movhi   r0, #1                    @ too big: clean by address (PoC),
        movls   r4, #4                    @ then the whole form's ICIALLUIS
        movhi   r4, #5                    @ r4 = the tag (T_COP)
        mov     r5, r1
        bl      cres_get
        mov     r3, #1                    @ stop for interrupts
        bl      cacheop
        cmp     r0, #1
        ldreq   r2, [sp, #8]
        addeq   r2, r2, #1
        beq     cres_stop
        mov     r3, #0
        str     r3, [r11, #T_COP]
        cmp     r0, #0
        bne     8f
        cmp     r4, #5
        beq     81f
        ldr     r0, [r10, #SC_SYNCR]
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCR]
        dsb     ish
        isb
        b       9f
81:     ldr     r0, [r10, #SC_SYNCX]
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCX]
        b       3f
8:      bl      stale_try                 @ a page not in this table yet: again
        ldr     r0, [r10, #SC_SYNCX]      @ (else the whole form)
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCX]
        b       21f
1:      ldr     r0, [r10, #SC_SYNCW]
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCW]
21:     bl      l1_clean                  @ this core's L1 (review: whatever the
        movw    r11, #0x6E                @ others say), then (b124) every
                                          @ core's, through core 0
        b       fwd
3:      dsb
        mov     r0, #0
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
9:      mrs     r9, spsr
        bic     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ MWC_CurrentCore on a worker (level 9): r0 this core (1-3), r1 the thread.
f_curcore:
        ldr     r0, [r12, #D2_CORE]
        ldr     r1, [r12, #D2_CUR]
        stmia   sp, {r0, r1}
        mrs     r9, spsr
        bic     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ (b107) OS_ReadMonotonicTime on a worker: the kernel's MetroGnome (r9 =
@ its address), which is all the kernel's own SWI returns. Core 0's timer
@ interrupt adds to it, so a worker never sees a later time than core 0.
f_mono: ldr     r0, [r9]
        str     r0, [sp]
        ldr     r0, [r12, #D2_MONON]
        add     r0, r0, #1
        str     r0, [r12, #D2_MONON]
        mrs     r9, spsr
        bic     r9, r9, #0x10000000       @ V clear
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ (b61) MWC_ReadCounter on a worker: r0, r1 the counter, r2 its rate.
f_counter:
        RDCNT   r0, r1
        ldr     r2, [r12, #D2_FREQ]
        stmia   sp, {r0-r2}
        ldmfd   sp!, {r0-r12, pc}^

@ MWC_Core0Wait from a worker thread: an error (it would hold core 0).
f_nopoll:                                 @ (0.47)
        adrl    r0, e_nopoll
        b       1f
f_c0only:
        adrl    r0, e_c0only
        b       1f
@ (b119) OS_Exit and its like from a worker thread: an error for the X form;
@ without the X the caller expects no return, so the thread ends (as the
@ Linux build has done since 1.18). lr is still the SVC's.
f_noexit:
        ldr     r9, [lr, #-4]
        bic     r8, r9, #0xff000000
        bic     r8, r8, #0x20000
        mov     r0, #0
        cmp     r8, #0x71                 @ through OS_CallASWIR12 or OS_CallASWI:
        ldreq   r0, [sp, #48]             @ either's X will do
        cmp     r8, #0x6F
        ldreq   r0, [sp, #40]
        orr     r9, r9, r0
        tst     r9, #0x20000
        moveq   r0, #0                    @ its result
        streq   r0, [sp]
        beq     t_exit
        adrl    r0, e_noexit
1:
        str     r0, [sp]
        mrs     r9, spsr
        orr     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ MWC_CacheOp on a worker: done here, without core 0. It stops at a page
@ boundary when an interrupt is waiting (the timer, or core 0 parking the
@ workers), and returns to the SWI instruction with r1 moved on, so the
@ interrupt is taken in USR mode as usual and the SWI then carries on.
f_cache:
        ldr     r11, [r12, #D2_CUR]
        ldmia   sp, {r0-r2}
        mov     r5, r1
        add     r4, r0, #1
        bl      cres_get                  @ stopped part way through this range?
        .ifdef  PLAT_A9
@ (b65) and the outer cache: before the L1 for an invalidate (so the L1
@ can't refill from stale L2 lines after), after it for a clean. (b118) In
@ pieces of up to 64 KB, each done in both caches before the next: the L2's
@ part of the whole range used to be done again after every interruption,
@ so a large range hardly got on. r4-r5 = this piece.
        cmp     r0, #3
        bhs     6f                        @ (sync, or a bad op: cacheop says)
        cmp     r2, r1
        bls     6f
        sub     r3, r2, r1
        cmp     r3, #0x10000000           @ over 256 MB: cacheop refuses it
        bhi     6f
4:      mov     r4, r1
        sub     r3, r2, r1
        cmp     r3, #0x10000
        movls   r5, r2
        addhi   r5, r1, #0x10000
        lsrhi   r5, r5, #12
        lslhi   r5, r5, #12
        cmp     r0, #2
        moveq   r2, r5
        bleq    a9_l2op                   @ (keeps every register)
        mov     r2, r5
        mov     r3, #1
        bl      cacheop
        cmp     r0, #1
        bhi     5f                        @ an error
        ldr     r3, [sp]
        cmp     r3, #2
        beq     41f
        push    {r0, r1}                  @ a clean: the L2 for what's done
        cmp     r0, #1
        moveq   r2, r1                    @ stopped: up to here
        movne   r2, r5
        mov     r1, r4
        mov     r0, r3
        bl      a9_l2op
        pop     {r0, r1}
41:     cmp     r0, #1
        beq     5f                        @ stopped at r1
        ldr     r2, [sp, #8]
        cmp     r5, r2
        bhs     5f                        @ all done (r0 = 0)
        mov     r1, r5
        mrc     p15, 0, r3, c12, c1, 0    @ ISR: an interrupt waiting?
        tst     r3, #0x80
        movne   r0, #1
        bne     5f
        ldr     r0, [sp]
        b       4b
6:
        .endif
        mov     r3, #1
        bl      cacheop
5:
        cmp     r0, #1
        ldreq   r4, [sp]                  @ (its tag again: r4 and r5 were a
        addeq   r4, r4, #1                @ piece of the range)
        ldreq   r5, [sp, #4]
        ldreq   r2, [sp, #8]
        beq     cres_stop
        mov     r3, #0
        str     r3, [r11, #T_COP]
        cmp     r0, #0
        beq     2f                        @ done (V is clear already)
        mov     r4, r0
        adrl    r3, e_cachemem            @ (b124) can't be read: or is this
        cmp     r0, r3                    @ table behind the slot? Asked once
        bleq    stale_try
        str     r4, [sp]                  @ an error: r0 and V set
        mrs     r9, spsr
        orr     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
2:      ldmfd   sp!, {r0-r12, pc}^

@ (b124) A cache operation (r4 = its tag, r5 = the range's start, r2 = its end,
@ exclusive) that this thread (r11) stopped part way, at this SWI? Then r1
@ moves on to where it stopped. Corrupts r3.
cres_get:
        ldr     r3, [r11, #T_COP]
        cmp     r3, r4
        ldreq   r3, [r11, #T_CSTA]
        cmpeq   r3, r5
        ldreq   r3, [r11, #T_CEND]
        cmpeq   r3, r2
        bxne    lr
        ldr     r3, [sp, #52]             @ the SWI's return address
        push    {r4}
        ldr     r4, [r11, #T_CPC]
        cmp     r3, r4
        pop     {r4}
        bxne    lr
        ldr     r3, [r11, #T_CRES]
        cmp     r3, r1
        bxls    lr
        cmp     r3, r2
        movlo   r1, r3
        bx      lr

@ (b124) Stopped at r1 for an interrupt: note where (r4, r5, r2 as cres_get),
@ and back to the SWI instruction with the thread's registers and flags as
@ they were (V too: v_svc cleared it, and a conditional SWI wasn't done
@ again). r8 = its PSR.
cres_stop:
        dsb                               @ (it may go on on another core)
        str     r4, [r11, #T_COP]
        str     r5, [r11, #T_CSTA]
        str     r2, [r11, #T_CEND]
        str     r1, [r11, #T_CRES]
        ldr     r2, [sp, #52]
        str     r2, [r11, #T_CPC]
        sub     r2, r2, #4                @ (the SWI again)
        str     r2, [sp, #52]
        msr     spsr_cxsf, r8
        ldmfd   sp!, {r0-r12, pc}^

@ (b124) A SWI done here (its frame at sp, r8 = the thread's PSR, the lock not
@ held) can't read address r1 in its slot. That may only mean the slot has
@ grown since the private table was made, as for tfchk: the first time at an
@ address, core 0 is asked for a new table and the SWI is done again. Comes
@ back, r1 and r4-r12 kept, if it isn't that.
stale_try:
        cmp     r1, #0x20000000
        bxhs    lr
        ldr     r3, [r12, #D2_CUR]
        ldr     r0, [r3, #T_RTRY]
        cmp     r0, r1                    @ asked already: an error, then. And
        moveq   r0, #0                    @ (review) forgotten, or tfchk would
        streq   r0, [r3, #T_RTRY]         @ take a fault there for a real one
        bxeq    lr                        @ after the slot has grown
        ldr     r0, [r3, #T_TASK]
        cmp     r0, #0
        bxeq    lr
        str     r1, [r3, #T_RTRY]
        mvn     r0, #0
        str     r0, [r3, #T_SWI]          @ -1: refresh only, then retry
        ldr     r0, [sp, #52]
        sub     r0, r0, #4                @ (the SWI again)
        str     r0, [sp, #52]
        msr     spsr_cxsf, r8
        mov     r0, #0
        TMRCTL  r0
        bl      savectx
        b       fwdq

@ Cache maintenance by address, to the point of coherency, on this core:
@ broadcast to every core (RISC OS maps memory Shareable on a multicore
@ chip, and every worker has SMPEN set). r0 = 0 clean and invalidate,
@ 1 clean, 2 invalidate; r1 start, r2 end (exclusive); r3 = 1 to stop at a
@ page boundary when an interrupt is waiting (a worker). Each page is
@ checked first (ATS1CUR, or ATS1CUW for 2): USR must be able to read it
@ (write it, for 2), so a bad range gives an error, not an abort. Partial
@ lines at the ends of an invalidate are cleaned too. -> r0 = 0 done, 1
@ stopped (r1 = where to go on), or an error. Corrupts r1-r3.
cacheop:
        push    {r4-r11, lr}
        mov     r8, r3
        cmp     r0, #3
        bhi     8f
        cmp     r2, r1
        bls     7f
        sub     r3, r2, r1
        cmp     r3, #0x10000000           @ 256 MB at most
        bhi     8f
        mrc     p15, 0, r3, c0, c0, 1     @ CTR: DminLine
        ubfx    r3, r3, #16, #4
        mov     r6, #4
        lsl     r6, r6, r3                @ r6 = bytes a line
        cmp     r0, #3                    @ (0.39) sync: the smaller of the
        bne     10f                       @ data and instruction lines
        mrc     p15, 0, r3, c0, c0, 1
        and     r3, r3, #15
        mov     r5, #4
        lsl     r5, r5, r3
        cmp     r5, r6
        movlo   r6, r5
10:     sub     r5, r6, #1
        mov     r4, r1
        mov     r9, #0                    @ (no page done yet)
        mrs     r7, cpsr
1:      cmp     r4, r2
        bhs     6f
        cmp     r8, #0
        cmpne   r9, #0
        beq     2f
        mrc     p15, 0, r11, c12, c1, 0   @ ISR: an IRQ waiting?
        tst     r11, #0x80
        beq     2f
        dsb                               @ (b124) what's done, before the L2's part
        mov     r1, r4
        mov     r0, #1
        b       9f
2:      cpsid   i                         @ (PAR is this core's: no IRQ between)
        cmp     r0, #2
        mcrne   p15, 0, r4, c7, c8, 2     @ ATS1CUR
        mcreq   p15, 0, r4, c7, c8, 3     @ ATS1CUW
        isb
        mrc     p15, 0, r11, c7, c4, 0    @ PAR
        msr     cpsr_c, r7
        tst     r11, #1
        bne     5f
        bic     r3, r4, #0xFF0
        bic     r3, r3, #0xF
        add     r3, r3, #0x1000           @ r3 = the end of this page,
        cmp     r3, r2
        movhi   r3, r2                    @ or of the range
        bic     r10, r4, r5               @ r10 = the first line
        dsb     ish                       @ (b99) 764369: stores before the
        cmp     r0, #3                    @ maintenance by address
        beq     22f
        cmp     r0, #1
        bhi     3f
        beq     21f
co_first:                                 @ (b124) an abort from here to co_last:
20:     mcr     p15, 0, r10, c7, c14, 1   @ DCCIMVAC       (co_bad)
        add     r10, r10, r6
        cmp     r10, r3
        blo     20b
        b       4f
21:     mcr     p15, 0, r10, c7, c10, 1   @ DCCMVAC
        add     r10, r10, r6
        cmp     r10, r3
        blo     21b
        b       4f
22:     mov     r11, r10                  @ (0.39) code: clean to the point
23:     mcr     p15, 0, r10, c7, c11, 1   @ of unification (DCCMVAU), then
        add     r10, r10, r6              @ invalidate the instruction cache
        cmp     r10, r3                   @ and branch predictor by address
        blo     23b                       @ (ICIMVAU, BPIMVA): all broadcast
        dsb     ish                       @ to every core, and nothing else
24:     mcr     p15, 0, r11, c7, c5, 1    @ in their caches is thrown away
        mcr     p15, 0, r11, c7, c5, 7
        add     r11, r11, r6
        cmp     r11, r3
        blo     24b
        b       4f
3:      tst     r4, r5                    @ invalidate: a partial first line
        mcrne   p15, 0, r10, c7, c14, 1   @ is cleaned and invalidated
        addne   r10, r10, r6
        bic     r11, r3, r5               @ r11 = the last line's start
        b       31f
30:     mcr     p15, 0, r10, c7, c6, 1    @ DCIMVAC
        add     r10, r10, r6
31:     cmp     r10, r11
        blo     30b
        tst     r3, r5                    @ a partial last line
        beq     4f
        cmp     r11, r10
        mcrhs   p15, 0, r11, c7, c14, 1
co_last:
4:      mov     r4, r3
        mov     r9, #1
        b       1b
co_bad: msr     cpsr_c, r7                @ (b124) from v_dabt: the page went
                                          @ after it was checked (core 0 gave up
                                          @ a dynamic area)
5:      adr     r0, e_cachemem
        mov     r1, r4                    @ (b124) where
        b       9f
6:      dsb
7:      mov     r0, #0
        b       9f
8:      adr     r0, e_cachebad
9:      pop     {r4-r11, pc}
e_cachebad:
        .word   ERRBASE + 20
        .asciz  "MWC: bad cache operation or range"
        .balign 4
e_cachemem:
        .word   ERRBASE + 21
        .asciz  "MWC: that memory can't be read (or written) by this program"
        .balign 4
e_c0only:
        .word   ERRBASE + 22
        .asciz  "MWC: this SWI is only for core 0"
        .balign 4
e_nopoll:                                 @ (0.47: in the worker image)
        .word   ERRBASE + 27
        .asciz  "MWC: Wimp_Poll can't be called from a worker thread (poll from a core-0 thread)"
        .balign 4
e_noexit:                                 @ (b119) the number of e_fromaux
        .word   ERRBASE + 17
        .asciz  "MWC: a thread can't end its own task"
        .balign 4
wd_zero:                                  @ (0.45) stands in for the IRQ stack
        .space  96                        @ when there's no MW_IRQTOP
wd_zero_top:
e_rctx:                                   @ (0.45: in the worker image, which
        .word   ERRBASE + 26              @ is copied: not by the header's)
        .asciz  "MWC: bad context block for ResumeContext"
        .balign 4

svc_thumb:
        mov     r0, #6
        mov     r1, #0
        ldr     r2, [sp, #52]
        sub     r2, r2, #2
        str     r2, [sp, #52]
        b       tfault

t_exit: mov     r0, #0
        TMRCTL     r0    @ timer off
        bl      acct
        ldr     r3, [r12, #D2_CUR]
        ldr     r0, [sp, #0]
        str     r0, [r3, #T_RESULT]
        bl      sc_lock
        ldr     r0, [r12, #D2_CUR]
        mov     r1, #3
        bl      sc_reap
        b       rel_idle

@ Futex wait: sleep if the word at r0 still holds r1 (checked under the lock,
@ so a wake can't be lost). Returns 0 when woken, 1 if the value differed,
@ 3 if the address isn't readable.
f_wait: bl      sc_lock
        ldr     r3, [r12, #D2_CUR]
        ldr     r2, [r3, #T_FLAGS]
        tst     r2, #1
        bne     killself
        ldr     r2, [sp, #0]
        ldr     r1, [sp, #4]
fw_ld:  ldrt    r0, [r2]                  @ as the thread (an abort comes back at fw_bad)
        cmp     r0, r1
        bne     8f
        ldr     r0, [sp, #8]              @ deadline (CNTVCT; 0 = none)
        ldr     r1, [sp, #12]
        str     r0, [r3, #T_DLLO]
        str     r1, [r3, #T_DLHI]
        orrs    r4, r0, r1
        beq     5f
        RDCNT    r4, r5       @ already passed?
        subs    r6, r4, r0
        sbcs    r6, r5, r1
        bhs     7f
        ldr     r4, [r10, #SC_NDLLO]      @ the earliest deadline
        ldr     r5, [r10, #SC_NDLHI]
        orrs    r6, r4, r5
        beq     4f
        subs    r6, r0, r4
        sbcs    r6, r1, r5
        bhs     5f
4:      str     r0, [r10, #SC_NDLLO]
        str     r1, [r10, #SC_NDLHI]
        dsb                               @ (0.33) idle workers asleep without
        sev                               @ the timer's events: look again
5:      str     r2, [r3, #T_WADDR]
        mov     r0, #2
        str     r0, [r3, #T_STATE]
        ldr     r0, [r10, #SC_WAITHEAD]
        str     r0, [r3, #T_NEXT]
        str     r3, [r10, #SC_WAITHEAD]
        ldr     r0, [r10, #SC_WAITS]
        add     r0, r0, #1
        str     r0, [r10, #SC_WAITS]
        mov     r0, #0
        str     r0, [sp, #0]              @ returns 0 when woken
        TMRCTL     r0    @ timer off
        bl      savectx
        ldr     r10, [r12, #D2_SCHED]
        b       rel_idle
8:      ldr     r0, [r10, #SC_FWNE]       @ (0.37) counted, for *MWCInfo
        add     r0, r0, #1
        str     r0, [r10, #SC_FWNE]
        bl      sc_unlock
        mov     r0, #1
        str     r0, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^
fw_bad: bl      sc_unlock
        ldr     r1, [sp]                  @ (b124) or not in this table yet
        bl      stale_try
        ldr     r0, [r10, #SC_FWBAD]      @ (0.37)
        add     r0, r0, #1
        str     r0, [r10, #SC_FWBAD]
        mov     r0, #3
        str     r0, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^
7:      ldr     r0, [r10, #SC_FWPAST]     @ (0.37)
        add     r0, r0, #1
        str     r0, [r10, #SC_FWPAST]
        bl      sc_unlock                 @ the deadline has passed
        mov     r0, #4
        str     r0, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^
killself:                                 @ lock held, frame on the SVC stack
        mov     r0, #0
        TMRCTL     r0
        bl      acct
        add     sp, sp, #56
        ldr     r0, [r12, #D2_CUR]
        mov     r1, #4
        bl      sc_reap
        b       rel_idle

f_wake: bl      sc_lock
        ldr     r0, [sp, #0]
        ldr     r1, [r12, #D2_CUR]        @ (b124) this thread's task's
        ldr     r2, [r1, #T_TASK]
        ldr     r1, [sp, #4]
        bl      sc_wake
        mov     r4, r0
        bl      sc_unlock
        cmp     r4, #0
        sevne
        dmb                               @ (the caller's store to the word first)
        ldr     r2, [r10, #SC_C0WADDR]    @ core 0 waiting on this word?
        ldr     r0, [sp, #0]
        cmp     r2, r0
        bne     1f
        mov     r2, #1
        str     r2, [r10, #SC_C0WOKE]
        dsb
        ldr     r0, [r10, #SC_NODB]       @ (b93)
        cmp     r0, #0
        bne     1f
        ldr     r0, [r12, #D2_DBELL]      @ ring core 0
        mov     r1, #1
        DBRING
1:      str     r4, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^

@ (0.45, level 14) MWC_ResumeContext on a worker: r0 = a fault block (as
@ MWC_SetFaultEntry describes; read as the thread). The thread goes on with
@ its r0-r15, CPSR (flags, GE, IT and T only; USR mode), FPSCR and D0-D31.
@ A block it can't read: V set, error.
f_rctx: ldr     r6, [sp]
        tst     r6, #3
        bne     fr_err
        sub     sp, sp, #FB_SIZE          @ read it here first
        mov     r4, sp
        mov     r7, #(FB_SIZE / 4)
1:
fr_ld:  ldrt    r5, [r6], #4
        str     r5, [r4], #4
        subs    r7, r7, #1
        bne     1b
        ldr     r0, [sp, #80]             @ CPSR: USR mode, no A/I/F/E/J
        movw    r1, #0xFC20
        movt    r1, #0xFE0F
        and     r0, r0, r1
        orr     r0, r0, #0x10
        tst     r0, #0x20                 @ ARM: no IT bits, pc word-aligned
        biceq   r0, r0, #0x06000000
        biceq   r0, r0, #0xFC00
        ldreq   r1, [sp, #76]
        biceq   r1, r1, #3
        streq   r1, [sp, #76]
        str     r0, [sp, #80]
        ldr     r0, [sp, #84]             @ FPSCR: no Len/Stride, no traps
        movw    r1, #0x009F
        movt    r1, #0xFFC0
        and     r0, r0, r1
        str     r0, [sp, #84]
        mov     r0, #0
        TMRCTL     r0    @ timer off
        bl      acct
        ldr     r3, [r12, #D2_CUR]
        mrc     p15, 0, r0, c13, c0, 2    @ TPIDRURW: as it is
        str     r0, [r3, #T_TPRW]
        add     r4, sp, #16               @ r0-r15, CPSR, FPSCR
        add     r6, r3, #T_CTX
        mov     r7, #18
2:      ldr     r5, [r4], #4
        str     r5, [r6], #4
        subs    r7, r7, #1
        bne     2b
        add     r4, sp, #88               @ D0-D31
        add     r6, r3, #T_CTX+80
        mov     r7, #64
3:      ldr     r5, [r4], #4
        str     r5, [r6], #4
        subs    r7, r7, #1
        bne     3b
        add     sp, sp, #(FB_SIZE + 56)   @ the copy and the SWI's frame
        clrex
        ldr     r10, [r12, #D2_SCHED]
        b       requeue
fr_bad: add     sp, sp, #FB_SIZE
        mov     r1, r6                    @ (b124) or not in this table yet
        bl      stale_try
fr_err: adrl    r0, e_rctx
        str     r0, [sp]
        mrs     r9, spsr
        orr     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

f_yield:
        mov     r0, #0
        TMRCTL     r0
        bl      savectx
        ldr     r10, [r12, #D2_SCHED]
requeue:                                  @ (saved) back on the queue, or reaped if killed
        bl      sc_lock
        bl      sc_expire
        ldr     r0, [r12, #D2_CUR]
        ldr     r1, [r0, #T_FLAGS]
        tst     r1, #1
        beq     1f
        mov     r1, #4
        bl      sc_reap
        b       rel_idle
1:      mov     r1, #0
        str     r1, [r0, #T_STATE]
        bl      sc_pushq                  @ (this core chooses next: no doorbell)
        b       rel_idle

@ Any other SWI: core 0 runs it (X form) in the task's turn.
fwd:    orr     r11, r11, #0x20000
        ldr     r3, [r12, #D2_CUR]
        str     r11, [r3, #T_SWI]
        mov     r0, #0
        TMRCTL     r0
        bl      savectx
fwdq:   RDCNT    r0, r1       @ (0.16) when it was sent
        ldr     r2, [r12, #D2_CUR]
        str     r0, [r2, #T_FWDT]
        ldr     r10, [r12, #D2_SCHED]     @ (0.15: a fault for a refresh joins here)
        bl      sc_lock
        ldr     r0, [r12, #D2_CUR]
        ldr     r1, [r0, #T_FLAGS]
        tst     r1, #1
        beq     1f
        mov     r1, #4
        bl      sc_reap
        b       rel_idle
1:      mov     r1, #6
        str     r1, [r0, #T_STATE]
        mov     r1, #0
        str     r1, [r0, #T_NEXT]
        ldr     r2, [r10, #SC_FWDTAIL]
        cmp     r2, #0
        streq   r0, [r10, #SC_FWDHEAD]
        strne   r0, [r2, #T_NEXT]
        str     r0, [r10, #SC_FWDTAIL]
        ldr     r1, [r10, #SC_FWDS]
        add     r1, r1, #1
        str     r1, [r10, #SC_FWDS]
        ldr     r1, [r12, #D2_FWDS]
        add     r1, r1, #1
        str     r1, [r12, #D2_FWDS]
        ldr     r1, [r12, #D2_CORE]
        add     r1, r10, r1, lsl #2
        mov     r0, #0
        str     r0, [r1, #SC_BUSY]
        ldr     r4, [r12, #D2_CUR]        @ (level 7) the task's poll word. (b124)
        ldr     r4, [r4, #T_TASK]         @ Its address under the lock: core 0
        cmp     r4, #0                    @ may have the thread from here on
        ldrne   r4, [r4, #TK_FWDW]
        bl      sc_unlock
        cmp     r4, #0
        movne   r1, #1
        strne   r1, [r4]
        dmb
        ldr     r0, [r10, #SC_NODB]       @ (b93) doorbell off: core 0's ticker
        cmp     r0, #0                    @ serves it
        bne     sched_idle
        ldr     r0, [r12, #D2_DBELL]      @ ring core 0
        mov     r1, #1
        DBRING
        b       sched_idle

@ The current thread's task's forward word (an RMA word, checked when it was
@ set), if any, made non-zero, for the task's Wimp_Poll poll word. Corrupts
@ r0-r2.
set_fwdw:
        ldr     r0, [r12, #D2_CUR]
        ldr     r0, [r0, #T_TASK]
        cmp     r0, #0
        ldrne   r2, [r0, #TK_FWDW]
        cmpne   r2, #0
        movne   r1, #1
        strne   r1, [r2]
        dmb
        bx      lr
