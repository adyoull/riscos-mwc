@ MWC, service.s: the service calls MWC answers.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ Service calls
mod_service:
        .ifdef  PLAT_TI
        teq     r1, #0x45                 @ Service_PreReset
        beq     ti_prereset
        .endif
        .ifdef  PLAT_A9
        teq     r1, #0x45                 @ (b72) PreReset: stop the workers
        beq     s_prereset
        .endif
        teq     r1, #0x2A                 @ NewApplication
        teqne   r1, #0x53                 @ WimpCloseDown
        teqne   r1, #0x8E                 @ PagesUnsafe
        teqne   r1, #0x8F                 @ PagesSafe
        teqne   r1, #0x4E                 @ MemoryMoved
        teqne   r1, #0x87                 @ FilterManagerInstalled
        teqne   r1, #0x88                 @ FilterManagerDying
        movne   pc, lr
        push    {r0-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     9f
        ldr     r10, [r11, #MW_SC]
        cmp     r1, #0x2A
        cmpne   r1, #0x53
        bne     1f
        bl      cur_id                    @ log it (r0 = cur_id; regs from the stack)
        ldr     r3, [r11, #MW_LOGN]
        and     r2, r3, #7
        add     r2, r11, r2, lsl #4
        add     r2, r2, #MW_LOG
        ldr     r1, [sp, #4]
        str     r1, [r2, #0]
        ldr     r1, [sp, #0]
        str     r1, [r2, #4]
        ldr     r1, [sp, #8]
        str     r1, [r2, #8]
        str     r0, [r2, #12]
        add     r3, r3, #1
        str     r3, [r11, #MW_LOGN]
        ldm     sp, {r0-r3}
1:      cmp     r1, #0x2A
        beq     s_newapp
        cmp     r1, #0x53
        beq     s_closedown
        cmp     r1, #0x8E
        beq     s_unsafe
        cmp     r1, #0x8F
        beq     s_safe
        cmp     r1, #0x4E
        beq     s_moved
        cmp     r1, #0x87
        beq     s_filter
        mov     r0, #0                    @ FilterManagerDying
        str     r0, [r11, #MW_FILTER]
        str     r0, [r11, #MW_PFILTER]
9:      pop     {r0-r12, pc}
s_filter:
        bl      filter_on
        b       9b

        .ifdef  PLAT_A9
@ (b72) Service_PreReset on the ARMX6: a restart there doesn't reset cores
@ 1-3, which went on running MWC's idle loop (its 1 ms timer) in memory the
@ new boot overwrote, and the machine hung at the splash screen. So: every
@ worker is told to stop (SC_RSTPARK and its doorbell), given up to 20 ms
@ to write out its caches and say so, then held in reset through the SRC
@ (SRC_SCR core 1-3 enable bits off), as Linux takes a core off line.
@ HAL_SMPStartup turns them on again when MWC next loads.
s_prereset:
        push    {r0-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     .Lpr9
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     .Lpr9
        adrl    r9, a9_srcva
        ldr     r9, [r9]
        cmp     r9, #0
        movne   r0, #0                    @ (b118) each worker says it has left
        strne   r0, [r9, #0x2C]           @ in the SRC's argument register for
        strne   r0, [r9, #0x34]           @ its core (GPR4, 6, 8), as Linux's
        strne   r0, [r9, #0x3C]           @ cores do: memory it writes with its
        dsb                               @ caches off could be missed here
        mov     r0, #1
        str     r0, [r10, #SC_RSTPARK]
        dsb
        sev
        adrl    r2, a9_gicdva             @ SGI 0 to cores 1-3
        ldr     r2, [r2]
        cmp     r2, #0
        movwne  r3, #0x8000               @ (b111) NSATT: group 1 (IRQ), where
        movtne  r3, #0x000E               @ the HAL puts every interrupt
        dsb
        strne   r3, [r2, #0xF00]
        cmp     r9, #0                    @ (no SRC: 20 ms, then on)
        bne     .Lpr0
        RDCNT   r4, r5
        ldr     r6, [r11, #MW_TPMS]
        mov     r7, #20
        mul     r6, r7, r6
.Lprw:  RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lprw
        b       .Lpr5
.Lpr0:  RDCNT   r4, r5                    @ (b118) up to 100 ms (20 before) for
        ldr     r6, [r11, #MW_TPMS]       @ them to say so
        add     r6, r6, r6, lsl #2        @ 5 ms
        lsl     r6, r6, #2                @ 20 ms
        add     r6, r6, r6, lsl #2        @ 100 ms
.Lpr1:  ldr     r8, [r11, #MW_NW]
        mov     r7, #1
.Lpr2:  cmp     r7, r8
        bhi     .Lpr4                     @ all of them
        add     r0, r9, r7, lsl #3
        ldr     r0, [r0, #0x24]           @ GPR(2 + 2 * core)
        movw    r1, #0x5041
        movt    r1, #0x4B52
        cmp     r0, r1
        bne     .Lpr3
        add     r7, r7, #1
        b       .Lpr2
.Lpr3:  RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lpr1
.Lpr4:  ldr     r0, [r9, #0]              @ SRC_SCR: held in reset
        bic     r0, r0, #0x01C00000       @ core 1, 2, 3 enable
        orr     r0, r0, #0x0001C000       @ (b118) and each core's own reset, as
        str     r0, [r9, #0]              @ Linux does when it takes one off
        dsb
        ldr     r0, [r9, #0]
        dsb
        mov     r0, #0                    @ the ROM finds these as after power on
        str     r0, [r9, #0x2C]
        str     r0, [r9, #0x34]
        str     r0, [r9, #0x3C]
        dsb
@ (b118) What MWC changed that a restart doesn't put back, as the ROM's own
@ start expects it: the clock and the regulators (the cap, *MWCVoltage),
@ and the L2's prefetch.
.Lpr5:  mrs     r8, cpsr
        cpsid   i
        ldr     r4, [r11, #MW_HIST]
        cmp     r4, #0
        beq     .Lpr6
        mov     r0, #0
        str     r0, [r10, #SC_CAPMODE]
        ldr     r0, [r10, #SC_CAPPED]
        cmp     r0, #0
        movne   r12, r11
        blne    cap_off
        mov     r0, #0
        str     r0, [r10, #SC_CAPPED]
        bl      volt_final
.Lpr6:  bl      l2pf_off
        msr     cpsr_c, r8
.Lpr9:  pop     {r0-r12, pc}
        .endif
s_moved:
        mov     r0, #1                    @ (b85) and again at the next serve
        str     r0, [r11, #MW_MOVEDP]
        bl      cur_id                    @ (b107, review) &8000 not mapped
        cmp     r0, #0                    @ (lazy swapping): if the Wimp task's
        bne     2f                        @ slot changed, mark its record (if it
        mov     r0, #5                    @ has threads) unchecked till refresh_if_changed
        swi     XWimp_ReadSysInfo         @ looks at it (pmv_class holds every
        movvs   r0, #0                    @ worker meanwhile). No Wimp: the
        ldr     r1, [r11, #MW_TASKS]      @ records made outside it (0). (Its
                                          @ slot's end changed, that is:
1:      cmp     r1, #0                    @ a move of other memory, or of the
        beq     2f                        @ slot's pages, changes nothing)
        ldr     r2, [r1, #TK_WIMP]
        cmp     r2, r0
        bne     4f
        ldr     r2, [r1, #TK_HOLD]        @ (review) not a parked parent (system,
        tst     r2, #1                    @ vfork): its child shares the handle
        bne     4f
        push    {r0}
        bl      app_limit                 @ (keeps r1-r3)
        ldr     r2, [r1, #TK_LIMIT]
        cmp     r0, r2
        beq     41f
        ldr     r2, [r1, #TK_PART]        @ (b132) larger than the table: only
        cmp     r0, r2                    @ grown, as grown_only's
        ldr     r2, [r1, #TK_STALE]
        bls     42f
        cmp     r2, #1
        movne   r2, #2
        b       43f
42:     mov     r2, #1
43:     str     r2, [r1, #TK_STALE]
41:     pop     {r0}
4:      ldr     r1, [r1, #TK_NEXT]
        b       1b
2:      bl      grown_only                @ (b122) growing: when it's done
        beq     9b
        add     r1, r11, #MW_EXT
        ldr     r4, [r11, #MW_INREF]      @ (b134, review) one inside another (our
        cmp     r4, #0                    @ own claim of RMA) leaves the outer one's;
        ldrne   r4, [r1, #EX_LZSV]        @ else 0, whatever an abort left there
        mov     r0, #1
        str     r0, [r1, #EX_LZSV]
        bl      refresh_if_changed        @ (keeps r4)
        add     r1, r11, #MW_EXT
        str     r4, [r1, #EX_LZSV]
        b       9b
s_newapp:                                 @ the application space is being reused
        ldr     r0, [r11, #MW_SERVING]    @ (b130) the last program ended inside a
        cmp     r0, #0                    @ served SWI? The next serve sees that
        blne    addcb_any                 @ and ends its thread (orphans)
        bl      cur_id
        mov     r4, r0                    @ (b132)
        cmp     r0, #0
        beq     .Lna2
        bl      find_task
        cmp     r0, #0
        beq     .Lna2                     @ (b132) not a page MWC knows: the records
.Lna3:                                    @ marked all the same (this was only for
                                          @ &8000 not mapped, so a program that
                                          @ crashed could leave its record for good)
        ldr     r1, [r0, #TK_HOLD]
        tst     r1, #1
        bne     9b                        @ parked by its owner (system/vfork): theirs
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        b       9b
.Lna2:  ldr     r1, [r11, #MW_TASKS]      @ (b130) no name for it. A plain program
        mov     r3, #1                    @ that ended without MWC's exit handler
.Lna5:  cmp     r1, #0                    @ (it put its own back) has left its
        beq     .Lna6                     @ record, and this one may get its memory:
        ldr     r0, [r1, #TK_WIMP]        @ get_task and refresh_if_changed look
        ldr     r2, [r1, #TK_HOLD]
        and     r2, r2, #1                @ (not one parked by its owner)
        orrs    r0, r0, r2
        bne     .Lna7
        str     r3, [r1, #TK_NEW]
        str     r3, [r11, #MW_TASKNEW]    @ (free_dead, at the next serve)
        ldr     r2, [r1, #TK_DEAD]
        cmp     r2, #1
        bleq    addcb_any
        bl      tk_shed                   @ (b133) its table, if it has no thread
.Lna7:
        ldr     r1, [r1, #TK_NEXT]
        b       .Lna5
.Lna6:  cmp     r4, #0                    @ (b132) its page isn't any record's: no
        bne     9b                        @ more to do
        bl      env_task                  @ (b124) its exit handler names it (a
        cmp     r0, #0                    @ task kept past Wimp_CloseDown has no
        bne     .Lna3                     @ Wimp handle now)
        mov     r0, #5                    @ (b85) &8000 not mapped (lazy task
        swi     XWimp_ReadSysInfo         @ swapping): the record by the Wimp
        bvs     9b                        @ task now, as WimpCloseDown does (not
        cmp     r0, #0                    @ cur_idt: the slot is being replaced)
        beq     9b
        ldr     r1, [r11, #MW_TASKS]
.Lna4:  cmp     r1, #0
        beq     9b
        ldr     r2, [r1, #TK_WIMP]
        cmp     r2, r0
        movne   r2, r1
        ldrne   r1, [r2, #TK_NEXT]
        bne     .Lna4
        mov     r0, r1
        b       .Lna3
s_closedown:
        ldr     r4, [r11, #MW_TASK]       @ (0.47b) MWC's own task closing
        cmp     r4, r2
        moveq   r4, #0
        streq   r4, [r11, #MW_TASK]
        cmp     r0, #0
        bne     9b
        mov     r4, r2
        cmp     r4, #0
        beq     9b
        ldr     r0, [r11, #MW_HOLD]       @ (0.13) the task that has core 0?
        eor     r0, r0, r4
        movs    r0, r0, lsl #16
        moveq   r0, #1
        streq   r0, [r11, #MW_C0CLOSED]
        bl      c0_forget                 @ (r2: its core-0 time goes)
1:      bl      cur_id                    @ a task with no Wimp handle (a plain
        mov     r5, r0                    @ program) ends with the task paged in
        ldr     r0, [r11, #MW_TASKS]
2:      cmp     r0, #0
        beq     9b
        ldr     r1, [r0, #TK_WIMP]
        cmp     r1, r4
        beq     21f
        cmp     r1, #0
        bne     22f
        ldr     r1, [r0, #TK_ID]
        cmp     r1, r5
        cmpne   r5, #0
        beq     21f
22:     ldr     r0, [r0, #TK_NEXT]
        b       2b
21:     cmp     r5, #0                    @ (no task paged in: not that one)
        ldreq   r1, [r0, #TK_WIMP]
        cmpeq   r1, #0
        beq     22b
        ldr     r1, [r0, #TK_EXITSET]     @ (b88) the task calls Wimp_CloseDown
        cmp     r1, #0                    @ itself (r0 = 0) and goes on running:
        beq     23f                       @ on one core its threads would too,
        ldr     r1, [r0, #TK_ID]          @ till it exits (UnixLib's P125: a
        cmp     r5, #0                    @ thread ended holding its lock hung
        cmpne   r1, r5                    @ core 0). (b124: &8000 not mapped,
        bne     23f                       @ r5 = 0: the handler alone says.)
                                          @ So if MWC's exit handler is
        push    {r0}                      @ still the current one (it ends them
        mov     r0, #11                   @ at OS_Exit), keep the threads; it is
        mov     r1, #0                    @ a plain program from now on. Else
        mov     r2, #0                    @ (handler replaced) end them now, as
        mov     r3, #0                    @ before
        swi     XOS_ChangeEnvironment
        pop     {r0}
        bvs     23f
        adrl    r3, exit_h
        cmp     r1, r3
        cmpeq   r2, r0
        bne     23f
        mov     r1, #0
        str     r1, [r0, #TK_WIMP]
        ldr     r1, [r11, #MW_KEPTCD]
        add     r1, r1, #1
        str     r1, [r11, #MW_KEPTCD]
        b       22b
23:
        bl      stale_serve               @ (b118)
        ldr     r1, [r11, #MW_SERVING]    @ core 0 running one of its SWIs?
        cmp     r1, #0
        beq     3f
        ldr     r1, [r1, #T_TASK]
        cmp     r1, r0
        bne     3f
        mov     r1, #0                    @ then kill only
        bl      kill_some
        b       9b
3:      mov     r6, r0
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        ldr     r0, [r11, #MW_TASKS]      @ (b124) still listed (a core didn't
31:     cmp     r0, #0                    @ let go in 125 ms): on to the next,
        beq     1b                        @ not the same one again and again
        cmp     r0, r6
        beq     22b
        ldr     r0, [r0, #TK_NEXT]
        b       31b
s_unsafe:
        ldr     r0, [r11, #MW_UNSAFE]
        add     r0, r0, #1
        str     r0, [r11, #MW_UNSAFE]
        ldr     r0, [r11, #MW_HPAGES]     @ (0.43) what is being moved:
        add     r0, r0, r3                @ r2 = block (page, logical,
        str     r0, [r11, #MW_HPAGES]     @ physical), r3 = entries
        mov     r4, #0
1:      cmp     r4, r3
        bhs     3f
        add     r5, r4, r4, lsl #1
        add     r5, r2, r5, lsl #2
        ldr     r5, [r5, #4]              @ logical address
        cmn     r5, #1
        cmpne   r5, #0x1000               @ (b108, review) 'Nowhere' is &1000
        beq     11f
        cmp     r5, #0x20000000           @ (b87) or at 'Nowhere' (not
        bhs     12f                       @ really mapped there): counted as
        b       13f                       @ not mapped too
12:     ldr     r6, [r11, #MW_L1PT]
        lsr     r7, r5, #20
        ldr     r6, [r6, r7, lsl #2]
        and     r7, r6, #3
        cmp     r7, #0
        beq     11f
        cmp     r7, #1
        bne     13f
        ldr     r6, [r11, #MW_L2PT]
        lsr     r7, r5, #12
        ldr     r6, [r6, r7, lsl #2]
        tst     r6, #3
        bne     13f
11:     ldr     r6, [r11, #MW_HNONE]
        add     r6, r6, #1
        str     r6, [r11, #MW_HNONE]
        b       2f
13:
        cmp     r5, #0x20000000
        ldrlo   r6, [r11, #MW_HLOW]
        addlo   r6, r6, #1
        strlo   r6, [r11, #MW_HLOW]
2:      add     r4, r4, #1
        b       1b
3:      bl      lost_note                 @ (b126)
        add     r1, r11, #MW_EXT          @ (b109) every page cleaned unless
        mvn     r0, #0                    @ pmv_class finds which a private
        str     r0, [r1, #EX_FMASK]       @ table maps
        ldr     r0, [r11, #MW_HDEPTH]     @ (b107) hold only what has to be:
        add     r1, r0, #1                @ the outermost move of up to 4
        str     r1, [r11, #MW_HDEPTH]     @ pages, classified (pmv_class);
        cmp     r0, #0                    @ a nested one holds every worker
        bne     3f
        str     r0, [r11, #MW_HKIND]      @ (all workers unless shown otherwise)
        cmp     r3, #4
        bls     8f
3:      add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0BIG]
        add     r0, r0, #1
        str     r0, [r1, #EX_K0BIG]
        b       4f
8:      add     r1, r11, #MW_EXT          @ (b107) narrowing off: every
        ldr     r0, [r1, #EX_PHMODE]      @ worker, as before
        cmp     r0, #0
        beq     4f
        RDCNT   r4, r5                    @ (b109) timed
        bl      pmv_class
        str     r0, [r11, #MW_HKIND]
        push    {r0, r2, r3}
        RDCNT   r0, r1
        sub     r0, r0, r4
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TCLASS]
        add     r2, r2, r0
        str     r2, [r1, #EX_TCLASS]
        pop     {r0, r2, r3}
        cmp     r0, #1
        blo     4f                        @ 0: every worker, as before
        bhi     5f                        @ 2: no worker can reach the pages
        ldr     r0, [r11, #MW_HNARR]      @ 1: the tasks marked (TK_HOLD bit 2)
        add     r0, r0, #1
        str     r0, [r11, #MW_HNARR]
        RDCNT   r0, r1                    @ (b109) timed to Safe
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_TNH0]
        mov     r4, r0
        mvn     r0, #0                    @ (review) one wait for them all
        bl      wait_idle
        push    {r0, r2, r3}              @ (b109) the wait, timed
        RDCNT   r0, r1
        sub     r0, r0, r4
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TWAIT]
        add     r2, r2, r0
        str     r2, [r1, #EX_TWAIT]
        pop     {r0, r2, r3}
        cmp     r0, #0
        ldrne   r0, [r11, #MW_UNSTO]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_UNSTO]
        b       6f
5:      ldr     r0, [r11, #MW_HSKIP]
        add     r0, r0, #1
        str     r0, [r11, #MW_HSKIP]
        b       6f
4:      bl      hold_all
6:      ldr     r2, [sp, #8]              @ (b108) the threads are off the
        ldr     r3, [sp, #12]             @ cores: the pages out of every cache
        RDCNT   r4, r5                    @ (b109) timed
        bl      pmv_clean
        RDCNT   r0, r1
        sub     r0, r0, r4
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TCLU]
        add     r2, r2, r0
        str     r2, [r1, #EX_TCLU]
        b       9b
s_safe: ldr     r2, [sp, #8]
        ldr     r3, [sp, #12]
        ldr     r4, [sp, #16]
        RDCNT   r5, r6                    @ (b109) timed
        bl      pmv_reclean               @ (b108) keeps r1-r12
        RDCNT   r0, r1
        sub     r0, r0, r5
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r5, [r1, #EX_TCLS]
        add     r5, r5, r0
        str     r5, [r1, #EX_TCLS]
        ldr     r2, [sp, #8]              @ (r2-r4 as given)
        ldr     r3, [sp, #12]
        ldr     r4, [sp, #16]
        ldr     r0, [r11, #MW_HDEPTH]     @ (b107) the outermost move, and no
        cmp     r0, #1                    @ private table held its pages (nor
        ldreq   r0, [r11, #MW_HKIND]      @ could gain them: a new one made it
        cmpeq   r0, #2                    @ kind 0): nothing to patch, so no
        bne     1f                        @ table walk and no requeue of every
        ldr     r0, [r11, #MW_SAFE]       @ running thread (bump_gen); drop
        add     r0, r0, #1                @ translations as pages_safe's fast
        str     r0, [r11, #MW_SAFE]
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS   path does
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        A15TLB
        b       2f
1:      RDCNT   r5, r6                    @ (b109) timed
        bl      pages_safe_n
        RDCNT   r0, r1
        sub     r0, r0, r5
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r5, [r1, #EX_TPSAFE]
        add     r5, r5, r0
        str     r5, [r1, #EX_TPSAFE]
2:      ldr     r10, [r11, #MW_SC]
        ldr     r0, [r11, #MW_HDEPTH]     @ (b107) the outermost move ends:
        subs    r0, r0, #1                @ let go of what it held. (A Safe
        movmi   r0, #0                    @ with none outstanding, e.g. MWC
        str     r0, [r11, #MW_HDEPTH]     @ loaded mid-move, or an inner one:
        bne     .Lsf_all                  @ every worker's hold, as before)
        ldr     r1, [r11, #MW_HKIND]
        mov     r0, #0
        str     r0, [r11, #MW_HKIND]
        cmp     r1, #0
        beq     .Lsf_all
        cmp     r1, #1
        bne     5f
        bl      pmv_unmark
        RDCNT   r0, r1                    @ (b109) the narrowed hold's time
        add     r2, r11, #MW_EXT
        ldr     r3, [r2, #EX_TNH0]
        sub     r0, r0, r3
        T2US    r0, r0, r1, r11
        ldr     r1, [r2, #EX_TNH]
        add     r1, r1, r0
        str     r1, [r2, #EX_TNH]
        ldr     r1, [r2, #EX_TNHMAX]
        cmp     r0, r1
        strhi   r0, [r2, #EX_TNHMAX]
        b       5f
.Lsf_all:
        ldr     r0, [r10, #SC_HOLD]
        subs    r0, r0, #1
        movmi   r0, #0
        str     r0, [r10, #SC_HOLD]
        bne     5f                        @ (0.43) the hold ends: time it
        RDCNT    r1, r2
        ldr     r2, [r11, #MW_HOLDT0]
        sub     r1, r1, r2                @ ticks
        T2US    r1, r1, r2, r11           @ -> microseconds
        cmp     r2, #0                    @ (b65) flags as before b61
        ldr     r2, [r11, #MW_HOLDT]
        add     r2, r2, r1
        str     r2, [r11, #MW_HOLDT]
        ldr     r2, [r11, #MW_HOLDMAX]
        cmp     r1, r2
        strhi   r1, [r11, #MW_HOLDMAX]
5:      bl      bump_rel
        b       9b
