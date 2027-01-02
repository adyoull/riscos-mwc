@ MWC, pace.s: core 0: how much of its time the worker cores get, and its ticker.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ (level 8) Pause serving until the next centisecond tick. SVC mode, r11 = MW.
@ Corrupts r0-r2.
@ (b119) Core 0's own code then has a rest from us, from now: at least a
@ quarter of the time this callback served, 2.5 ms or more, 10 at most.
defer:  push    {r3, lr}
        ldr     r0, [r11, #MW_DEFER]
        cmp     r0, #0
        popne   {r3, pc}
        RDCNT   r0, r1
        ldr     r1, [r11, #MW_SRVST]
        sub     r1, r0, r1
        add     r2, r11, #MW_EXT
        str     r0, [r2, #EX_RESTT]
        mov     r0, #0
        str     r0, [r2, #EX_RTASK]
        ldr     r3, [r11, #MW_TPCS]
        lsr     r1, r1, #2
        cmp     r1, r3
        movhi   r1, r3
        cmp     r1, r3, lsr #2
        movlo   r1, r3, lsr #2
        str     r1, [r2, #EX_RESTN]
        mov     r0, #1
        str     r0, [r11, #MW_DEFER]
        ldr     r0, [r11, #MW_DEFERS]
        add     r0, r0, #1
        str     r0, [r11, #MW_DEFERS]
        ldr     r0, [r11, #MW_TICKV]      @ (b73) TickerV resumes it
        cmp     r0, #0
        popne   {r3, pc}
        mov     r0, #1
        adrl    r1, hub_after
        mov     r2, r11
        swi     XOS_CallAfter
        movvs   r0, #0                    @ (couldn't: ask for a callback now)
        strvs   r0, [r11, #MW_DEFER]
        blvs    addcb
        pop     {r3, pc}

@ (b119) A task (r2) is back from Wimp_Poll while serving is paused. If the
@ same task comes back twice within 0.3 ms, every task that wanted a turn has
@ had one and none had anything to do: end the rest now, not at the tick.
@ r11 = r12 = MW. Keeps every register.
idle_rnd:
        push    {r0-r4, lr}
        add     r4, r11, #MW_EXT
        RDCNT   r0, r1
        ldr     r3, [r4, #EX_RTASK]
        cmp     r3, r2
        beq     1f
        cmp     r3, #0
        streq   r2, [r4, #EX_RTASK]
        streq   r0, [r4, #EX_RTIME]
        b       9f
1:      ldr     r1, [r4, #EX_RTIME]
        str     r0, [r4, #EX_RTIME]
        sub     r0, r0, r1
        ldr     r1, [r11, #MW_TPCS]
        cmp     r0, r1, lsr #5
        bhs     9f
        ldr     r0, [r4, #EX_RIDLE]
        add     r0, r0, #1
        str     r0, [r4, #EX_RIDLE]
        bl      hub_after
9:      pop     {r0-r4, pc}

@ (b78) The ARMX6 drops the whole chip to its 'slow' CPU speed (324 MHz
@ against 1 GHz) once the desktop has idled a while: it sees core 0's
@ idling, not the workers' threads, which then ran 3 times slower. While a
@ worker has work, 'slow' is held at the 'fast' speed (Portable_Speed2 8);
@ the user's 'slow' goes back 1 s after the workers have none. From
@ smp_tick (core 0, every 2 cs, r12 = MW): the SWIs are made in a callback.
@ Keeps every register.
boost_tick:
        push    {r0-r4, lr}
        ldr     r0, [r12, #MW_BOOSTOK]
        cmp     r0, #0
        beq     .Lbt9
        ldr     r2, [r12, #MW_NOHOLD]     @ (b100) off: want the user's back
        cmp     r2, #0
        movne   r2, #0
        bne     .Lbt1
        ldr     r1, [r12, #MW_SC]
        ldr     r2, [r1, #SC_CAPMODE]     @ (b104) *MWCClockCap owns the clock:
        cmp     r2, #0                    @ the hold stands aside
        movne   r2, #0
        bne     .Lbt1
        ldr     r2, [r1, #SC_BUSY+4]
        ldr     r3, [r1, #SC_BUSY+8]
        orr     r2, r2, r3
        ldr     r3, [r1, #SC_BUSY+12]
        orr     r2, r2, r3
        ldr     r3, [r1, #SC_HEAD]
        ldr     r4, [r1, #SC_TAIL]
        cmp     r3, r4
        orrne   r2, r2, #1
        ldr     r3, [r1, #SC_FWDHEAD]     @ (b79) and threads waiting for
        orr     r2, r2, r3                @ core 0 to run a SWI for them, or
        ldr     r3, [r12, #MW_SERVING]    @ one it's running now: core 0
        orr     r2, r2, r3                @ serving them should be fast too
        ldr     r0, [r12, #MW_SMPTK]
        cmp     r2, #0
        strne   r0, [r12, #MW_BLAST]
        movne   r2, #1                    @ r2 = wanted
        bne     .Lbt1
        ldr     r2, [r12, #MW_BOOSTED]    @ idle: keep it until 1 s (50 ticks)
        ldr     r1, [r12, #MW_BLAST]
        sub     r1, r0, r1
        cmp     r1, #50
        movhs   r2, #0
.Lbt1:  ldr     r1, [r12, #MW_BOOSTED]
        cmp     r1, r2
        beq     .Lbt9
        ldr     r1, [r12, #MW_BPEND]
        cmp     r1, #0
        bne     .Lbt9
        str     r2, [r12, #MW_BWANT]
        mov     r1, #1
        str     r1, [r12, #MW_BPEND]
        mrs     r4, cpsr                  @ (ticker events: SVC, IRQs off)
        mrs     r3, spsr                  @ (b89) keep SPSR_svc, as addcb
        adrl    r0, boost_cb
        mov     r1, r12
        swi     XOS_AddCallBack
        movvs   r0, #0
        strvs   r0, [r12, #MW_BPEND]
        msr     spsr_cxsf, r3
        msr     cpsr_c, r4
.Lbt9:  pop     {r0-r4, pc}

@ (b78) The callback: hold 'slow' at 'fast', or put the user's back.
@ SVC, r12 = MW.
boost_cb:
        push    {r0-r4, lr}
        mov     r4, r12
        ldr     r3, [r4, #MW_BWANT]
        ldr     r0, [r4, #MW_BOOSTED]
        cmp     r0, r3
        beq     .Lbc8
        mov     r0, #9                    @ the indices now: r1 slow, r2 fast
        swi     0x62FCE
        bvs     .Lbc8
        cmp     r3, #0
        beq     .Lbc5
        cmp     r1, r2                    @ (b83) already 'fast' (someone else,
        mvneq   r1, #0                    @ e.g. Reel, holds it): nothing to
        str     r1, [r4, #MW_BSLOW]       @ set, nothing to put back (-1)
        beq     .Lbc7
        mov     r1, r2
        mov     r0, #8
        swi     0x62FCE
        bvs     .Lbc8
        mov     r0, #1                    @ (b100) logged: up
        bl      speed_log
.Lbc7:  mov     r0, #1
        str     r0, [r4, #MW_BOOSTED]
        ldr     r0, [r4, #MW_BOOSTN]
        add     r0, r0, #1
        str     r0, [r4, #MW_BOOSTN]
        b       .Lbc8
.Lbc5:  bl      boost_put                 @ (b83)
        mov     r0, #0
        str     r0, [r4, #MW_BOOSTED]
.Lbc8:  mov     r0, #0
        str     r0, [r4, #MW_BPEND]
        pop     {r0-r4, pc}

@ (b78) At the end: no callback left, and the user's 'slow' back. r11 = MW.
@ Keeps every register.
boost_off:
        push    {r0-r4, lr}
        mov     r3, #2
.Lbo1:  adrl    r0, boost_cb
        mov     r1, r11
        swi     XOS_RemoveCallBack
        bvs     .Lbo2
        subs    r3, r3, #1
        bne     .Lbo1
.Lbo2:  ldr     r0, [r11, #MW_BOOSTED]
        cmp     r0, #0
        beq     .Lbo9
        mov     r4, r11
        mov     r0, #9
        swi     0x62FCE
        blvc    boost_put
        mov     r0, #0
        str     r0, [r11, #MW_BOOSTED]
.Lbo9:  pop     {r0-r4, pc}

@ (b83) Put the user's 'slow' back: r1/r2 the indices now (Portable_Speed2
@ 9), r4 = MW. Not if MWC set nothing (-1), nor if 'slow' isn't 'fast' any
@ more: someone else changed it since (and owns it now). Corrupts r0-r2.
boost_put:
        push    {lr}
        ldr     r0, [r4, #MW_BSLOW]
        cmn     r0, #1
        beq     1f
        cmp     r1, r2
        bne     1f
        mov     r1, r0
        mov     r0, #8
        swi     0x62FCE
        movvc   r0, #2                    @ (b100) logged: back
        blvc    speed_log
1:      pop     {pc}

@ (b100) Log a CPU speed change MWC made into the history block (it goes on
@ while the history is frozen: compare its ticks with the freeze's).
@ r0 = 1 'slow' held at 'fast', 2 the user's 'slow' put back; r4 = MW.
@ Keeps every register.
speed_log:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        ldr     r3, [r4, #MW_HIST]
        cmp     r3, #0
        beq     9f
        mov     r2, r0
        mov     r0, #0                    @ the speed now (MHz)
        swi     0x62FCE
        movvs   r0, #0
        orr     r2, r2, r0, lsl #8
        cpsid   i
        ldr     r1, [r3, #HB_SPIDX]
        add     r0, r1, #1
        str     r0, [r3, #HB_SPIDX]
        and     r1, r1, #15
        add     r1, r3, r1, lsl #3
        ldr     r0, [r4, #MW_SMPTK]
        str     r0, [r1, #HB_SPLOG]
        str     r2, [r1, #HB_SPLOG+4]
        msr     cpsr_c, r5
9:      CLRV
        pop     {r0-r5, pc}

@ (b73) TickerV, every centisecond: if serving is paused and this 10 ms
@ window is (all but a quarter) over, resume it. Passes the call on; keeps
@ every register. r12 = MW.
tick_h: push    {r0, r1, lr}
        mov     r0, #1                    @ (b98) the interrupt history
        bl      hist_rec
        bl      lost_tick                 @ (b126)
        add     r1, r12, #MW_EXT          @ (b118) a file SWI left while
        ldr     r0, [r1, #EX_USBHELD]     @ USBDriver waited: ask again
        cmp     r0, #0
        beq     2f
        mov     r0, #0
        str     r0, [r1, #EX_USBHELD]
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
2:      add     r1, r12, #MW_EXT          @ (b134, review) a table left marked: a
        ldr     r0, [r1, #EX_ASK]         @ callback makes it, out of the service
        cmp     r0, #0                    @ call that couldn't
        beq     3f
        mov     r0, #0
        str     r0, [r1, #EX_ASK]
        push    {r11}
        mov     r11, r12
        bl      addcb_any
        pop     {r11}
3:
        ldr     r0, [r12, #MW_NODB]       @ (b93) no doorbell: serve from here
        cmp     r0, #0
        beq     1f
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
1:      ldr     r0, [r12, #MW_DEFER]
        cmp     r0, #0
        beq     .Ltk9
        RDCNT   r0, r1
        ldr     r1, [r12, #MW_WINST]
        sub     r0, r0, r1
        ldr     r1, [r12, #MW_TPCS]
        sub     r1, r1, r1, lsr #2
        cmp     r0, r1
        blo     .Ltk9
        RDCNT   r0, r1                    @ (b119) and core 0's rest (a tick due
        add     r1, r12, #MW_EXT          @ since the SWI ran comes in at once)
        ldr     r1, [r1, #EX_RESTT]
        sub     r0, r0, r1
        add     r1, r12, #MW_EXT
        ldr     r1, [r1, #EX_RESTN]
        cmp     r0, r1
        blhs    hub_after
.Ltk9:  pop     {r0, r1, lr}
        mov     pc, lr

@ (level 8) The ticker event after a pause: resume serving. IRQ or SVC
@ mode, r12 = MW; keeps every register.
hub_after:
        push    {r0-r3, r11, lr}
        mov     r11, r12
        mov     r0, #0
        str     r0, [r11, #MW_DEFER]
        str     r0, [r11, #MW_WINUSE]     @ a new window from this tick
        RDCNT    r0, r1
        str     r0, [r11, #MW_WINST]
        bl      addcb
        pop     {r0-r3, r11, pc}
