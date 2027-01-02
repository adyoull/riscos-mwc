@ MWC, swis.s: MWC_ SWIs made on core 0.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ SWIs (core 0). Entered with r11 = SWI offset, r12 = private word pointer.
@ Registers not returned are kept: r1-r3 are put back for every SWI but Info,
@ ThreadInfo and ReadCounter (which return values in them).
mod_swi:
        push    {r1-r3, r11, lr}
        ldr     r12, [r12]
        cmp     r12, #0
        adrleq  r0, e_noinit
        beq     2f
        mov     r10, r11
        mov     r11, r12
        .ifdef PLAT_TI
        @ Do not start new work or wait for a stopped scheduler after
        @ an aborted reset. Keep the statistics available for diagnosis.
        add     lr, r11, #MW_EXT
        ldr     lr, [lr, #EX_TI_ACTIVE]
        cmp     lr, #1
        cmpne   r10, #15                @ ReadStats
        cmpne   r10, #11                  @ TaskExit: a program may still end
        adrlne  r0, e_ti_stopping
        bne     2f
        .endif
        cmp     r10, #29                  @ (b117: SetPriority)
        bhs     1f
        adr     r12, swi_table
        ldr     lr, [r12, r10, lsl #2]
        add     r12, r12, lr
        blx     r12
        mrs     r12, cpsr                 @ (keep V as the routine left it)
        tst     r12, #0x10000000          @ (b70) an error: note it for *MWCInfo
        beq     4f
        ldr     lr, [r11, #MW_ERRN]
        add     lr, lr, #1
        str     lr, [r11, #MW_ERRN]
        ldr     lr, [sp, #12]
        str     lr, [r11, #MW_ERRSWI]
        ldr     lr, [r0]
        str     lr, [r11, #MW_ERRNUM]
4:
        ldr     r10, [sp, #12]
        cmp     r10, #0
        cmpne   r10, #6
        cmpne   r10, #14
        cmpne   r10, #16
        cmpne   r10, #25                  @ (0.45) CurrentCore: r1 too
        beq     3f
        msr     cpsr_f, r12
        pop     {r1-r3, r11, pc}
3:      msr     cpsr_f, r12
        add     sp, sp, #12
        pop     {r11, pc}
1:      adrl    r0, e_badswi
2:      SETV
        pop     {r1-r3, r11, pc}
swi_table:
        .word   swi_info - swi_table
        .word   swi_create - swi_table
        .word   swi_notaux - swi_table     @ ThreadExit
        .word   swi_wait0 - swi_table
        .word   swi_wake0 - swi_table
        .word   swi_yield0 - swi_table
        .word   swi_thinfo - swi_table
        .word   swi_free - swi_table
        .word   swi_kill - swi_table
        .word   swi_park - swi_table
        .word   swi_resume - swi_table
        .word   swi_taskexit - swi_table
        .word   swi_refresh - swi_table
        .word   swi_faultword - swi_table
        .word   swi_counter - swi_table
        .word   swi_stats - swi_table
        .word   swi_enum - swi_table
        .word   swi_setname - swi_table
        .word   swi_readth - swi_table
        .word   swi_core0 - swi_table
        .word   swi_cacheop - swi_table
        .word   swi_c0wait - swi_table
        .word   swi_susp - swi_table
        .word   swi_tresume - swi_table
        .word   swi_fwdword - swi_table
        .word   swi_curcore - swi_table
        .word   swi_fentry - swi_table
        .word   swi_notaux - swi_table     @ ResumeContext
        .word   swi_setprio - swi_table    @ (b117, level 16)

@ (b117) MWC_SetPriority (level 16): r0 = thread handle, or 0 for the
@ calling thread (from a worker); r1 = its new priority, -16 to 15 (0 is
@ normal, every thread's at creation; higher is taken first), or &80000000
@ to read it only -> r0 = the priority it had. A queued thread is taken in
@ its new order at the next choice; a running one keeps its core until its
@ next tick. A thread passed over 16 times runs anyway (no starvation).
swi_setprio:
        push    {r4, r5, lr}
        mov     r5, r1
        cmp     r0, #0
        bne     1f
        ldr     r0, [r11, #MW_SERVING]    @ 0: the calling aux thread (review:
        cmp     r0, #0                    @ from core 0, e_notaux as
        adrleq  r0, e_notaux              @ MWC_SetThreadName)
        beq     5f
1:      bl      find_tcb
        cmp     r0, #0
        beq     8f
        mov     r4, r0
        ldr     r0, [r4, #T_PRIO]
        cmp     r5, #0x80000000
        beq     7f
        cmn     r5, #16
        blt     6f
        cmp     r5, #15
        bgt     6f
        ldr     r0, [r11, #MW_SC]         @ (b118) priorities count from now on
        mov     r1, #1
        cmp     r5, #0
        strne   r1, [r0, #SC_PRIOS]
        ldr     r0, [r4, #T_PRIO]
        str     r5, [r4, #T_PRIO]         @ (one word; pop reads it under the
        dmb                               @ queue's lock: a change mid-choice
                                          @ only reorders that one choice)
7:      CLRV
        pop     {r4, r5, pc}
6:      adrl    r0, e_badprio
        SETV
        pop     {r4, r5, pc}
8:      adrl    r0, e_badth
5:      SETV
        pop     {r4, r5, pc}

@ (b120, level 17) MWC_CacheOp 4, on core 0: clean and invalidate the L1
@ data cache of every core, by set and way, for a driver that then cleans
@ the L2 itself (RISC OS's whole-cache clean leaves out the workers' L1s).
@ From any mode, interrupts on or off; done on return. Every worker stops
@ until all are done: a dirty line can move from one L1 to another, and
@ would be missed. IRQs are off meanwhile. A worker that doesn't answer in
@ 5 ms, or has stopped at a fault in MWC: error 16, with nothing promised.
l1_all: push    {r0-r10, r12, lr}
        ldr     r0, [r11, #MW_SC]
        ldr     r1, [r11, #MW_WB]
        ldr     r2, [r11, #MW_DB]
        cmp     r0, #0
        cmpne   r1, #0
        cmpne   r2, #0
        beq     .Ll1bad0
        mov     r10, r0
        mrs     r9, cpsr
        cpsid   i
        add     r7, r11, #MW_EXT
        ldr     r8, [r7, #EX_L1SEQ]
        adds    r8, r8, #1
        moveq   r8, #1
        str     r8, [r7, #EX_L1SEQ]
        dmb
        str     r8, [r10, #SC_L1REQ]
        dsb
        sev
        ldr     r1, [r11, #MW_NW]
        mov     r0, #2
        lsl     r1, r0, r1
        sub     r1, r1, #2                @ cores 1 to MW_NW
        ldr     r0, [r11, #MW_DB]
        DBRING
        RDCNT   r5, r0                    @ r5, r12 = when we began to wait
        mov     r12, r5                   @ (l1_clean corrupts r0-r6)
        mov     r4, #1                    @ r4 = the core we look at
.Ll1w:  ldr     r0, [r11, #MW_NW]
        cmp     r4, r0
        bhi     .Ll1go
        ldr     r0, [r11, #MW_WB]         @ a core that stopped: its L1 can't
        add     r0, r0, #WH_D2            @ be done
        ldr     r0, [r0, r4, lsl #2]
        ldr     r0, [r0, #D2_FAULT]
        cmp     r0, #0
        bne     .Ll1bad
        add     r0, r10, r4, lsl #2
        ldr     r0, [r0, #SC_L1ACK]
        cmp     r0, r8
        addeq   r4, r4, #1
        beq     .Ll1w
        RDCNT   r0, r1
        sub     r0, r0, r5
        ldr     r1, [r11, #MW_TPMS]
        add     r1, r1, r1, lsl #2
        cmp     r0, r1
        blo     .Ll1w
.Ll1bad:
        mov     r0, #0
        str     r0, [r10, #SC_L1REQ]
        dsb
        ldr     r0, [r7, #EX_L1BAD]
        add     r0, r0, #1
        str     r0, [r7, #EX_L1BAD]
        msr     cpsr_c, r9
.Ll1bad0:
        pop     {r0-r10, r12, lr}
        adrl    r0, e_stuck
        SETV
        bx      lr
.Ll1go: dmb
        bl      l1_clean                  @ and this core's (r0-r6)
        mov     r0, #0
        str     r0, [r10, #SC_L1REQ]      @ the workers go on
        dsb
        ldr     r0, [r7, #EX_L1N]
        add     r0, r0, #1
        str     r0, [r7, #EX_L1N]
        RDCNT   r0, r1
        msr     cpsr_c, r9
        sub     r0, r0, r12
        T2US    r0, r0, r1, r11
        ldr     r1, [r7, #EX_L1MAX]
        cmp     r0, r1
        strhi   r0, [r7, #EX_L1MAX]
        pop     {r0-r10, r12, lr}
        CLRV
        bx      lr

@ (b124) Map in the pages of the slot from r1 to r2 (exclusive) that core 0
@ hasn't touched since the task was paged in: the MMU's check of an address
@ (cacheop, a9_l2op) doesn't make the OS do it, so a good buffer gave "can't
@ be read". Only pages inside the slot, and only those with no entry. Keeps
@ every register.
slot_in:
        push    {r0-r7, lr}
        cmp     r2, r1
        bls     9f
        lsr     r4, r1, #12               @ page
        sub     r5, r2, #1
        lsr     r5, r5, #12               @ the last one
        cmp     r4, #8
        movlo   r4, #8
        cmp     r5, #0x20000              @ (512 MB)
        movhs   r5, #0x20000
        subhs   r5, r5, #1
        ldr     r6, [r11, #MW_L2PT]
        ldr     r7, [r11, #MW_L1PT]
        mov     r3, #0                    @ the slot's end (a page number), asked
1:      cmp     r4, r5                    @ for at the first page with no entry
        bhi     9f
        lsr     r0, r4, #8
        ldr     r0, [r7, r0, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     2f
        ldr     r0, [r6, r4, lsl #2]
        tst     r0, #3
        bne     2f
        cmp     r3, #0
        bne     3f
        mvn     r0, #0
        swi     XOS_ReadDynamicArea       @ r0 = &8000, r1 = size
        bvs     9f
        add     r0, r0, r1
        lsrs    r3, r0, #12
        beq     9f
3:      cmp     r4, r3                    @ past it: the MMU's check says no
        bhs     9f
        lsl     r0, r4, #12
        ldrb    r0, [r0]                  @ (a lazy fix-up, as the kernel's own)
2:      add     r4, r4, #1
        b       1b
9:      CLRV
        pop     {r0-r7, pc}

@ MWC_CacheOp (level 5): r0 = 0 clean and invalidate, 1 clean,
@ 2 invalidate (to the point of coherency), r1 start, r2 end (exclusive).
@ Registers kept. From a worker thread it's done on the worker (f_cache);
@ here, on core 0. Either way it reaches every core.
swi_cacheop:
        cmp     r0, #4                    @ (b120) every core's L1 data cache
        beq     l1_all
        push    {r0, lr}
        cmp     r0, #2
        cmpls   r1, #0x20000000
        bllo    slot_in                   @ (b124)
        .ifdef  PLAT_A9                   @ (b65) the outer cache: an
        cmp     r0, #2                    @ invalidate first (so the L1 can't
        bne     2f                        @ refill from stale L2 lines after),
        sub     r3, r2, r1                @ but not a range cacheop refuses
        cmp     r3, #0x10000000           @ (b127: the L2's part was done, and
        blls    a9_l2op                   @ what was only in the L2 lost)
2:      push    {r1, r2}
        .endif
        mov     r3, #0
        bl      cacheop
        .ifdef  PLAT_A9
        pop     {r1, r2}
        cmp     r0, #0
        bne     1f
        ldr     r0, [sp]
        cmp     r0, #2                    @ a clean: after the L1's
        blne    a9_l2op
        mov     r0, #0
        .endif
        cmp     r0, #0
        bne     1f
        pop     {r0, lr}
        CLRV
        bx      lr
1:      add     sp, sp, #4
        pop     {lr}
        SETV
        bx      lr

@ MWC_Core0Wait (level 5, core 0 only): r0 address of a word (aligned),
@ r1 expected value, r2/r3 deadline (counter ticks; 0/0 none) -> r0 0 woken
@ by a worker's FutexWake on that address, 1 the word differed, 3 another
@ interrupt came (look again), 4 the deadline passed. Waits in WFI; every
@ interrupt is taken as usual and ends the wait, so callbacks, the OS's
@ ticker and SWIs forwarded by this task's threads all go on.
swi_c0wait:
        push    {r4-r10, lr}
        tst     r0, #3
        adrlne  r0, e_cachebad
        bne     9f
        push    {r0, r1}                  @ (b81) which task waits, and when
        bl      cur_idt
        str     r0, [r11, #MW_C0WID]
        RDCNT   r5, r6
        str     r5, [r11, #MW_C0WT]
        ldr     r0, [r11, #MW_DEFER]      @ (b119) it only waits for its threads:
        cmp     r0, #0                    @ no rest from serving them
        movne   r0, #0
        strne   r0, [r11, #MW_DEFER]
        blne    addcb
        pop     {r0, r1}
        ldr     r4, [r11, #MW_SC]
        mrs     r7, cpsr
        cpsid   i
        str     r0, [r4, #SC_C0WADDR]
        mov     r5, #0
        str     r5, [r4, #SC_C0WOKE]
        dmb                               @ (published before the word is read)
        ldr     r5, [r11, #MW_CBPEND]     @ (0.17) a forwarded SWI's callback
        cmp     r5, #0                    @ is pending (its doorbell came while
        beq     10f                       @ core 0 was in a SWI or a handler
        ldr     r5, [r11, #MW_C0WCB]      @ that went back to user mode without
        add     r5, r5, #1                @ running callbacks): don't sleep, so
        str     r5, [r11, #MW_C0WCB]      @ it runs as this SWI returns. Else it
        mov     r6, #3                    @ waited for the next interrupt, up to
        b       8f                        @ a centisecond (0 A.D.'s 1-10 ms)
10:     ldr     r5, [r0]
        cmp     r5, r1
        movne   r6, #1
        bne     8f
        bl      c0w_late
        bhs     8f
        RDCNT    r8, r9       @ (0.08: the sleep counts as idle)
        dsb
        wfi                               @ (IRQs masked: it still wakes on one)
        RDCNT    r10, r12
        subs    r10, r10, r8
        sbc     r12, r12, r9              @ r10/r12 = how long core 0 slept
        add     r8, r11, #MW_C0
        ldr     r9, [r8, #C0_CUR]         @ in a task's turn: move its start on,
        cmp     r9, #0                    @ and give the time to idle
        beq     11f
        ldr     r0, [r8, #C0_STLO]
        ldr     r1, [r8, #C0_STHI]
        orrs    r9, r0, r1
        beq     11f
        adds    r0, r0, r10
        adc     r1, r1, r12
        str     r0, [r8, #C0_STLO]
        str     r1, [r8, #C0_STHI]
        ldr     r0, [r8, #C0_IDLELO]
        ldr     r1, [r8, #C0_IDLEHI]
        adds    r0, r0, r10
        adc     r1, r1, r12
        str     r0, [r8, #C0_IDLELO]
        str     r1, [r8, #C0_IDLEHI]
11:     cpsie   i                         @ the interrupt is taken here
        nop
        nop
        cpsid   i
        ldr     r5, [r4, #SC_C0WOKE]
        cmp     r5, #0
        movne   r6, #0
        bne     8f
        bl      c0w_late
        movlo   r6, #3
8:      mov     r5, #0
        str     r5, [r4, #SC_C0WADDR]
        RDCNT   r5, r8                    @ (b77) when it returned: a serve
        str     r5, [r11, #MW_C0WT]       @ that follows at once has no limit
        msr     cpsr_c, r7
        mov     r0, r6
        CLRV
        pop     {r4-r10, pc}
9:      SETV
        pop     {r4-r10, pc}
@ HS (and r6 = 4) if the deadline r2/r3 has passed; LO if none or not yet.
c0w_late:
        orrs    r5, r2, r3
        beq     1f
        RDCNT    r5, r6
        subs    r5, r5, r2
        sbcs    r6, r6, r3
        movhs   r6, #4
        bx      lr
1:      cmp     r5, #1                    @ (LO)
        bx      lr

@ MWC_ThreadSuspend (level 6): r0 handle, r1 flags (bit 0: only look, the
@ count already taken) -> r0 the thread's saved user context (r0-r12, sp,
@ lr, pc, CPSR, FPSCR, then D0-D31 from +80) once it's off every core, or 0
@ if not yet (it's running, or in a SWI core 0 is serving): call again with
@ r1 bit 0 set. Suspends nest. V set: no such thread, ended, or the caller.
swi_susp:
        push    {r4-r8, r10, lr}
        mov     r5, r1
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r4, r0
        ldr     r1, [r11, #MW_SERVING]    @ (an aux thread asking: it's in state 7)
        cmp     r1, r4
        adrleq  r0, e_self
        beq     9f
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #3
        blo     1f
        cmp     r1, #5
        bhi     1f
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        adrl    r0, e_ended
        b       9f
1:      tst     r5, #1
        ldreq   r2, [r4, #T_SUSP]
        addeq   r2, r2, #1
        streq   r2, [r4, #T_SUSP]
        mov     r6, #0
        ldr     r2, [r4, #T_SUSP]
        cmp     r2, #0
        beq     5f                        @ (resumed meanwhile: not suspended)
        cmp     r1, #0                    @ queued: off the queue now
        bne     2f
        mov     r0, r4
        WCALL   IMG_QREM
        mov     r1, #8
        str     r1, [r4, #T_STATE]
        b       4f
2:      cmp     r1, #2                    @ in a futex wait: stays there
        cmpne   r1, #8
        bne     5f                        @ running, or in a SWI: not yet
4:      add     r6, r4, #T_CTX
5:      ldr     r7, [r4, #T_STATE]
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        cmp     r7, #1                    @ (b124) running: its core's doorbell,
        bne     6f                        @ so it stops now, not at its next tick
        tst     r5, #1                    @ (the first call only)
        moveq   r0, r4
        bleq    ring_thr
6:      mov     r0, r6
        CLRV
        pop     {r4-r8, r10, pc}
9:      SETV
        pop     {r4-r8, r10, pc}

@ MWC_ThreadResume (level 6): r0 handle. Undoes one MWC_ThreadSuspend; at
@ the last, a thread stopped on the way to the queue goes back on it (one
@ still in its futex wait just stays there).
swi_tresume:
        push    {r4-r8, r10, lr}
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r4, r0
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r2, [r4, #T_SUSP]
        subs    r2, r2, #1
        movmi   r2, #0
        str     r2, [r4, #T_SUSP]
        bne     5f
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #8
        bne     5f
        mov     r1, #0
        str     r1, [r4, #T_STATE]
        mov     r0, r4
        WCALL   IMG_PUSH
5:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
        CLRV
        pop     {r4-r8, r10, pc}
9:      SETV
        pop     {r4-r8, r10, pc}

@ MWC_Info -> r0 version (1 = 0.01), r1 worker cores, r2 generic timer Hz,
@ r3, r4 CNTVCT at the anchor, r5 OS monotonic time (cs) at the anchor,
@ r6 thread pointer register (0 = TPIDRURO), r7 SWI chunk
swi_info:
        mov     r0, #VERSION
        ldr     r1, [r11, #MW_NW]
        ldr     r2, [r11, #MW_FREQ]       @ (b69: the A9 build answers user mode's
                                          @ CNTVCT reads itself, so the rate here too;
                                          @ level 15: 0 would mean use MWC_ReadCounter)
        ldr     r3, [r11, #MW_ALO]
        ldr     r4, [r11, #MW_AHI]
        ldr     r5, [r11, #MW_ACS]
        mov     r6, #0                    @ the thread-pointer register: 0 = TPIDRURO
                                          @ (0.33 put the thread limit here by mistake;
                                          @ level 11 itself now means 255 live threads)
        movw    r7, #(SWIBASE & 0xFFFF)
        movt    r7, #(SWIBASE >> 16)
        mov     r8, #LEVEL                @ interface level (17: MWC_CacheOp 4; 16: MWC_SetPriority; 15: MWC_ReadCounter gives
                                          @ the rate in r2, and MWC_Info's r2 is 0 when
                                          @ user mode can't read the counter (A9);
                                          @ 14: faults handed to the
                                          @ thread's own handler, MWC_SetFaultEntry and
                                          @ MWC_ResumeContext; 13: SWIs that need no
                                          @ Wimp context served in any task's turn;
                                          @ 12: user mode on
                                          @ core 0 may read CNTVCT, 0.41)
        add     r9, r11, #MW_SERVING      @ (level 10) the "serving" word: the
        CLRV                              @ handle of the aux thread whose SWI
        bx      lr                        @ core 0 is running now, else 0

swi_notaux:
        adrl    r0, e_notaux
        SETV
        bx      lr

@ MWC_CurrentCore (level 9) -> r0 the core this thread runs on (0 = core 0),
@ r1 its MWC thread handle (0 on core 0). On a worker it's answered there,
@ without core 0 (f_curcore), so it's cheap enough to ask often.
swi_curcore:
        mov     r0, #0
        mov     r1, #0
        CLRV
        bx      lr

@ MWC_FutexWait on core 0: r0 = 2 (can't sleep here: the caller spins or yields)
swi_wait0:
        mov     r0, #2
        CLRV
        bx      lr
swi_yield0:
        mov     r0, #0
        CLRV
        bx      lr

@ MWC_FutexWake: r0 address, r1 count -> r0 woken
swi_wake0:
        push    {r4-r10, lr}
        ldr     r10, [r11, #MW_SC]
        mov     r4, r0
        mov     r5, r1
        mov     r6, #0                    @ (b124) the paged-in task's sleepers
        cmp     r4, #0x20000000           @ only, for an address in its slot
        bhs     1f                        @ (no record: it has no threads)
        bl      cur_idt
        bl      find_task
        movs    r6, r0
        beq     2f
1:      mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        mov     r0, r4
        mov     r1, r5
        mov     r2, r6
        WCALL   IMG_WAKE
        mov     r4, r0
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
        mov     r0, r4
        CLRV
        pop     {r4-r10, pc}
2:      mov     r0, #0
        CLRV
        pop     {r4-r10, pc}

@ MWC_ThreadCreate: r0 entry (bit 0 set: Thumb), r1 argument (its r0),
@ r2 stack top, r3 flags (0), r4 thread pointer (TPIDRURO) -> r0 handle
swi_create:
        push    {r4-r10, lr}
        mov     r5, r0
        mov     r6, r1
        mov     r7, r2
        mov     r8, r4
        bl      get_task
        bvs     9f
        mov     r9, r0
        ldr     r10, [r11, #MW_SC]
        ldr     r0, [r10, #SC_LIVE]
        cmp     r0, #MAXLIVE
        adrlhs  r0, e_toomany
        bhs     9f
        mov     r0, #6
        mov     r3, #T_SIZE
        swi     XOS_Module
        bvs     9f
        mov     r4, r2
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r4, r1]
        add     r1, r1, #4
        cmp     r1, #T_SIZE
        blo     1b
        ldr     r0, [r9, #TK_TTB]
        str     r0, [r4, #T_TTB]
        mvn     r0, #0
        str     r0, [r4, #T_LAST]
        str     r9, [r4, #T_TASK]
        str     r8, [r4, #T_TP]
        ldr     r0, [r11, #MW_SERVING]    @ made by an aux thread (through core 0)?
        str     r0, [r4, #T_PARENT]
        RDCNT    r0, r1
        str     r0, [r4, #T_BORNLO]
        str     r1, [r4, #T_BORNHI]
        ldr     r3, [sp, #40]             @ caller's r3 (flags), pushed by mod_swi
        tst     r3, #1
        ldrne   r0, [sp, #4]              @ caller's r5: the parent tag
        strne   r0, [r4, #T_PTAG]
        tst     r3, #2
        beq     2f
        ldr     r1, [sp, #8]              @ caller's r6: the name
        add     r0, r4, #T_NAME
        bl      copy_name
2:
        movw    r0, #(TMAGIC & 0xFFFF)
        movt    r0, #(TMAGIC >> 16)
        str     r0, [r4, #T_MAGIC]
        str     r6, [r4, #T_CTX+0]        @ r0 = argument
        str     r7, [r4, #T_CTX+52]       @ sp
        ldr     r0, [r11, #MW_IMG]
        ldr     r1, [r0, #IMG_EXIT]
        add     r0, r0, r1
        str     r0, [r4, #T_CTX+56]       @ lr: returning ends the thread
        bic     r0, r5, #1
        str     r0, [r4, #T_CTX+60]       @ pc
        mov     r0, #0x10                 @ USR, IRQs on
        tst     r5, #1
        orrne   r0, r0, #0x20             @ Thumb
        str     r0, [r4, #T_CTX+64]
        ldr     r0, [r11, #MW_THREADS]
        str     r0, [r4, #T_LINK]
        str     r4, [r11, #MW_THREADS]
        ldr     r0, [r11, #MW_CREATED]
        add     r0, r0, #1
        str     r0, [r11, #MW_CREATED]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r0, [r10, #SC_LIVE]
        add     r0, r0, #1
        str     r0, [r10, #SC_LIVE]
        ldr     r0, [r9, #TK_THREADS]
        add     r0, r0, #1
        str     r0, [r9, #TK_THREADS]
        mov     r0, r4
        WCALL   IMG_PUSH
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        dsb
        sev
        mov     r0, r4
        CLRV
        pop     {r4-r10, pc}
9:      SETV
        pop     {r4-r10, pc}

@ MWC_ThreadInfo: r0 handle -> r0 state, r1 result, r2 fault kind, r3 FSR,
@ r4 FAR, r5 fault pc, r6 slices, r7 migrations, r8 address of the state word
swi_thinfo:
        push    {lr}
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r12, r0
        ldr     r0, [r12, #T_STATE]
        dmb     ish                       @ (b136) finished, then what it gave
        ldr     r1, [r12, #T_RESULT]
        ldr     r2, [r12, #T_FKIND]
        ldr     r3, [r12, #T_FSR]
        ldr     r4, [r12, #T_FAR]
        ldr     r5, [r12, #T_FPC]
        ldr     r6, [r12, #T_SLICES]
        ldr     r7, [r12, #T_MIGR]
        add     r8, r12, #T_STATE
        CLRV
        pop     {pc}
9:      SETV
        pop     {pc}

@ MWC_ThreadFree: r0 handle of a thread that has ended
swi_free:
        push    {r4, r5, lr}
        mov     r4, r0
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #3
        blo     8f
        cmp     r1, #6
        bhs     8f
        push    {r10, r12}                @ (b121) its worker sets that state
        ldr     r10, [r11, #MW_SC]        @ under the scheduler's lock, and is
        mrs     r5, cpsr                  @ in its TCB until it drops it: take
        cpsid   i                         @ and drop it, so it's done with it
        WCALL   IMG_LOCK                  @ before the TCB goes
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r5
        pop     {r10, r12}
        add     r5, r11, #MW_THREADS
1:      ldr     r0, [r5]
        cmp     r0, r4
        addne   r5, r0, #T_LINK
        bne     1b
        ldr     r0, [r4, #T_LINK]
        str     r0, [r5]
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
        CLRV
        pop     {r4, r5, pc}
8:      adrl    r0, e_running
9:      SETV
        pop     {r4, r5, pc}

@ MWC_Kill: r0 = handle, 0 (every thread of this task) or -1 (every thread)
@ -> r0 = threads stopped. Returns when they're off the cores.
swi_kill:
        push    {r4, lr}
        bl      kill_entry
        pop     {r4, pc}
kill_entry:
        push    {r4, lr}
        cmn     r0, #1
        beq     3f
        cmp     r0, #0
        beq     2f
        mov     r4, r0
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        push    {r5}
        mov     r5, r4
        mov     r0, #0
        mov     r1, r4
        bl      kill_some
        mov     r4, r0
        mov     r0, r5                    @ (b124) only that thread
        bl      wait_thr
        pop     {r5}
        b       6f
2:      bl      cur_idt
        cmp     r0, #0
        beq     4f
        bl      find_task
        cmp     r0, #0
        beq     4f
        push    {r0}
        mov     r1, #0
        bl      kill_some
        mov     r4, r0
        pop     {r0}
        b       5f
3:      mov     r0, #0
        mov     r1, #0
        bl      kill_some
        mov     r4, r0
        mov     r0, #0
5:      bl      wait_idle
6:      cmp     r0, #0
        adrlne  r0, e_stuck
        bne     9f
        mov     r0, r4
        CLRV
        pop     {r4, pc}
4:      mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_Park: hold every thread of this task off the cores (r0 = 0 when they're off)
swi_park:
        push    {lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        ldr     r1, [r11, #MW_SERVING]    @ not from one of its own threads
        cmp     r1, #0
        ldrne   r1, [r1, #T_TASK]
        cmpne   r1, #0
        beq     1f
        cmp     r1, r0
        adrleq  r0, e_fromaux
        beq     9f
1:      ldr     r1, [r0, #TK_HOLD]
        orr     r1, r1, #1
        str     r1, [r0, #TK_HOLD]
        dsb
        bl      wait_idle
        CLRV
        pop     {pc}
8:      CLRV
        pop     {pc}
9:      SETV
        pop     {pc}

swi_resume:
        push    {lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        ldr     r1, [r0, #TK_HOLD]
        bic     r1, r1, #1
        str     r1, [r0, #TK_HOLD]
        push    {r0}
        bl      bump_rel
        pop     {r0}
        bl      chain_exit
8:      mov     r0, #0
        CLRV
        pop     {pc}

@ MWC_TaskExit: end every thread of this task and forget it
swi_taskexit:
        push    {r4, lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        mov     r4, r0
        bl      stale_serve               @ (b118) the program died inside a
        ldr     r1, [r11, #MW_SERVING]    @ served SWI: end its other threads all
        cmp     r1, #0                    @ the same (they went on, in memory
        beq     1f                        @ the Wimp then freed)
        ldr     r1, [r1, #T_TASK]
        cmp     r1, r4
        adrleq  r0, e_fromaux
        beq     9f
1:      mov     r0, r4
        bl      free_task
8:      mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_Refresh: the slot changed; give this task's threads the new table
swi_refresh:
        push    {lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        push    {r0}
        bl      refresh
        pop     {r1}
        popvs   {pc}
        mov     r0, r1
        bl      chain_exit
8:      mov     r0, #0
        CLRV
        pop     {pc}

@ MWC_SetForwardWord (level 7): r0 = a word in the RMA (0: none). Whenever
@ one of this task's threads forwards a SWI to core 0, or faults, MWC makes
@ the word non-zero (the task clears it), so it can be Wimp_Poll's poll word
@ and the task gets its turn sooner. The word must be writable by the OS in
@ any task (checked: privileged write, and not application space).
swi_fwdword:
        push    {r4, r5, lr}
        mov     r4, r0
        cmp     r4, #0
        beq     2f
        tst     r4, #3
        bne     8f
        cmp     r4, #0x20000000           @ (application space: not in every task)
        blo     8f
        mrs     r5, cpsr
        cpsid   i
        mcr     p15, 0, r4, c7, c8, 1     @ ATS1CPW
        isb
        mrc     p15, 0, r0, c7, c4, 0     @ PAR
        msr     cpsr_c, r5
        tst     r0, #1
        bne     8f
2:      bl      get_task
        bvs     9f
        str     r4, [r0, #TK_FWDW]
        mov     r0, #0
        CLRV
        pop     {r4, r5, pc}
8:      adrl    r0, e_fwdw
9:      SETV
        pop     {r4, r5, pc}

@ MWC_SetFaultWord: r0 = a word in this task's memory (0: none). When one of
@ its threads faults, MWC writes the thread's handle there.
swi_faultword:
        push    {r4, lr}
        mov     r4, r0
        bl      get_task
        bvs     9f
        str     r4, [r0, #TK_FAULTW]
        mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_SetFaultEntry (0.45, level 14): r0 = a user-mode routine in this task
@ (0: none, as before). From then on a thread of the task that faults on a
@ worker (undefined instruction, prefetch or data abort) doesn't end: the
@ worker writes a block on the thread's own stack, below its sp (8-aligned,
@ FB_SIZE bytes: +0 kind, +4 FSR, +8 FAR, +12 pc of the fault, +16 r0-r15,
@ +80 CPSR, +84 FPSCR, +88 D0-D31), and the thread carries on at the routine
@ (ARM, or Thumb if bit 0 is set) in USR mode with r0 = the block, r1 = its
@ handle, sp = the block, lr = 0. The routine ends with MWC_ResumeContext
@ (r0 = the block, changed or not) or with MWC_ThreadExit.
swi_fentry:
        push    {r4, lr}
        mov     r4, r0
        bl      get_task
        bvs     9f
        str     r4, [r0, #TK_FENTRY]
        mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_ReadStats (level 2): r0 = buffer, r1 = its size -> r0 = bytes needed.
@ Fills it only when it's big enough. Words: 0 interface level, 1 worker
@ cores, 2 counter Hz, 3/4 counter now, 5 live threads, 6 created, 7 finished,
@ 8 killed, 9 faulted, 10 futex sleeps, 11 wakes, 12 timeouts, 13 SWIs sent to
@ core 0, 14 served, 15 tasks, 16-19 0; then 8 words per worker core from
@ word 20: flags (bit 0 running a thread, bit 1 core stopped), the thread,
@ busy time (2 words, counter ticks), runs, ticks, SWIs sent, thread faults.
swi_stats:
        push    {r4-r9, lr}
        ldr     r9, [r11, #MW_NW]
        mov     r8, #80
        add     r8, r8, r9, lsl #5        @ bytes needed
        cmp     r1, r8
        blo     8f
        ldr     r10, [r11, #MW_SC]
        mov     r1, #LEVEL                @ interface level (b80: as MWC_Info's
        str     r1, [r0, #0]              @ r8; it said 4 since level 4)
        str     r9, [r0, #4]
        ldr     r1, [r11, #MW_FREQ]
        str     r1, [r0, #8]
        RDCNT    r1, r2
        str     r1, [r0, #12]
        str     r2, [r0, #16]
        ldr     r1, [r10, #SC_LIVE]
        str     r1, [r0, #20]
        ldr     r1, [r11, #MW_CREATED]
        str     r1, [r0, #24]
        ldr     r1, [r10, #SC_DONE]
        str     r1, [r0, #28]
        ldr     r1, [r10, #SC_KILLS]
        str     r1, [r0, #32]
        ldr     r1, [r10, #SC_FAULTS]
        str     r1, [r0, #36]
        ldr     r1, [r10, #SC_WAITS]
        str     r1, [r0, #40]
        ldr     r1, [r10, #SC_WAKES]
        str     r1, [r0, #44]
        ldr     r1, [r10, #SC_TIMEOUTS]
        str     r1, [r0, #48]
        ldr     r1, [r10, #SC_FWDS]
        str     r1, [r0, #52]
        ldr     r1, [r11, #MW_SERVED]
        str     r1, [r0, #56]
        mov     r1, #0                    @ tasks
        ldr     r2, [r11, #MW_TASKS]
1:      cmp     r2, #0
        addne   r1, r1, #1
        ldrne   r2, [r2, #TK_NEXT]
        bne     1b
        str     r1, [r0, #60]
        mov     r1, #0
        str     r1, [r0, #64]
        str     r1, [r0, #68]
        str     r1, [r0, #72]
        str     r1, [r0, #76]
        add     r4, r0, #80
        mov     r5, #1
2:      cmp     r5, r9
        bhi     8f
        ldr     r6, [r11, #MW_WB]
        add     r6, r6, #WH_D2
        ldr     r6, [r6, r5, lsl #2]      @ D2
        add     r7, r10, r5, lsl #2
        ldr     r7, [r7, #SC_CUR]
        cmp     r7, #0
        movne   r1, #1
        moveq   r1, #0
        ldr     r2, [r6, #D2_FAULT]
        cmp     r2, #0
        orrne   r1, r1, #2
        str     r1, [r4, #0]
        str     r7, [r4, #4]
        ldr     r1, [r6, #D2_BUSYLO]
        str     r1, [r4, #8]
        ldr     r1, [r6, #D2_BUSYHI]
        str     r1, [r4, #12]
        ldr     r1, [r6, #D2_RUNS]
        str     r1, [r4, #16]
        ldr     r1, [r6, #D2_TICKS]
        str     r1, [r4, #20]
        ldr     r1, [r6, #D2_FWDS]
        str     r1, [r4, #24]
        ldr     r1, [r6, #D2_TFAULTS]
        str     r1, [r4, #28]
        add     r4, r4, #32
        add     r5, r5, #1
        b       2b
8:      mov     r0, r8
        CLRV
        pop     {r4-r9, pc}

@ MWC_EnumThreads (level 2): r0 = 0 for the first thread, or the handle the
@ last call gave -> r0 = next handle (0: no more), r1 its task's identity,
@ r2 the task's Wimp handle (0: not a Wimp task), r3 state, r4 core it last
@ ran on (-1: not yet), r5/r6 its time on a core (counter ticks), r7 moves
@ between cores, r8 time slices.
swi_enum:
        push    {lr}
        cmp     r0, #0
        ldreq   r12, [r11, #MW_THREADS]
        beq     1f
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        ldr     r12, [r0, #T_LINK]
1:      movs    r0, r12
        beq     8f
        ldr     r1, [r12, #T_TASK]
        ldr     r2, [r1, #TK_WIMP]
        ldr     r1, [r1, #TK_ID]
        ldr     r3, [r12, #T_STATE]
        ldr     r4, [r12, #T_LAST]
        ldr     r5, [r12, #T_TIMELO]
        ldr     r6, [r12, #T_TIMEHI]
        ldr     r7, [r12, #T_MIGR]
        ldr     r8, [r12, #T_SLICES]
8:      CLRV
        pop     {pc}
9:      SETV
        pop     {pc}

@ Copy a thread name (r1, the caller's memory; ends at a control character;
@ at most 15 characters) to r0 (16 bytes, NUL-terminated). r1 = 0 clears it.
copy_name:
        push    {r2, r3, lr}
        mov     r2, #0
        cmp     r1, #0
        beq     2f
1:      ldrb    r3, [r1, r2]
        cmp     r3, #32
        blo     2f
        strb    r3, [r0, r2]
        add     r2, r2, #1
        cmp     r2, #15
        blo     1b
2:      mov     r3, #0
3:      strb    r3, [r0, r2]
        add     r2, r2, #1
        cmp     r2, #16
        blo     3b
        pop     {r2, r3, pc}

@ MWC_SetThreadName (level 3): r0 handle (0: the calling aux thread), r1 the
@ name (0: none). Copied; at most 15 characters.
swi_setname:
        push    {r0, r4, lr}
        mov     r4, r1
        cmp     r0, #0
        ldreq   r0, [r11, #MW_SERVING]    @ an aux thread calling for itself
        cmp     r0, #0
        adrleq  r0, e_notaux
        beq     9f
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        add     r0, r0, #T_NAME
        mov     r1, r4
        bl      copy_name
        CLRV
        pop     {r0, r4, pc}
9:      SETV
        add     sp, sp, #4
        pop     {r4, pc}

@ MWC_ReadThread (level 3): r0 handle, r1 buffer, r2 its size -> r0 bytes
@ needed (80 + 8 per worker core). Filled only when big enough. Words: 0
@ handle, 1 task identity, 2 Wimp handle, 3 state, 4 last core (-1: not
@ yet), 5 parent (the aux thread that made it; 0: made on core 0), 6 parent
@ tag (the creator's core-0 identity as the client gave it; 0: none), 7
@ thread pointer, 8/9 time on a core, 10/11 counter when made, 12 moves,
@ 13 slices, 14 result, 15 fault kind, 16-19 name (NUL-terminated); then
@ the time on each worker core (2 words each, core 1 first).
swi_readth:
        push    {r4-r7, lr}
        mov     r4, r1
        mov     r5, r2
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r12, r0
        ldr     r7, [r11, #MW_NW]
        mov     r6, #80
        add     r6, r6, r7, lsl #3
        cmp     r5, r6
        blo     8f
        str     r12, [r4, #0]
        ldr     r1, [r12, #T_TASK]
        ldr     r0, [r1, #TK_ID]
        str     r0, [r4, #4]
        ldr     r0, [r1, #TK_WIMP]
        str     r0, [r4, #8]
        ldr     r0, [r12, #T_STATE]
        str     r0, [r4, #12]
        ldr     r0, [r12, #T_LAST]
        str     r0, [r4, #16]
        ldr     r0, [r12, #T_PARENT]
        str     r0, [r4, #20]
        ldr     r0, [r12, #T_PTAG]
        str     r0, [r4, #24]
        ldr     r0, [r12, #T_TP]
        str     r0, [r4, #28]
        ldr     r0, [r12, #T_TIMELO]
        str     r0, [r4, #32]
        ldr     r0, [r12, #T_TIMEHI]
        str     r0, [r4, #36]
        ldr     r0, [r12, #T_BORNLO]
        str     r0, [r4, #40]
        ldr     r0, [r12, #T_BORNHI]
        str     r0, [r4, #44]
        ldr     r0, [r12, #T_MIGR]
        str     r0, [r4, #48]
        ldr     r0, [r12, #T_SLICES]
        str     r0, [r4, #52]
        ldr     r0, [r12, #T_RESULT]
        str     r0, [r4, #56]
        ldr     r0, [r12, #T_FKIND]
        str     r0, [r4, #60]
        mov     r1, #0
1:      add     r0, r12, #T_NAME
        ldr     r0, [r0, r1]
        add     r2, r4, #64
        str     r0, [r2, r1]
        add     r1, r1, #4
        cmp     r1, #16
        blo     1b
        mov     r1, #0                    @ per core
2:      cmp     r1, r7, lsl #3
        bhs     8f
        cmp     r1, #32
        movhs   r0, #0
        addlo   r0, r12, #T_CTIME
        ldrlo   r0, [r0, r1]
        add     r2, r4, #80
        str     r0, [r2, r1]
        add     r1, r1, #4
        b       2b
8:      mov     r0, r6
        CLRV
        pop     {r4-r7, pc}
9:      SETV
        pop     {r4-r7, pc}

@ MWC_ReadCounter -> r0, r1: the counter the worker cores read (CNTVCT;
@ A9: the global timer), (b61, level 15) r2 its rate in Hz. On a worker it's
@ answered there (f_counter).
swi_counter:
        RDCNT    r0, r1
        ldr     r2, [r11, #MW_FREQ]
        CLRV
        bx      lr
