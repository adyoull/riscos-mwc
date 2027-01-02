@ MWC, tasks.s: core 0: stopping threads, and what is done when a program ends.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ Wait until no worker core runs a thread of task r0 (0: any thread; -1:
@ a thread of any task with TK_HOLD bit 2).
@ r0 = 0 when they're off, 1 after about 125 ms. Keeps r9-r11.
wait_idle:
        push    {r4-r8, r10, r12, lr}
        mov     r4, r0
        RDCNT    r5, r6       @ CNTVCT
        ldr     r7, [r11, #MW_FREQ]
        lsr     r7, r7, #3
        ldr     r10, [r11, #MW_SC]
        ldr     r12, [r11, #MW_IMG]       @ (0.35) take and drop the scheduler
        cmp     r12, #0                   @ lock: a worker that read the hold as
        beq     1f                        @ clear under it has now published
        mrs     r8, cpsr                  @ SC_CUR (review: hold/park race).
        cpsid   i                         @ (No image yet while moving cores
        WCALL   IMG_LOCK                  @ from an older MWC at load.)
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        cmp     r4, #0                    @ (b109) every worker (a full hold):
        beq     1f                        @ no doorbells, threads stop at their
                                          @ ticks (ringing every core for every
                                          @ move starved unrelated threads)
        mov     r8, #0                    @ (b109) the cores running a thread
        mov     r1, #1                    @ we wait for: their doorbells, so
61:     ldr     r2, [r11, #MW_NW]         @ it stops now, not at its next
        cmp     r1, r2                    @ tick (up to 1 ms)
        bhi     64f
        add     r3, r10, r1, lsl #2
        ldr     r3, [r3, #SC_CUR]
        cmp     r3, #0
        beq     63f
        cmp     r4, #0
        beq     62f
        ldr     r0, [r3, #T_TASK]
        cmn     r4, #1
        bne     65f
        ldr     r0, [r0, #TK_HOLD]
        tst     r0, #4
        bne     62f
        b       63f
65:     cmp     r0, r4
        bne     63f
62:     mov     r0, #1
        orr     r8, r8, r0, lsl r1
63:     add     r1, r1, #1
        b       61b
64:     cmp     r8, #0
        beq     1f
        ldr     r0, [r11, #MW_DB]
        cmp     r0, #0
        beq     1f
        dsb                               @ the hold is out before the ring
        mov     r1, r8
        DBRING
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_DBHOLD]
        add     r0, r0, #1
        str     r0, [r1, #EX_DBHOLD]
1:      dmb
        mov     r1, #1
2:      ldr     r2, [r11, #MW_NW]
        cmp     r1, r2
        bhi     8f
        add     r3, r10, r1, lsl #2
        ldr     r3, [r3, #SC_CUR]
        cmp     r3, #0
        beq     3f
        ldr     r0, [r11, #MW_WB]         @ (0.45) a core that stopped (an
        cmp     r0, #0                    @ exception in MWC) never goes idle:
        addne   r0, r0, #WH_D2            @ don't wait for it (r3 = SC_CUR,
        ldrne   r0, [r0, r1, lsl #2]      @ read once)
        cmpne   r0, #0
        ldrne   r0, [r0, #D2_FAULT]
        cmpne   r0, #0
        bne     3f
        cmp     r4, #0
        beq     5f
        ldr     r3, [r3, #T_TASK]
        cmn     r4, #1                    @ (b107) -1: any task with TK_HOLD
        bne     31f                       @ bit 2 (pages moving)
        ldr     r3, [r3, #TK_HOLD]
        tst     r3, #4
        bne     5f
        b       3f
31:     cmp     r3, r4
        beq     5f
3:      add     r1, r1, #1
        b       2b
5:      RDCNT    r0, r2
        sub     r0, r0, r5
        cmp     r0, r7
        blo     1b
        mov     r0, #1
        pop     {r4-r8, r10, r12, pc}
8:      dmb                               @ (b136) as wait_thr
        mov     r0, #0
        pop     {r4-r8, r10, r12, pc}

@ (b124) Wait until no core runs the one thread r0 (a TCB; wait_idle(0)
@ waited for every core to be idle: 125 ms, and an error, whenever another
@ thread was busy). Rings the core that has it. r0 = 0, or 1 after about
@ 125 ms. Keeps r4-r11.
wait_thr:
        push    {r4-r8, r10, r12, lr}
        mov     r4, r0
        RDCNT   r5, r6
        ldr     r7, [r11, #MW_FREQ]
        lsr     r7, r7, #3
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr                  @ (as wait_idle: a worker that chose it
        cpsid   i                         @ under the lock has said so)
        WCALL   IMG_LOCK
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        mov     r0, r4
        bl      ring_thr
1:      mov     r1, #1
2:      ldr     r2, [r11, #MW_NW]
        cmp     r1, r2
        bhi     8f
        add     r3, r10, r1, lsl #2
        ldr     r3, [r3, #SC_CUR]
        cmp     r3, r4
        bne     3f
        ldr     r0, [r11, #MW_WB]         @ (a core that stopped never lets go)
        cmp     r0, #0
        addne   r0, r0, #WH_D2
        ldrne   r0, [r0, r1, lsl #2]
        cmpne   r0, #0
        ldrne   r0, [r0, #D2_FAULT]
        cmpne   r0, #0
        beq     5f
3:      add     r1, r1, #1
        b       2b
5:      RDCNT   r0, r2
        sub     r0, r0, r5
        cmp     r0, r7
        blo     1b
        mov     r0, #1
        pop     {r4-r8, r10, r12, pc}
8:      dmb
        mov     r0, #0
        pop     {r4-r8, r10, r12, pc}

@ (b124) Ring the core that runs thread r0, if one does: it sees that the
@ thread is suspended or killed now, not at its next tick (up to 1 ms).
@ Not with the scheduler's lock held. Keeps r4-r12.
ring_thr:
        push    {r12, lr}
        mov     r1, #0
        ldr     r2, [r11, #MW_SC]
        ldr     r3, [r2, #SC_CUR+4]
        cmp     r3, r0
        orreq   r1, r1, #2
        ldr     r3, [r2, #SC_CUR+8]
        cmp     r3, r0
        orreq   r1, r1, #4
        ldr     r3, [r2, #SC_CUR+12]
        cmp     r3, r0
        orreq   r1, r1, #8
        ldr     r0, [r11, #MW_DB]
        cmp     r1, #0
        cmpne   r0, #0
        beq     9f
        dsb                               @ what it's to see is out first
        DBRING
9:      pop     {r12, pc}

@ Lock held, r10 = SC: stop TCB r0 (it's reaped here unless a core runs it,
@ which reaps it at its next tick or SWI). Keeps r4-r11.
kill_tcb:
        push    {r4-r6, lr}
        mov     r4, r0
        ldr     r1, [r4, #T_FLAGS]
        orr     r1, r1, #1
        str     r1, [r4, #T_FLAGS]
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #0
        beq     1f
        cmp     r1, #2
        beq     2f
        cmp     r1, #6
        beq     3f
        cmp     r1, #8                    @ suspended: on no core, in no list
        beq     9f
        pop     {r4-r6, pc}
1:      mov     r0, r4
        WCALL   IMG_QREM
        b       9f
2:      mov     r0, r4
        WCALL   IMG_UWAIT
        b       9f
3:      mov     r0, r4
        WCALL   IMG_UFWD
9:      mov     r0, r4
        mov     r1, #4
        WCALL   IMG_REAP
        pop     {r4-r6, pc}

@ Kill threads: r1 = one TCB, or (r1 = 0) all of task r0 (r0 = 0: every
@ thread). r0 = how many were live. Keeps r8-r11.
kill_some:
        push    {r4-r10, lr}
        mov     r5, r0
        mov     r6, r1
        mov     r7, #0
        ldr     r10, [r11, #MW_SC]
        mrs     r9, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r4, [r11, #MW_THREADS]
1:      cmp     r4, #0
        beq     8f
        cmp     r6, #0
        beq     2f
        cmp     r4, r6
        bne     7f
        b       3f
2:      cmp     r5, #0
        beq     3f
        ldr     r0, [r4, #T_TASK]
        cmp     r0, r5
        bne     7f
3:      ldr     r0, [r4, #T_STATE]
        cmp     r0, #3
        blo     5f
        cmp     r0, #6
        blo     7f
5:      mov     r0, r4
        bl      kill_tcb
        add     r7, r7, #1
7:      ldr     r4, [r4, #T_LINK]
        b       1b
8:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r9
        sev
        mov     r0, r7
        pop     {r4-r10, pc}

@ (b118) TCB r0 is about to be freed, on no core and in no list. If nothing
@ has reaped it (core 0 was running its SWI, which never came back: state 7),
@ do it now, or SC_LIVE would count it for ever: the clock cap would never
@ come off and one of the thread slots would be lost. Keeps every register.
reap_left:
        push    {r0-r10, r12, lr}
        ldr     r1, [r0, #T_STATE]
        cmp     r1, #3
        blo     1f
        cmp     r1, #5
        bls     9f                        @ finished, killed or faulted: counted
1:      mov     r9, r0
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     9f
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        mov     r0, r9
        mov     r1, #4
        WCALL   IMG_REAP
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
9:      pop     {r0-r10, r12, pc}

@ (b118) MW_SERVING names the thread whose SWI core 0 is running. If that SWI
@ never came back (the program ended inside it: an exception, OS_Exit), the
@ mark is stale: we're no deeper on the SVC stack than serve was (as serve's
@ own check). Forget it then. SVC mode. Keeps every register.
stale_serve:
        push    {r0, r1, lr}
        ldr     r0, [r11, #MW_SERVING]
        cmp     r0, #0
        beq     9f
        ldr     r1, [r11, #MW_INSRV]
        cmp     r1, #0
        beq     1f
        cmp     sp, r1
        blo     9f                        @ inside it: it's being served now
1:      bl      orphans                   @ (b130)
        bl      serve_over
9:      pop     {r0, r1, pc}
@ The serve is over, and what it had marked: a probe, a GPU wait's handler
@ it was in (upc_h). r11 = MW. Corrupts r0 (= 0).
serve_over:
        mov     r0, #0
        str     r0, [r11, #MW_SERVING]
        str     r0, [r11, #MW_INSRV]
        str     r0, [r11, #MW_PRBON]
        str     r0, [r11, #MW_PRBANY]
        str     r0, [r11, #MW_INUPC]
        str     r0, [r11, #MW_NOBLK]
        bx      lr

@ (b124) The task record whose exit handler is in the environment now, that
@ is the task paged in -> r0, or 0. cur_id can't tell when &8000 isn't mapped
@ (lazy task swapping). Keeps r1-r12.
env_task:
        push    {r1-r4, lr}
        mov     r0, #11
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        swi     XOS_ChangeEnvironment     @ read it
        bvs     8f
        adrl    r0, exit_h
        cmp     r1, r0
        bne     8f
        ldr     r0, [r11, #MW_TASKS]
1:      cmp     r0, #0
        beq     9f
        cmp     r0, r2
        beq     9f
        ldr     r0, [r0, #TK_NEXT]
        b       1b
8:      mov     r0, #0
9:      CLRV
        pop     {r1-r4, pc}

@ Free task r0: kill its threads, wait, free them, its table and the record.
@ Not while core 0 is running a SWI for one of its threads.
free_task:
        push    {r4-r6, lr}
        mov     r4, r0
        ldr     r0, [r11, #MW_SERVING]    @ (0.36) ended while one of its SWIs
        cmp     r0, #0                    @ was being served (it never came
        beq     1f                        @ back): that serve is over
        ldr     r0, [r0, #T_TASK]
        cmp     r0, r4
        bleq    serve_over                @ (b118: all of its marks)
1:      mov     r1, #0                    @ (0.45) its faults end its threads
        str     r1, [r4, #TK_FENTRY]      @ from now on: none handed over
        dmb                               @ while it goes
        mov     r0, r4                    @ (0.45) this task's threads only (r0
        bl      kill_some                 @ was 0 here, or another task: every
                                          @ thread of every task was killed)
        mov     r0, r4
        bl      wait_idle
        cmp     r0, #0                    @ (0.45) a core still runs one of its
        bne     8f                        @ threads after 125 ms: keep its TCBs
                                          @ and table (a leak, not a core running
                                          @ freed memory)
        ldr     r0, [r11, #MW_SERVING]
        cmp     r0, #0
        beq     1f
        ldr     r0, [r0, #T_TASK]
        cmp     r0, r4
        beq     8f                        @ core 0 is running one of its SWIs: leave it
1:      bl      task_clean                @ (b108) its pages out of the caches
        add     r5, r11, #MW_THREADS      @ free its threads
2:      ldr     r6, [r5]
        cmp     r6, #0
        beq     4f
        ldr     r0, [r6, #T_TASK]
        cmp     r0, r4
        addne   r5, r6, #T_LINK
        bne     2b
        mov     r0, r6
        bl      reap_left                 @ (b118)
        ldr     r0, [r6, #T_LINK]
        str     r0, [r5]
        mov     r0, #7
        mov     r2, r6
        swi     XOS_Module
        b       2b
4:      ldr     r0, [r11, #MW_HDEPTH]     @ (b109, review) a move under way:
        cmp     r0, #0                    @ its patch list may name this task's
        addne   r1, r11, #MW_EXT          @ table, freed below, so Safe walks
        movne   r0, #PLMAX+1              @ the tables that remain instead
        strne   r0, [r1, #EX_PLN]
        add     r5, r11, #MW_TASKS        @ unlink the record
5:      ldr     r6, [r5]
        cmp     r6, #0
        beq     6f
        cmp     r6, r4
        addne   r5, r6, #TK_NEXT
        bne     5b
        ldr     r0, [r4, #TK_NEXT]
        str     r0, [r5]
        add     r1, r11, #MW_EXT          @ (b132) its pages' bits are left over
        mov     r0, #1
        str     r0, [r1, #EX_BMD]
6:      ldr     r0, [r4, #TK_EXITSET]     @ our exit handler still in place? Put
        cmp     r0, #0                    @ the old one back (only possible while
        beq     65f                       @ the task is paged in: then it's this
        mov     r0, #11                   @ record's. b124: not by cur_id, 0 if
                                          @ &8000 isn't mapped: the handler was
                                          @ left, with its record freed)
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        swi     XOS_ChangeEnvironment
        bvs     65f
        adrl    r0, exit_h
        cmp     r1, r0
        cmpeq   r2, r4
        bne     65f
        mov     r0, #11
        ldr     r1, [r4, #TK_OLDEXIT]
        ldr     r2, [r4, #TK_OLDR12]
        mov     r3, #0
        swi     XOS_ChangeEnvironment
65:     ldr     r0, [r4, #TK_TTB]         @ (0.28) idle workers may still have
        bl      ttb_drop                  @ its table in TTBR0: off it first
        ldr     r2, [r4, #TK_BLOCK]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
8:      pop     {r4-r6, pc}

@ (0.28) Any worker whose TTBR0 is r0 (a task's private table, about to be
@ freed) goes back to the OS's table: it's idle (the task's threads are
@ gone), and its idle loop does that when asked. Wait for it up to 2 ms.
ttb_drop:
        push    {r0-r7, lr}
        mov     r7, r0
        cmp     r7, #0
        beq     9f
        ldr     r4, [r11, #MW_WB]
        cmp     r4, #0
        beq     9f
        mov     r6, #0                    @ asked
        .ifdef  DOORBELL_WFI
        mov     r2, #0
        .endif
        ldr     r5, [r11, #MW_NW]
        mov     r3, #1
1:      cmp     r3, r5
        bhi     2f
        add     r0, r4, #WH_D2
        ldr     r0, [r0, r3, lsl #2]
        ldr     r1, [r0, #D2_CURTTB]
        cmp     r1, r7
        moveq   r1, #1
        streq   r1, [r0, #D2_TTBDROP]
        addeq   r6, r6, #1
        .ifdef  DOORBELL_WFI
        moveq   r1, #1
        orreq   r2, r2, r1, lsl r3
        .endif
        add     r3, r3, #1
        b       1b
2:      cmp     r6, #0
        beq     9f
        ldr     r0, [r11, #MW_TTBDROP]
        add     r0, r0, r6
        str     r0, [r11, #MW_TTBDROP]
        dsb
        sev
        .ifdef  DOORBELL_WFI              @ (b118) asleep in WFI for up to 10 ms:
        mov     r1, r2                    @ their doorbells
        .ifdef  PLAT_TI
        ldr     r0, [r11, #MW_DB]         @ (ti_ring takes it in r0)
        .endif
        DBRING
        .endif
        RDCNT    r6, r1
        ldr     r2, [r11, #MW_TP2MS]      @ 2 ms
3:      mov     r3, #1                    @ all done?
4:      cmp     r3, r5
        bhi     9f
        add     r0, r4, #WH_D2
        ldr     r0, [r0, r3, lsl #2]
        ldr     r1, [r0, #D2_CURTTB]      @ (b124: not D2_TTBDROP, which a core
        cmp     r1, r7                    @ that took a thread didn't clear)
        beq     5f
        add     r3, r3, #1
        b       4b
5:      RDCNT    r0, r1
        sub     r0, r0, r6
        cmp     r0, r2
        blo     3b                        @ (b124: MW_ORPHAN was set here, for
                                          @ good; pmv_class sees for itself a
                                          @ worker on a table no task lists)
9:      pop     {r0-r7, pc}

@ Chain onto the current exit handler for task r0 (paged in now), unless
@ MWC's own handler is already the current one. A client's handler switching
@ (UnixLib's around vfork/system) can undo the chain; MWC_Resume and
@ MWC_Refresh redo it. Keeps r4-r11.
chain_exit:
        push    {r4, lr}
        mov     r4, r0
        mov     r0, #11
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        swi     XOS_ChangeEnvironment     @ read it
        bvs     9f
        adrl    r0, exit_h
        cmp     r1, r0
        cmpeq   r2, r4
        beq     9f                        @ already ours
        mov     r0, #11
        adrl    r1, exit_h
        mov     r2, r4
        mov     r3, #0
        swi     XOS_ChangeEnvironment
        strvc   r1, [r4, #TK_OLDEXIT]
        strvc   r2, [r4, #TK_OLDR12]
        movvc   r0, #1
        strvc   r0, [r4, #TK_EXITSET]
        ldrvc   r0, [r11, #MW_RECHAINS]
        addvc   r0, r0, #1
        strvc   r0, [r11, #MW_RECHAINS]
9:      CLRV
        pop     {r4, pc}

@ The exit handler MWC chains onto (user mode, r12 = the task record): stop
@ the task's threads, then go on to the handler it replaced.
exit_h: ldr     r4, [r12, #TK_OLDEXIT]
        ldr     r5, [r12, #TK_OLDR12]
        swi     (SWIBASE + 0x20000 + 11)  @ XMWC_TaskExit (puts the old handler back)
        mov     r12, r5
        mov     pc, r4

@ SC_REL++: a hold was released (idle cores look at the queue again). Corrupts r0, r1.
bump_rel:
        push    {r2, r3, r8, r10, r12, lr}
        ldr     r10, [r11, #MW_SC]
        dmb                               @ (0.35) the hold's clearing first,
        mrs     r8, cpsr                  @ and the count under the lock: pop
        cpsid   i                         @ bumps it too (review)
        ldr     r12, [r11, #MW_IMG]
        cmp     r12, #0
        beq     1f
        WCALL   IMG_LOCK
        ldr     r1, [r10, #SC_REL]
        add     r1, r1, #1
        str     r1, [r10, #SC_REL]
        WCALL   IMG_UNLOCK
        b       2f
1:      ldr     r1, [r10, #SC_REL]
        add     r1, r1, #1
        str     r1, [r10, #SC_REL]
2:      msr     cpsr_c, r8
        dsb
        sev
        pop     {r2, r3, r8, r10, r12, pc}

@ SC_GEN++ and invalidate every core's TLB (private tables changed).
bump_gen:
        ldr     r0, [r11, #MW_SC]
        ldr     r1, [r0, #SC_GEN]
        add     r1, r1, #1
        str     r1, [r0, #SC_GEN]
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        dsb
        isb
        A15TLB
        bx      lr
