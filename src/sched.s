@ MWC, sched.s: the scheduler, which every core shares: the queue, futexes and deadlines.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ ---- Shared scheduler routines (r10 = SC; core 0 calls them too)
sc_lock:
        push    {r4, r5}                  @ (0.45) the word says who holds it:
        mrc     p15, 0, r4, c0, c0, 5     @ core + 1 (MPIDR), so a stuck lock
        and     r4, r4, #3                @ names its holder (watchdog record)
        add     r4, r4, #1
        mov     r5, #0x10000
1:      ldrex   r2, [r10]
        cmp     r2, #0
        bne     3f
        strex   r3, r4, [r10]
        cmp     r3, #0
        bne     1b
        dmb     ish                       @ (b82: inner shareable)
        cmp     r4, #1                    @ (0.45) core 0: not waiting now
        moveq   r3, #0
        streq   r3, [r11, #MW_LKT0]
        pop     {r4, r5}
        bx      lr
3:      subs    r5, r5, #1                @ (0.45) a worker spinning here a
        bne     1b                        @ long time looks at the watchdog,
        mov     r5, #0x10000              @ so a lock held for ever (a core
        cmp     r4, #1                    @ stopped holding it) still draws
        beq     sc_lock0                  @ the record (core 0: sc_lock0)
        push    {r12, lr}
        mrc     p15, 0, r12, c13, c0, 4
        bl      wd_check
        pop     {r12, lr}
        b       1b

@ (0.45) Core 0 (r11 = MW, IRQs off) has waited for the lock a long time.
@ After 125 ms its holder is taken to be stuck (a worker stopped in MWC's
@ code holding it): what that core recorded is kept for *MWCInfo, and core
@ 0 takes the lock (its lists may be half changed, but the machine goes on
@ and can say why, instead of a lock with the clock stopped).
sc_lock0:
        push    {r0-r3}
        RDCNT    r0, r1
        ldr     r2, [r11, #MW_LKT0]
        cmp     r2, #0
        streq   r0, [r11, #MW_LKT0]
        beq     8f
        sub     r0, r0, r2
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1, lsr #3
        blo     8f
        ldr     r0, [r10]                 @ the holder
        str     r0, [r11, #MW_LKOWN]
        ldr     r1, [r11, #MW_LKN]
        add     r1, r1, #1
        str     r1, [r11, #MW_LKN]
        sub     r0, r0, #1                @ its core's record
        cmp     r0, #1
        blo     6f
        cmp     r0, #3
        bhi     6f
        ldr     r1, [r11, #MW_WB]
        add     r1, r1, #WH_D2
        ldr     r1, [r1, r0, lsl #2]
        ldr     r0, [r1, #D2_FAULT]
        str     r0, [r11, #MW_LKFLT]
        ldr     r0, [r1, #D2_F_LR]
        str     r0, [r11, #MW_LKLR]
        ldr     r0, [r1, #D2_DFAR]
        str     r0, [r11, #MW_LKFAR]
        ldr     r0, [r1, #D2_F_SPSR]
        str     r0, [r11, #MW_LKSPSR]
6:      mov     r0, #0
        str     r0, [r11, #MW_LKT0]
        mov     r0, #1                    @ taken: core 0 holds it
        str     r0, [r10]
        dmb
        pop     {r0-r3}
        pop     {r4, r5}
        bx      lr
8:      pop     {r0-r3}
        b       1b
sc_unlock:
        dmb     ish                       @ (b82) normal memory, these cores
        mov     r2, #0
        str     r2, [r10]
        dsb     ish                       @ (keep: Cortex-A53 erratum 855872 wants a
        bx      lr                        @ barrier between this and the next LDREX)
@ (b118) r0 = TCB, woken or new, onto the queue (lock held). If more wait
@ there than cores are about to look (idle, or asked already) and a core runs
@ a thread of lower priority, that core's doorbell: it puts its thread back
@ on the queue and chooses again, now, instead of at the end of its slice
@ (up to 1 ms). Only once a priority has been set, and not for a thread
@ that's held. A core that stopped with a fault doesn't count.
@ Corrupts r2, r3.
sc_push:
        push    {r0, lr}
        bl      sc_pushq
        pop     {r0, lr}
        ldr     r2, [r10, #SC_PRIOS]
        cmp     r2, #0
        bxeq    lr
        ldr     r2, [r0, #T_STATE]        @ suspended: not queued
        cmp     r2, #0
        bxne    lr
        ldr     r2, [r0, #T_TASK]         @ held: no core may take it now
        ldr     r2, [r2, #TK_HOLD]
        ldr     r3, [r10, #SC_HOLD]
        orrs    r2, r2, r3
        bxne    lr
        push    {r0, r1, r4-r9, r12, lr}
        ldr     r4, [r0, #T_PRIO]         @ the lowest running, below this one
        mov     r5, #0
        mov     r6, #1
        ldr     r8, [r10, #SC_NWK]
        ldr     r9, [r10, #SC_TAIL]       @ r9 = how many wait
        ldr     r2, [r10, #SC_HEAD]
        sub     r9, r9, r2
        ldr     r2, [r10, #SC_MASK]
        and     r9, r9, r2
1:      cmp     r6, r8
        bhi     3f
        sub     r2, r6, #1                @ (D2 = SC + SC_SIZE + (core-1) * D2_SIZE)
        add     r2, r10, r2, lsl #D2_SHIFT
        add     r2, r2, #SC_SIZE
        ldr     r2, [r2, #D2_FAULT]
        cmp     r2, #0                    @ stopped for good
        bne     2f
        add     r7, r10, r6
        ldrb    r2, [r7, #SC_PREB]        @ asked already: it takes one
        cmp     r2, #0
        subne   r9, r9, #1
        bne     2f
        add     r2, r10, r6, lsl #2
        ldr     r3, [r2, #SC_BUSY]        @ idle: so does this one
        cmp     r3, #0
        subeq   r9, r9, #1
        beq     2f
        ldr     r2, [r2, #SC_CUR]
        cmp     r2, #0
        beq     2f
        ldr     r3, [r2, #T_PRIO]
        cmp     r3, r4
        movlt   r4, r3
        movlt   r5, r6
2:      add     r6, r6, #1
        b       1b
3:      cmp     r9, #0
        ble     9f
        cmp     r5, #0
        ldrne   r0, [r10, #SC_DBDEV]
        cmpne   r0, #0
        beq     9f
        add     r7, r10, r5
        mov     r1, #1
        strb    r1, [r7, #SC_PREB]
        ldr     r2, [r10, #SC_PREN]
        add     r2, r2, #1
        str     r2, [r10, #SC_PREN]
        dsb
        lsl     r1, r1, r5
        DBRING
9:      pop     {r0, r1, r4-r9, r12, pc}

@ r0 = TCB onto the back of the queue (lock held). Corrupts r2, r3.
sc_pushq:
        ldr     r2, [r0, #T_SUSP]         @ suspended (level 6): kept off the
        cmp     r2, #0                    @ queue until MWC_ThreadResume
        movne   r2, #8
        strne   r2, [r0, #T_STATE]
        bxne    lr
        RDCNT   r2, r3                    @ (b74) when queued, and whether a
        bic     r2, r2, #1                @ worker was idle then (for the
        ldr     r3, [r10, #SC_BUSY+4]     @ start-latency figures)
        cmp     r3, #0
        .ifndef PLAT_TI                   @ (a Titanium has the one worker)
        ldrne   r3, [r10, #SC_BUSY+8]
        cmpne   r3, #0
        ldrne   r3, [r10, #SC_BUSY+12]
        cmpne   r3, #0
        .endif
        orreq   r2, r2, #1
        str     r2, [r0, #T_PUSHT]
        ldr     r2, [r10, #SC_TAIL]
        add     r3, r10, #SC_Q
        str     r0, [r3, r2, lsl #2]
        add     r2, r2, #1
        ldr     r3, [r10, #SC_MASK]
        and     r2, r2, r3
        str     r2, [r10, #SC_TAIL]
        ldr     r2, [r10, #SC_PUSHES]
        add     r2, r2, #1
        str     r2, [r10, #SC_PUSHES]
        dsb                               @ (0.33) idle workers may be asleep
        sev                               @ without the timer's events
        .ifdef  DOORBELL_WFI              @ (b65) and workers in WFI: their
        ldr     r2, [r10, #SC_WFIB]       @ doorbells, SGI 0 straight to the
        cmp     r2, #0                    @ GIC (GICD_SGIR), as the HAL's
        bxeq    lr                        @ doorbell device does
        push    {r0, r1, r12, lr}         @ (b76) one core: the thread's own
        ldr     r3, [r0, #T_LAST]         @ if it sleeps (the queue leaves a
        sub     r1, r3, #1                @ thread for its own idle core), else
        cmp     r1, #2                    @ the first that sleeps
        bhi     .Lpk_any
        add     r1, r10, r3
        ldrb    r1, [r1, #SC_WFIB]
        cmp     r1, #0
        bne     .Lpk_go
.Lpk_any:
        mov     r3, #1
.Lpk_l: add     r1, r10, r3
        ldrb    r1, [r1, #SC_WFIB]
        cmp     r1, #0
        bne     .Lpk_go
        add     r3, r3, #1
        cmp     r3, #3
        bls     .Lpk_l
        b       .Lpk_9
.Lpk_go:
        add     r1, r10, r3               @ rung: the next push picks another
        mov     r2, #0
        strb    r2, [r1, #SC_WFIB]
        mov     r2, #1
        lsl     r1, r2, r3
        ldr     r0, [r10, #SC_DBDEV]
        DBRING                            @ (b111: A9 straight to GICD_SGIR, with NSATT;
                                          @ b65's write lacked it, b75-b110 used the HAL)
.Lpk_9:
        pop     {r0, r1, r12, lr}
        .endif
        bx      lr
@ Wake up to r1 threads sleeping on address r0 (lock held) -> r0 woken.
@ (b124) r2 = the waker's task: below 512 MB every task has its own memory
@ at the same addresses, so only its threads (another copy of a program
@ sleeps at the same address: its thread was woken, and the right one slept
@ on). 0, or from 512 MB up: any task's. Corrupts r1-r6.
sc_wake:
        push    {r7-r9, r11, lr}
        mov     r6, #0
        mov     r7, r0
        mov     r11, r2
        cmp     r7, #0x20000000
        movhs   r11, #0
        cmp     r1, #4
        bhi     10f
@ (b118) A few: the highest priority first, and of those the one that has
@ waited longest (the list has the newest first, so the last one found).
@ Before, the newest was woken, whatever its priority.
        mov     r8, r1
1:      cmp     r6, r8
        bhs     3f
        mov     r9, #0                    @ the link word of the best so far
        mov     r3, #0x80000000
        add     r4, r10, #SC_WAITHEAD
2:      ldr     r5, [r4]
        cmp     r5, #0
        beq     22f
        ldr     r2, [r5, #T_WADDR]
        cmp     r2, r7
        bne     21f
        cmp     r11, #0                   @ (b124)
        ldrne   r2, [r5, #T_TASK]
        cmpne   r2, r11
        bne     21f
        ldr     r2, [r5, #T_PRIO]
        cmp     r2, r3
        movge   r3, r2
        movge   r9, r4
21:     add     r4, r5, #T_NEXT
        b       2b
22:     cmp     r9, #0
        beq     3f
        ldr     r5, [r9]
        ldr     r2, [r5, #T_NEXT]
        str     r2, [r9]
        mov     r2, #0
        str     r2, [r5, #T_STATE]
        mov     r0, r5
        bl      sc_push
        add     r6, r6, #1
        b       1b
@ Many (a broadcast): all in one pass; the queue sorts them out.
10:     add     r4, r10, #SC_WAITHEAD     @ r4 = the link word
11:     cmp     r6, r1
        bhs     3f
        ldr     r5, [r4]
        cmp     r5, #0
        beq     3f
        ldr     r2, [r5, #T_WADDR]
        cmp     r2, r7
        addne   r4, r5, #T_NEXT
        bne     11b
        cmp     r11, #0                   @ (b124)
        ldrne   r2, [r5, #T_TASK]
        cmpne   r2, r11
        addne   r4, r5, #T_NEXT
        bne     11b
        ldr     r2, [r5, #T_NEXT]
        str     r2, [r4]
        mov     r2, #0
        str     r2, [r5, #T_STATE]
        mov     r0, r5
        bl      sc_push
        add     r6, r6, #1
        b       11b
3:      ldr     r2, [r10, #SC_WAKES]
        add     r2, r2, r6
        str     r2, [r10, #SC_WAKES]
        mov     r0, r6
        pop     {r7-r9, r11, pc}
@ Thread r0 has ended with state r1 (3 finished, 4 killed, 5 faulted): count
@ it and wake anyone waiting on its state word (lock held). Corrupts r0-r6.
sc_reap:
        push    {lr}
        str     r1, [r0, #T_STATE]
        ldr     r2, [r10, #SC_LIVE]
        subs    r2, r2, #1
        str     r2, [r10, #SC_LIVE]
        streq   r2, [r10, #SC_PRIOS]      @ (b118) no thread left, no priorities
        cmp     r1, #3
        addeq   r3, r10, #SC_DONE
        cmp     r1, #4
        addeq   r3, r10, #SC_KILLS
        cmp     r1, #5
        addeq   r3, r10, #SC_FAULTS
        ldr     r2, [r3]
        add     r2, r2, #1
        str     r2, [r3]
        ldr     r2, [r0, #T_TASK]
        ldr     r3, [r2, #TK_THREADS]
        sub     r3, r3, #1
        str     r3, [r2, #TK_THREADS]
        add     r0, r0, #T_STATE
        mvn     r1, #0
        mov     r2, #0                    @ (b124: the RMA's: any task)
        bl      sc_wake
        pop     {pc}
@ Take TCB r0 off the run queue if it's there (lock held). r0 = 1 if it was.
@ Corrupts r1-r3.
sc_qremove:
        push    {r4-r6}
        ldr     r2, [r10, #SC_HEAD]
        ldr     r3, [r10, #SC_TAIL]
        ldr     r6, [r10, #SC_MASK]
        add     r4, r10, #SC_Q
1:      cmp     r2, r3
        beq     8f
        ldr     r5, [r4, r2, lsl #2]
        cmp     r5, r0
        beq     2f
        add     r2, r2, #1
        and     r2, r2, r6
        b       1b
2:      add     r5, r2, #1
        and     r5, r5, r6
        cmp     r5, r3
        beq     3f
        ldr     r1, [r4, r5, lsl #2]
        str     r1, [r4, r2, lsl #2]
        mov     r2, r5
        b       2b
3:      str     r2, [r10, #SC_TAIL]
        mov     r0, #1
        pop     {r4-r6}
        bx      lr
8:      mov     r0, #0
        pop     {r4-r6}
        bx      lr
@ Take TCB r0 off the futex wait list (lock held). Corrupts r2, r3.
sc_unlink_wait:
        add     r2, r10, #SC_WAITHEAD
1:      ldr     r3, [r2]
        cmp     r3, #0
        bxeq    lr
        cmp     r3, r0
        addne   r2, r3, #T_NEXT
        bne     1b
        ldr     r3, [r0, #T_NEXT]
        str     r3, [r2]
        bx      lr
@ Take TCB r0 off the list waiting for core 0 (lock held). Corrupts r1-r3.
sc_unlink_fwd:
        push    {r4}
        add     r2, r10, #SC_FWDHEAD
        mov     r4, #0
1:      ldr     r3, [r2]
        cmp     r3, #0
        beq     9f
        cmp     r3, r0
        movne   r4, r3
        addne   r2, r3, #T_NEXT
        bne     1b
        ldr     r3, [r0, #T_NEXT]
        str     r3, [r2]
        ldr     r1, [r10, #SC_FWDTAIL]
        cmp     r1, r0
        streq   r4, [r10, #SC_FWDTAIL]
9:      pop     {r4}
        bx      lr

@ Wake the futex waiters whose deadline has passed (lock held): they return
@ 4. Recomputes the earliest deadline. Keeps r4-r12.
sc_expire:
        push    {r4-r9, lr}
        ldr     r4, [r10, #SC_NDLLO]
        ldr     r5, [r10, #SC_NDLHI]
        orrs    r0, r4, r5
        beq     9f
        RDCNT    r6, r7       @ now
        subs    r0, r6, r4
        sbcs    r0, r7, r5
        blo     9f
        mov     r8, #0                    @ the next earliest
        mov     r9, #0
        add     r4, r10, #SC_WAITHEAD
1:      ldr     r5, [r4]
        cmp     r5, #0
        beq     8f
        ldr     r0, [r5, #T_DLLO]
        ldr     r1, [r5, #T_DLHI]
        orrs    r2, r0, r1
        beq     3f
        subs    r2, r6, r0
        sbcs    r2, r7, r1
        bhs     2f
        orrs    r2, r8, r9                @ still waiting: the earliest?
        beq     21f
        subs    r2, r0, r8
        sbcs    r2, r1, r9
        bhs     3f
21:     mov     r8, r0
        mov     r9, r1
3:      add     r4, r5, #T_NEXT
        b       1b
2:      ldr     r0, [r5, #T_NEXT]         @ passed: off the list, returns 4
        str     r0, [r4]
        mov     r0, #4
        str     r0, [r5, #T_CTX+0]
        mov     r0, #0
        str     r0, [r5, #T_DLLO]
        str     r0, [r5, #T_DLHI]
        str     r0, [r5, #T_STATE]
        mov     r0, r5
        bl      sc_push
        ldr     r0, [r10, #SC_TIMEOUTS]
        add     r0, r0, #1
        str     r0, [r10, #SC_TIMEOUTS]
        b       1b
8:      str     r8, [r10, #SC_NDLLO]
        str     r9, [r10, #SC_NDLHI]
        dsb                               @ (0.33)
        sev
9:      pop     {r4-r9, pc}
