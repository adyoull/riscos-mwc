@ MWC, final.s: stopping the module.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ Finalisation
mod_final:
        push    {r7-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     9f
        .ifdef PLAT_TI
        @ Keep the reset service installed for the lifetime of core 1.
        ldr     r0, [r11, #MW_SC]
        cmp     r0, #0
        adrlne  r0, e_ti_kill
        bne     8f
        .endif
        @ (b118) every reason to refuse comes first, before anything is
        @ undone: a refused RMKill or RMLoad used to leave the clock cap off
        @ with the threads still running.
        ldr     r0, [r11, #MW_TASKS]      @ a task still has our exit handler
        cmp     r0, #0
        beq     1f
        ldr     r0, [sp, #12]
        cmp     r0, #0
        adrleq  r0, e_inuse
        beq     8f
        bl      live_tasks                @ (0.11) fatal too (RMKill, RMLoad over
        cmp     r0, #0                    @ us): a live task's exit handler and
        beq     1f                        @ r12 point into this module and its
        adrl    r0, e_inuse               @ record, so it would crash at its exit
        b       8f
1:      ldr     r10, [r11, #MW_SC]        @ what threads are left (of tasks that
        cmp     r10, #0                   @ have gone): stopped, and off the cores
        beq     12f
        mov     r0, #0
        mov     r1, #0
        bl      kill_some
        mov     r0, #0
        bl      wait_idle
        cmp     r0, #0                    @ (b118) a worker still runs one: refuse,
        adrlne  r0, e_stuck               @ fatal or not, rather than free the
        bne     8f                        @ memory it's using
12:     bl      watch_free                @ (b96)
        ldr     r0, [r11, #MW_HDEPTH]     @ (b126) a move that never ended: let
        cmp     r0, #0                    @ go, or the next MWC finds the hold
        blne    lost_release
        .ifdef  PLAT_A9
        adrl    r0, cap_auto              @ (1.06) not yet run: drop it
        mov     r1, r11
        swi     XOS_RemoveCallBack
        bl      cap_final                 @ (b103) clock and Portable back first
        bl      volt_final                @ (b118) and *MWCVoltage's raise
        .endif
        bl      hist_off                  @ (b97)
        ldr     r0, [r11, #MW_TASK]       @ (0.47b) MWC's own task
        cmp     r0, #0
        ble     11f
        movw    r1, #0x4154
        movt    r1, #0x4B53
        swi     0x600DD                   @ XWimp_CloseDown
        mov     r0, #0
        str     r0, [r11, #MW_TASK]
11:     mov     r0, #0                    @ (0.47) MWC$Version etc. go
        bl      mwc_vars
        bl      wd_off                    @ (0.42) core 0's counter access is
                                          @ left on: a program that decided to
                                          @ read it must not trap after we go                    @ (0.25) before the workers' blocks go
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     5f
        bl      free_all
5:      ldr     r0, [r11, #MW_UPCV]       @ (0.19)
        cmp     r0, #0
        beq     52f
        mov     r0, #0x1D
        adrl    r1, upc_h
        mov     r2, r11
        swi     XOS_Release
        mov     r0, #0
        str     r0, [r11, #MW_UPCV]
52:     ldr     r0, [r11, #MW_TICKV]      @ (b73)
        cmp     r0, #0
        beq     54f
        mov     r0, #0x1C
        adrl    r1, tick_h
        mov     r2, r11
        swi     XOS_Release
        mov     r0, #0
        str     r0, [r11, #MW_TICKV]
54:     adrl    r0, smp_tick              @ (0.13) the pc sampler
        mov     r1, r11
        swi     XOS_RemoveTickerEvent
        mov     r2, #8                    @ (0.35) every one there is, whatever
53:     adrl    r0, hub_after             @ DEFER and CBPEND say (two can be
        mov     r1, r11                   @ queued)
        swi     XOS_RemoveTickerEvent
        subs    r2, r2, #1
        bne     53b
        adrl    r0, lost_cb               @ (b126) (one at most)
        mov     r1, r11
        swi     XOS_RemoveCallBack
        mov     r2, #8
51:     adrl    r0, hub_cb
        mov     r1, r11
        swi     XOS_RemoveCallBack
        bvs     6f
        subs    r2, r2, #1
        bne     51b
6:      bl      boost_off                 @ (b78)
        ldr     r0, [r11, #MW_CLAIMED]
        cmp     r0, #0
        beq     7f
        ldr     r0, [r11, #MW_DEV0]
        bic     r0, r0, #0x80000000
        mov     r8, #0
        mov     r9, #2                    @ HAL_IRQDisable
        swi     XOS_Hardware
        ldr     r0, [r11, #MW_DEV0]
        adrl    r1, hub_irq
        mov     r2, r11
        swi     XOS_ReleaseDeviceVector
7:      bl      filter_off
        mov     r0, #5
        ldr     r1, [r11, #MW_LAZY]
        swi     XOS_AMBControl
        add     r3, r11, #MW_EXT          @ (b108) the scratch page
        mov     r0, #0
        str     r0, [r3, #EX_SCR]
        ldr     r2, [r3, #EX_SCRRAW]
        str     r0, [r3, #EX_SCRRAW]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        add     r3, r11, #MW_EXT          @ (b132) the page map
        mov     r0, #0
        ldr     r2, [r3, #EX_BM]
        str     r0, [r3, #EX_BM]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r11
        swi     XOS_Module
        ldr     r12, [sp, #20]
        mov     r0, #0
        str     r0, [r12]
9:      pop     {r7-r12, lr}
        CLRV
        mov     pc, lr
8:      pop     {r7-r12, lr}
        SETV
        mov     pc, lr

@ (0.11) How many of MWC's task records are for tasks still running: a
@ Wimp task TaskManager still knows, or (no Wimp handle) the program paged
@ in now. Keeps r4-r11.
live_tasks:
        push    {r4, r5, lr}
        ldr     r4, [r11, #MW_TASKS]
        mov     r5, #0
1:      cmp     r4, #0
        beq     8f
        ldr     r0, [r4, #TK_WIMP]
        cmp     r0, #0
        beq     2f
        swi     0x62680                   @ XTaskManager_TaskNameFromHandle
        addvc   r5, r5, #1
        b       3f
2:      bl      cur_id
        ldr     r1, [r4, #TK_ID]
        cmp     r0, r1
        beq     21f
        bl      env_task                  @ (b124) &8000 not mapped
        cmp     r0, r4
21:     addeq   r5, r5, #1
3:      ldr     r4, [r4, #TK_NEXT]
        b       1b
8:      mov     r0, r5
        CLRV
        pop     {r4, r5, pc}

@ Free every thread and task record (no thread may be on a core).
free_all:
        push    {r4, lr}
1:      ldr     r4, [r11, #MW_THREADS]
        cmp     r4, #0
        beq     2f
        mov     r0, r4
        bl      reap_left                 @ (b118)
        ldr     r0, [r4, #T_LINK]
        str     r0, [r11, #MW_THREADS]
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
        b       1b
2:      ldr     r4, [r11, #MW_TASKS]
        cmp     r4, #0
        beq     3f
        ldr     r0, [r4, #TK_NEXT]
        str     r0, [r11, #MW_TASKS]
        ldr     r0, [r4, #TK_TTB]         @ (b118) idle workers off its table
        bl      ttb_drop                  @ before it's freed, as free_task
        ldr     r2, [r4, #TK_BLOCK]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
        b       2b
3:      pop     {r4, pc}
