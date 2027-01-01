@ MWC, filters.s: the Wimp filters, the time core 0 has for its threads, and MWC_ReadCore0.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

filter_on:
        push    {r0-r4, lr}
        ldr     r12, [r11, #MW_SWIFREG]
        cmp     r12, #0
        beq     9f
        ldr     r0, [r11, #MW_FILTER]
        cmp     r0, #0
        bne     9f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, filt
        mov     r2, r11
        mov     r3, #0
        mov     r4, #0
        swi     XOS_CallASWIR12
        movvc   r0, #1
        strvc   r0, [r11, #MW_FILTER]
9:      ldr     r12, [r11, #MW_SWIPREG]   @ and the pre-filter (core 0's time)
        cmp     r12, #0
        beq     8f
        ldr     r0, [r11, #MW_PFILTER]
        cmp     r0, #0
        bne     8f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, pfilt
        mov     r2, r11
        mov     r3, #0
        swi     XOS_CallASWIR12
        movvc   r0, #1
        strvc   r0, [r11, #MW_PFILTER]
8:      pop     {r0-r4, pc}

filter_off:
        push    {r0-r4, lr}
        ldr     r12, [r11, #MW_SWIFDEREG]
        cmp     r12, #0
        beq     9f
        ldr     r0, [r11, #MW_FILTER]
        cmp     r0, #0
        beq     9f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, filt
        mov     r2, r11
        mov     r3, #0
        mov     r4, #0
        swi     XOS_CallASWIR12
        mov     r0, #0
        str     r0, [r11, #MW_FILTER]
9:      ldr     r12, [r11, #MW_SWIPDEREG]
        cmp     r12, #0
        beq     8f
        ldr     r0, [r11, #MW_PFILTER]
        cmp     r0, #0
        beq     8f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, pfilt
        mov     r2, r11
        mov     r3, #0
        swi     XOS_CallASWIR12
        mov     r0, #0
        str     r0, [r11, #MW_PFILTER]
8:      pop     {r0-r4, pc}

@ The Wimp post-filter: called as any task gets control back from Wimp_Poll.
@ If threads of the task now paged in are waiting for core 0, serve them.
filt:   push    {r0-r3, r11, lr}
        mov     r11, r12
        ldr     r0, [r11, #MW_DEFER]      @ (b119) paused: is everyone idle?
        cmp     r0, #0
        blne    idle_rnd
        bl      addcb
        push    {r4-r6}                   @ core 0's time: task r2 runs from now
        add     r4, r11, #MW_C0
        RDCNT    r0, r1
        bl      c0_close
        ldr     r2, [sp, #20]             @ its handle (r2 at entry)
        str     r2, [r4, #C0_CUR]
        mov     r5, #0
        str     r5, [r11, #MW_C0CLOSED]
        str     r2, [r11, #MW_HOLD]       @ (0.13) for *MWCInfo and the sampler
        str     r0, [r11, #MW_HOLDLO]
        str     r1, [r11, #MW_HOLDHI]
        str     r0, [r4, #C0_STLO]
        str     r1, [r4, #C0_STHI]
        bl      c0_find
        ldr     r0, [r3, #12]
        add     r0, r0, #1
        str     r0, [r3, #12]
        pop     {r4-r6}
        pop     {r0-r3, r11, pc}

@ The Wimp pre-filter: a task (r2) calls Wimp_Poll, so its turn ends.
pfilt:  push    {r0-r6, lr}
        add     r4, r12, #MW_C0
        RDCNT    r0, r1
        bl      c0_close
        mov     r2, #0
        str     r2, [r4, #C0_CUR]
        str     r0, [r4, #C0_STLO]
        str     r1, [r4, #C0_STHI]
        str     r2, [r12, #MW_HOLD]       @ (0.13)
        ldr     r0, [r12, #MW_ANYDEAD]    @ (b130) the task paged in is calling
        cmp     r0, #0                    @ Wimp_Poll: if one of its SWIs crashed,
        beq     1f                        @ it got over it (free_dead)
        push    {r11}
        mov     r11, r12
        bl      env_task
        pop     {r11}
        cmp     r0, #0
        movne   r1, #0
        strne   r1, [r0, #TK_DEAD]
1:      pop     {r0-r6, pc}

@ r4 = C0, r0/r1 = the counter now: add the time since C0_ST to whoever
@ had core 0 (a task, or the Wimp). Corrupts r2, r3, r5, r6.
c0_close:
        push    {lr}
        ldr     r5, [r4, #C0_STLO]
        ldr     r6, [r4, #C0_STHI]
        orrs    r2, r5, r6
        beq     9f
        subs    r5, r0, r5
        sbc     r6, r1, r6
        ldr     r2, [r4, #C0_CUR]
        cmp     r2, #0
        addeq   r3, r4, #C0_IDLELO - 4    @ (so +4/+8 are the idle time)
        blne    c0_find
        ldr     r2, [r3, #4]
        adds    r2, r2, r5
        str     r2, [r3, #4]
        ldr     r2, [r3, #8]
        adc     r2, r2, r6
        str     r2, [r3, #8]
9:      pop     {pc}

@ r4 = C0, r2 = task handle -> r3 = its entry (made if new; when the table
@ is full the oldest slot is reused). Keeps everything else.
c0_find:
        push    {r0, r1, lr}
        ldr     r0, [r4, #C0_N]
        add     r3, r4, #C0_E
        mov     r1, #0
1:      cmp     r1, r0
        bhs     2f
        ldr     lr, [r3]
        cmp     lr, r2
        beq     9f
        add     r3, r3, #16
        add     r1, r1, #1
        b       1b
2:      cmp     r0, #C0_MAX
        addlo   r0, r0, #1
        strlo   r0, [r4, #C0_N]
        blo     3f
        ldr     r1, [r4, #C0_NEXT]
        add     r0, r1, #1
        and     r0, r0, #(C0_MAX - 1)
        str     r0, [r4, #C0_NEXT]
        add     r3, r4, #C0_E
        add     r3, r3, r1, lsl #4
3:      str     r2, [r3]
        mov     r0, #0
        str     r0, [r3, #4]
        str     r0, [r3, #8]
        str     r0, [r3, #12]
9:      pop     {r0, r1, pc}

@ A Wimp task (r2) has ended: forget its core-0 time (handles are reused).
@ Keeps every register.
c0_forget:
        push    {r0-r6, lr}
        add     r4, r11, #MW_C0
        ldr     r0, [r4, #C0_CUR]
        eor     r0, r0, r2
        lsls    r0, r0, #16
        bne     1f
        RDCNT    r0, r1       @ it was on core 0: close its turn
        bl      c0_close
        mov     r2, #0
        str     r2, [r4, #C0_CUR]
        str     r0, [r4, #C0_STLO]
        str     r1, [r4, #C0_STHI]
1:      ldr     r2, [sp, #8]
        ldr     r0, [r4, #C0_N]
        add     r3, r4, #C0_E
        mov     r1, #0
2:      cmp     r1, r0
        bhs     9f
        ldr     r5, [r3]
        eor     r5, r5, r2                @ (same slot: the filters may give
        lsls    r5, r5, #16               @ only the low half of the handle)
        addne   r3, r3, #16
        addne   r1, r1, #1
        bne     2b
        sub     r0, r0, #1                @ the last entry fills the gap
        str     r0, [r4, #C0_N]
        add     r5, r4, #C0_E
        add     r5, r5, r0, lsl #4
        ldmia   r5, {r1, r2, r6, lr}
        stmia   r3, {r1, r2, r6, lr}
        ldr     r1, [r4, #C0_NEXT]        @ (keep the reuse pointer in range)
        cmp     r1, r0
        movhs   r1, #0
        str     r1, [r4, #C0_NEXT]
9:      pop     {r0-r6, pc}

@ MWC_ReadCore0 (level 4): r0 buffer, r1 size -> r0 bytes needed (32 + 16
@ per entry). Words: 0 entries, 1 the task on core 0 now (0: the Wimp), 2/3
@ counter now, 4/5 the Wimp's and idle time, 6/7 when the current turn
@ began; from byte 32, per Wimp task: handle, time lo, hi, polls. Times
@ are counter ticks; add now - begun to the current one. Filled only when
@ big enough. Needs the FilterManager (else entries 0).
swi_core0:
        push    {r4-r6, lr}
        add     r4, r11, #MW_C0
        ldr     r5, [r4, #C0_N]
        mov     r6, #32
        add     r6, r6, r5, lsl #4
        cmp     r1, r6
        blo     8f
        str     r5, [r0, #0]
        ldr     r2, [r4, #C0_CUR]
        str     r2, [r0, #4]
        RDCNT    r2, r3
        str     r2, [r0, #8]
        str     r3, [r0, #12]
        ldr     r2, [r4, #C0_IDLELO]
        str     r2, [r0, #16]
        ldr     r2, [r4, #C0_IDLEHI]
        str     r2, [r0, #20]
        ldr     r2, [r4, #C0_STLO]
        str     r2, [r0, #24]
        ldr     r2, [r4, #C0_STHI]
        str     r2, [r0, #28]
        mov     r1, #0
        add     r3, r4, #C0_E
1:      cmp     r1, r5, lsl #4
        bhs     8f
        ldr     r2, [r3, r1]
        add     lr, r0, #32
        str     r2, [lr, r1]
        add     r1, r1, #4
        b       1b
8:      mov     r0, r6
        CLRV
        pop     {r4-r6, pc}
