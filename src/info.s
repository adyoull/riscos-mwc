@ MWC, info.s: *MWCInfo, and the ticker that runs every 2 cs.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ *Commands. r0 = tail, r1 = parameters, r12 = private word. Keep r7-r11.
cmd_info:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldr     r10, [r11, #MW_SC]
        cmp     r1, #0                    @ (0.40) *MWCInfo reset
        beq     1f
        ldrb    r1, [r0]
        orr     r1, r1, #0x20
        cmp     r1, #'r'
        bne     1f
        add     r1, r11, #MW_STABO
        add     r2, r11, #MW_KCTL0        @ (the table only)
        mov     r0, #0
2:      str     r0, [r1], #4
        cmp     r1, r2
        blo     2b
        add     r1, r11, #MW_KCTL0        @ (0.43) and the page-move holds
        add     r1, r1, #MW_HOLDN-MW_KCTL0
        add     r2, r11, #3840            @ (0.47b) MW_CLREND: not MWC's
        add     r2, r2, #MW_CLREND-3840   @ task's own words
3:      str     r0, [r1], #4
        cmp     r1, r2
        blo     3b
        add     r1, r11, #MW_LATSUM       @ (0.47) and the wait and core-0
        sub     r1, r1, #4                @ times (MW_LATN..MW_SRVMAX), with
        add     r2, r11, #MW_SRVMAX       @ (offsets split to be ARM
        add     r2, r2, #4                @ immediates)
4:      str     r0, [r1], #4              @ the longest's SWIs, so the whole
        cmp     r1, r2                    @ "waits for core 0" line restarts
        blo     4b                        @ with the table
        str     r0, [r11, #MW_LATMAXN]
        str     r0, [r11, #MW_SRVMAXN]
        add     r1, r11, #MW_EXT          @ (b107, review) and why page moves
        add     r2, r1, #EX_K0BIG+4       @ held every worker
        add     r1, r1, #EX_K0ORPH
5:      str     r0, [r1], #4
        cmp     r1, r2
        blo     5b
        str     r0, [r11, #MW_FREEN]      @ (b80) with "serving paused"
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_RIDLE]       @ (b119)
        str     r0, [r1, #EX_BMN]         @ (b132)
        str     r0, [r1, #EX_BMR]
        str     r0, [r1, #EX_GROWN]
        str     r0, [r1, #EX_SHED]
        str     r0, [r11, #MW_BOOSTN]     @ and the clock holds
        PS      "MWC: forwarded SWI table and page-move holds cleared"
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
1:      VER_INFO
        ldr     r0, [r11, #MW_NW]
        bl      pdec
        .ifdef  PLAT_A9
        PS      " worker cores, EPIT2 counter "
        .else
        PS      " worker cores, generic timer "
        .endif
        ldr     r0, [r11, #MW_FREQ]
        bl      pdec
        PS      " Hz, worker block &"
        ldr     r0, [r11, #MW_WB]
        bl      phex
        ldr     r0, [r11, #MW_REUSED]
        cmp     r0, #1
        bne     11f
        PS      " (cores started by an earlier load)"
11:     cmp     r0, #2
        bne     1f
        PS      " (cores moved here from an older MWC)"
1:      bl      pnl
        mov     r7, #1
2:      ldr     r0, [r11, #MW_WB]
        add     r0, r0, #WH_D2
        ldr     r8, [r0, r7, lsl #2]
        PS      "  core "
        mov     r0, r7
        bl      pdec
        add     r0, r10, #SC_CUR
        ldr     r0, [r0, r7, lsl #2]
        cmp     r0, #0
        beq     3f
        PS      ": running &"
        bl      phex
        b       4f
3:      PS      ": idle"
4:      PS      ", ticks "
        ldr     r0, [r8, #D2_TICKS]
        bl      pdec
        PS      " ("                      @ (0.47b)
        ldr     r0, [r8, #D2_FASTT]
        bl      pdec
        PS      " ran on)"
        PS      ", runs "
        ldr     r0, [r8, #D2_RUNS]
        bl      pdec
        PS      ", waits for work "
        ldr     r0, [r8, #D2_WFES]
        bl      pdec
        PS      ", queue looks "
        ldr     r0, [r8, #D2_POPS]
        bl      pdec
        PS      ", SWIs sent to core 0 "
        ldr     r0, [r8, #D2_FWDS]
        bl      pdec
        PS      " (monotonic time read here "  @ (b107)
        ldr     r0, [r8, #D2_MONON]
        bl      pdec
        PS      ")"
        PS      ", thread faults "
        ldr     r0, [r8, #D2_TFAULTS]
        bl      pdec
        PS      " (handed to the thread "
        ldr     r0, [r8, #D2_FDELIV]
        bl      pdec
        PS      ")"
        PS      ", other IRQs "
        ldr     r0, [r8, #D2_OTHER]
        bl      pdec
        .ifdef  DOORBELL_WFI
        PS      ", doorbells "            @ (b75)
        ldr     r0, [r8, #D2_DBW]
        bl      pdec
        .endif
        add     r9, r10, r7, lsl #4       @ (b74) start latency
        add     r9, r9, #SC_QW
        PS      "; starts with a worker idle "
        ldr     r0, [r9, #0]
        bl      pdec
        ldr     r1, [r9, #0]
        cmp     r1, #0
        beq     .Lqwp9
        PS      ", average "
        ldr     r1, [r9, #0]
        ldr     r0, [r9, #8]
        cmp     r0, #0
        ldr     r0, [r9, #4]
        mvnne   r0, #0
        DIVU    r0, r0, r1
        bl      ticks_us
        bl      pdec
        PS      " us, longest "
        ldr     r0, [r9, #12]
        bl      ticks_us
        bl      pdec
        PS      " us"
.Lqwp9:
        ldr     r0, [r8, #D2_FAULT]
        cmp     r0, #0
        beq     5f
        PS      ". CORE STOPPED: exception "
        bl      pdec
        PS      " at &"
        ldr     r0, [r8, #D2_F_LR]
        bl      phex
        PS      ", DFSR &"
        ldr     r0, [r8, #D2_DFSR]
        bl      phex
        PS      ", DFAR &"
        ldr     r0, [r8, #D2_DFAR]
        bl      phex
5:      bl      pnl
        add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     2b
        .ifdef  PLAT_TI
        bl      a15_info
        .endif
        PS      "  CPU clock: "           @ (b78)
        ldr     r0, [r11, #MW_BOOSTOK]
        cmp     r0, #0
        bne     .Lck1
        PS      "Portable_Speed2 not available"
        b       .Lck9
.Lck1:  PS      "'slow' held at 'fast' while workers had work "
        ldr     r0, [r11, #MW_BOOSTN]
        bl      pdec
        PS      " times; held now: "
        ldr     r0, [r11, #MW_BOOSTED]
        bl      pdec
.Lck9:  bl      pnl
        PS      "  threads: "
        ldr     r0, [r10, #SC_LIVE]
        bl      pdec
        PS      " live, "
        ldr     r0, [r11, #MW_CREATED]
        bl      pdec
        PS      " created, "
        ldr     r0, [r10, #SC_DONE]
        bl      pdec
        PS      " finished, "
        ldr     r0, [r10, #SC_KILLS]
        bl      pdec
        PS      " killed, "
        ldr     r0, [r10, #SC_FAULTS]
        bl      pdec
        PS      " faulted"
        ldr     r0, [r11, #MW_ERRN]       @ (b70)
        cmp     r0, #0
        beq     1f
        PS      "; MWC SWI errors "
        bl      pdec
        PS      " (last: SWI +"
        ldr     r0, [r11, #MW_ERRSWI]
        bl      pdec
        PS      ", error &"
        ldr     r0, [r11, #MW_ERRNUM]
        bl      phex
        PS      ")"
1:
        ldr     r0, [r11, #MW_TPRO0]      @ (b71)
        cmp     r0, #0
        beq     2f
        PS      "; core 0's TPIDRURO was &"
        bl      phex
        PS      " (cleared)"
2:
        .ifdef  PLAT_A9
        bl      pnl                       @ (b95)
        PS      "  Cortex-A9 errata bits (diagnostic register), before -> after:"
        push    {r4, r5}
        add     r4, r11, #4032
        add     r4, r4, #MW_DIAG-4032
        mov     r5, #0
3:      PS      " core "
        mov     r0, r5
        bl      pdec
        PS      " &"
        ldr     r0, [r4], #4
        bl      phex
        PS      " -> &"
        ldr     r0, [r4], #4
        bl      phex
        add     r5, r5, #1
        cmp     r5, #4
        blo     3b
        pop     {r4, r5}
        PS      "; SCU diagnostic (764369) &"
        ldr     r0, [r11, #MW_SCUD]
        bl      phex
        PS      " -> &"
        ldr     r0, [r11, #MW_SCUD+4]
        bl      phex
        PS      "; L2C-310 ID &"          @ (b113) its settings: AUX_CTRL (bits
        adrl    r0, a9_l2va               @ 28/29 data/instruction prefetch),
        ldr     r1, [r0]                  @ Prefetch Control (&F60: bit 30 double
        cmp     r1, #0                    @ linefill, 29/28 prefetch, 0-4 offset),
        beq     1f                        @ Power Control (&F80)
        ldr     r0, [r1, #0]
        bl      phex
        PS      " ctrl &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        ldr     r0, [r1, #0x100]
        bl      phex
        PS      " aux &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        ldr     r0, [r1, #0x104]
        bl      phex
        PS      " prefetch &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        add     r1, r1, #0xF00
        ldr     r0, [r1, #0x60]
        bl      phex
        PS      " power &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        add     r1, r1, #0xF00
        ldr     r0, [r1, #0x80]
        bl      phex
        PS      " (prefetch at load &"    @ (b115)
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L2PF0]
        bl      phex
        PS      " -> &"
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L2PF1]
        bl      phex
        PS      ")"
1:      PS      "; GPT_CR &"              @ (b110) WAITEN (bit 3): the clock counts in WAIT
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_GPTCR]
        bl      phex
        PS      " -> &"
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_GPTCR+4]
        bl      phex
        PS      "; CPU clock "            @ (b111) and the slices that follow it
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_ARMKHZ]
        mov     r1, #1000
        DIVU    r0, r0, r1
        bl      pdec
        PS      " MHz, slice "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_SLICE]
        cmp     r0, #0                    @ (none yet: the load's)
        ldreq   r0, [r11, #MW_PTFREQ]
        moveq   r1, #1000
        beq     1f
        bl      pdec
        b       2f
1:      DIVU    r0, r0, r1
        bl      pdec
2:
        PS      " ticks (measured at load "
        ldr     r0, [r11, #MW_PTFREQ]
        mov     r1, #1000
        DIVU    r0, r0, r1
        bl      pdec
        PS      "), changed "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_SLICEN]
        bl      pdec
        PS      " times"
        .endif
        bl      pnl
        bl      info_flog
        bl      info_c0
        PS      "  futex sleeps "
        ldr     r0, [r10, #SC_WAITS]
        bl      pdec
        PS      ", wakes "
        ldr     r0, [r10, #SC_WAKES]
        bl      pdec
        PS      ", timeouts "
        ldr     r0, [r10, #SC_TIMEOUTS]
        bl      pdec
        PS      "; waits not slept: word changed "  @ (0.37)
        ldr     r0, [r10, #SC_FWNE]
        bl      pdec
        PS      ", deadline passed "
        ldr     r0, [r10, #SC_FWPAST]
        bl      pdec
        PS      ", word unreadable "
        ldr     r0, [r10, #SC_FWBAD]
        bl      pdec
        PS      "; low threads stopped for higher ones "  @ (b118)
        ldr     r0, [r10, #SC_PREN]
        bl      pdec
        bl      pnl                       @ (0.39)
        PS      "  code syncs on workers (OS_SynchroniseCodeAreas): by address "
        ldr     r0, [r10, #SC_SYNCR]
        bl      pdec
        PS      ", whole asked for "
        ldr     r0, [r10, #SC_SYNCW]
        bl      pdec
        PS      ", range done whole "
        ldr     r0, [r10, #SC_SYNCX]
        bl      pdec
        bl      pnl
        PS      "  SWIs for core 0 "
        ldr     r0, [r10, #SC_FWDS]
        bl      pdec
        PS      ", served "
        ldr     r0, [r11, #MW_SERVED]
        bl      pdec
        PS      ", doorbells "
        ldr     r0, [r11, #MW_IRQS]
        bl      pdec
        PS      ", callbacks "
        ldr     r0, [r11, #MW_CBRUNS]
        bl      pdec
        PS      ", serving paused at the limit "
        ldr     r0, [r11, #MW_DEFERS]
        bl      pdec
        PS      " (ended early, core 0 idle: "
        add     r0, r11, #MW_EXT          @ (b119)
        ldr     r0, [r0, #EX_RIDLE]
        bl      pdec
        PS      "; serves with no limit, core 0's task waiting for its threads: "
        ldr     r0, [r11, #MW_FREEN]
        bl      pdec
        PS      ")"
        PS      ", file calls left while USB waited "
        add     r0, r11, #MW_EXT          @ (b118)
        ldr     r0, [r0, #EX_USBHC]
        bl      pdec
        PS      ", core-0 waits not slept for a callback "
        ldr     r0, [r11, #MW_C0WCB]
        bl      pdec
        PS      "; V3DRender GPU waits "
        ldr     r0, [r11, #MW_UPCN]
        bl      pdec
        PS      ", SWIs served inside them "
        ldr     r0, [r11, #MW_UPCSRV]
        bl      pdec
        PS      ", GPU waits left for later "
        ldr     r0, [r11, #MW_UPCSKIP]
        bl      pdec
        PS      " (GPU closes "
        ldr     r0, [r11, #MW_SKIPT]
        bl      pdec
        PS      ", sync-file waits "
        ldr     r0, [r11, #MW_SKIPR]
        bl      pdec
        PS      ", not readable "
        ldr     r0, [r11, #MW_SKIPA]
        bl      pdec
        PS      "; probed: done "
        ldr     r0, [r11, #MW_PRBN]
        bl      pdec
        PS      ", not done "
        ldr     r0, [r11, #MW_PRBD]
        bl      pdec
        PS      ")"
        ldr     r0, [r11, #MW_UPCV]
        cmp     r0, #0
        bne     7f
        PS      " (not on UpCallV)"
7:
        ldr     r0, [r11, #MW_FILTER]
        cmp     r0, #0
        bne     6f
        PS      " (no Wimp filter)"
6:      bl      pnl
        ldr     r5, [r11, #MW_INLOGN]     @ (0.24) the last SWIs served inside
        cmp     r5, #0                    @ GPU waits (SWI/r1), newest first
        beq     69f
        PS      "  served inside GPU waits, the last:"
        mov     r6, #8
        cmp     r5, #8
        movlo   r6, r5
68:     sub     r5, r5, #1
        and     r0, r5, #7
        add     r7, r11, r0, lsl #3
        add     r7, r7, #MW_INLOG-1024
        add     r7, r7, #1024
        PS      " &"
        ldr     r0, [r7]
        bl      phex
        PS      "/&"
        ldr     r0, [r7, #4]
        bl      phex
        subs    r6, r6, #1
        bne     68b
        bl      pnl
69:     bl      info_late
        PS      "  L1 caches cleaned on every core (b120): "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L1N]
        bl      pdec
        PS      " times, longest "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L1MAX]
        bl      pdec
        PS      " us; a worker didn't answer "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L1BAD]
        bl      pdec
        bl      pnl
        PS      "  waits for core 0: "        @ (0.16)
        ldr     r0, [r11, #MW_LATN]
        bl      pdec
        PS      ", average "
        ldr     r0, [r11, #MW_LATSUM]
        ldr     r1, [r11, #MW_LATN]
        cmp     r1, #0
        DIVUNE  r0, r0, r1
        bl      pdec
        PS      " us, longest "
        ldr     r0, [r11, #MW_LATMAX]
        bl      pdec
        PS      " us (SWI &"
        ldr     r0, [r11, #MW_LATMAXN]
        bl      phex
        PS      ", called from pc &"      @ (0.46a)
        ldr     r0, [r11, #MW_LATMAXPC]
        bl      phex
        PS      " lr &"
        ldr     r0, [r11, #MW_LATMAXLR]
        bl      phex
        PS      "); under 10 us "
        ldr     r0, [r11, #MW_LATB0]
        bl      pdec
        PS      ", 100 us "
        ldr     r0, [r11, #MW_LATB1]
        bl      pdec
        PS      ", 1 ms "
        ldr     r0, [r11, #MW_LATB2]
        bl      pdec
        PS      ", 10 ms "
        ldr     r0, [r11, #MW_LATB3]
        bl      pdec
        PS      ", longer "
        ldr     r0, [r11, #MW_LATB4]
        bl      pdec
        bl      pnl
        PS      "  core 0 ran them in average "
        ldr     r0, [r11, #MW_SRVSUM]
        ldr     r1, [r11, #MW_LATN]
        cmp     r1, #0
        DIVUNE  r0, r0, r1
        bl      pdec
        PS      " us, longest "
        ldr     r0, [r11, #MW_SRVMAX]
        bl      pdec
        PS      " us (SWI &"
        ldr     r0, [r11, #MW_SRVMAXN]
        bl      phex
        PS      "); doorbells with core 0 in user mode "
        ldr     r0, [r11, #MW_DBUSR]
        bl      pdec
        PS      ", elsewhere "
        ldr     r0, [r11, #MW_DBOTH]
        bl      pdec
        bl      pnl
        bl      info_swis                 @ (0.40)
        ldr     r0, [r11, #MW_WSN]        @ (0.16b)
        cmp     r0, #0
        beq     39f
        PS      "  core 0 while a forwarded SWI waited over 1 ms ("
        bl      pdec
        PS      " samples), the last:"
        bl      pnl
        ldr     r5, [r11, #MW_WSN]
        mov     r6, #4
        cmp     r5, #4
        movlo   r6, r5
31:     sub     r5, r5, #1
        and     r0, r5, #3
        add     r7, r11, r0, lsl #4
        add     r7, r7, #MW_WSMP
        PS      "    pc &"
        ldr     r0, [r7, #0]
        bl      phex
        PS      " mode &"
        ldr     r0, [r7, #4]
        and     r0, r0, #0xFF
        bl      phex
        ldr     r0, [r7, #0]
        bl      pmod
        PS      "; SWI &"
        ldr     r0, [r7, #12]
        bl      phex
        PS      " had waited "
        ldr     r0, [r7, #8]
        bl      pdec
        PS      " us"
        bl      pnl
        subs    r6, r6, #1
        bne     31b
39:
        PS      "  workers held for page moves (Service_PagesUnsafe to Safe): "
        ldr     r0, [r11, #MW_HOLDN]      @ (0.43)
        bl      pdec
        PS      " times, "
        ldr     r0, [r11, #MW_HOLDT]
        bl      pdec
        PS      " us in all, longest "
        ldr     r0, [r11, #MW_HOLDMAX]
        bl      pdec
        PS      " us; pages "
        ldr     r0, [r11, #MW_HPAGES]
        bl      pdec
        PS      " (mapped below 512 MB "
        ldr     r0, [r11, #MW_HLOW]
        bl      pdec
        PS      ", not mapped "
        ldr     r0, [r11, #MW_HNONE]
        bl      pdec
        PS      ")"
        bl      pnl
        PS      "  page moves (b107; narrowing "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_PHMODE]
        cmp     r0, #0
        bne     44f
        PS      "off, MWC$PageHold all at load: every worker held for every move): only the tasks that map them held "
        b       45f
44:     PS      "on, the default; MWC$PageHold all turns it off): only the tasks that map them held "
45:
        ldr     r0, [r11, #MW_HNARR]
        bl      pdec
        PS      ", no worker held (none can reach the pages) "
        ldr     r0, [r11, #MW_HSKIP]
        bl      pdec
        PS      ", made whole (new table meanwhile) "
        ldr     r0, [r11, #MW_HESC]
        bl      pdec
        PS      "; cleaned out of the caches first (b108) "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLN]
        bl      pdec
        PS      " (at 'Nowhere' "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLNOW]
        bl      pdec
        PS      ", not cleaned "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLFAIL]
        bl      pdec
        PS      "), again at Safe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLSAFE]
        bl      pdec
        PS      ", slot pages as threads ended "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLEXIT]
        bl      pdec
        PS      "; (b109) skipped (no private table maps them) "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLSKIP]
        bl      pdec
        PS      "; time cleaning at Unsafe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TCLU]
        bl      pdec
        PS      " us, at Safe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TCLS]
        bl      pdec
        PS      " us; narrowed holds "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TNH]
        bl      pdec
        PS      " us in all, longest "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TNHMAX]
        bl      pdec
        PS      " us (pmv_class "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TCLASS]
        bl      pdec
        PS      " us, waiting for threads "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TWAIT]
        bl      pdec
        PS      " us, pages_safe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TPSAFE]
        bl      pdec
        PS      " us; narrowed moves patched straight from the list "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_PFAST]
        bl      pdec
        PS      "; doorbells rung "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_DBHOLD]
        bl      pdec
        PS      ", doorbell device ID "    @ (0 BCM2836 mailbox, 1 GIC)
        ldr     r0, [r11, #MW_DB]
        cmp     r0, #0
        .ifdef PLAT_TI
        movne   r0, #1
        .else
        ldrhne  r0, [r0, #2]
        .endif
        bl      pdec
        PS      "); slots cleaned as threads ended "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_NEXIT]
        bl      pdec
        PS      " times, "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TEXIT]
        bl      pdec
        PS      " us"
        .ifdef  PLAT_A9
        PS      " (L2 by way "            @ (b112)
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLWAY]
        bl      pdec
        PS      " times, longest "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TWAYMAX]
        bl      pdec
        PS      " us with IRQs off)"
        .endif
        PS      "; core 0 ACTLR &"
        mrc     p15, 0, r0, c1, c0, 1
        bl      phex
        .ifdef  PLAT_A9
        PS      ", SCU diagnostic &"      @ (erratum 764369: bit 0)
        adrl    r0, a9_gtva
        ldr     r0, [r0]
        cmp     r0, #0
        subne   r0, r0, #0x200            @ the SCU (CBAR+0)
        ldrne   r0, [r0, #0x30]
        bl      phex
        .endif
        PS      "; every worker held because: table no task lists "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0ORPH]
        ldr     r1, [r1, #EX_K0TTB]
        add     r0, r0, r1
        bl      pdec
        PS      ", kernel maps a page high "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0HIGH]
        bl      pdec
        PS      ", page not in a table or the free pool "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0CAM]
        bl      pdec
        PS      ", slot change unchecked "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0MOVED]
        bl      pdec
        PS      " (only grown, so not held for that: "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_GROWN]
        bl      pdec
        PS      ")"
        PS      ", over 4 pages or nested "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0BIG]
        bl      pdec
        PS      ", other "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0ENT]
        ldr     r1, [r1, #EX_K0NOFP]
        add     r0, r0, r1
        bl      pdec
        ldr     r0, [r11, #MW_ORPHAN]
        cmp     r0, #0
        beq     43f
        PS      "; every worker held from now (a table may be in use that no task lists)"
43:     bl      pnl
        PS      "  page moves with no private table to patch "
        ldr     r0, [r11, #MW_PFAST]      @ (0.44)
        bl      pdec
        PS      "; no table searched, as the page map has none of the pages "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_BMN]
        bl      pdec
        PS      ", page map made again "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_BMR]
        bl      pdec
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_SHED]
        PS      ", ended programs' tables given back "
        bl      pdec
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_BM]
        cmp     r0, #0
        bne     44f
        PS      " (no page map)"
44:
        PS      "; SWIs served in another task's turn (no Wimp context needed) "
        ldr     r0, [r11, #MW_ANYT]
        bl      pdec
        ldr     r0, [r11, #MW_TASK]       @ (0.47b)
        cmp     r0, #0
        ble     41f
        PS      "; MWC's Wimp task woke "
        ldr     r0, [r11, #MW_TWAKES]
        bl      pdec
        PS      " times"
        b       42f
41:     PS      "; MWC's Wimp task not running"
42:
        bl      pnl
        ldr     r0, [r11, #MW_WITO]       @ (0.47) only when any happened
        ldr     r1, [r11, #MW_UNSTO]
        orr     r0, r0, r1
        ldr     r1, [r11, #MW_PSNORMA]
        orrs    r0, r0, r1
        beq     2f
        PS      "  workers not idle after 125 ms: at a table refresh "
        ldr     r0, [r11, #MW_WITO]
        bl      pdec
        PS      " (old table kept), at a page move "
        ldr     r0, [r11, #MW_UNSTO]
        bl      pdec
        PS      "; page moves patched with no RMA for the pairs "
        ldr     r0, [r11, #MW_PSNORMA]
        bl      pdec
        bl      pnl
2:
        ldr     r0, [r11, #MW_LKN]        @ (0.45)
        cmp     r0, #0
        beq     1f
        PS      "  SCHEDULER LOCK TAKEN FROM A STUCK HOLDER "
        bl      pdec
        PS      " times; last held by core+1 "
        ldr     r0, [r11, #MW_LKOWN]
        bl      pdec
        PS      ", its exception "
        ldr     r0, [r11, #MW_LKFLT]
        bl      pdec
        PS      " at &"
        ldr     r0, [r11, #MW_LKLR]
        bl      phex
        PS      " (spsr &"
        ldr     r0, [r11, #MW_LKSPSR]
        bl      phex
        PS      ", DFAR &"
        ldr     r0, [r11, #MW_LKFAR]
        bl      phex
        PS      ")"
        bl      pnl
1:
        PS      "  pages moved: unsafe "
        ldr     r0, [r11, #MW_UNSAFE]
        bl      pdec
        PS      ", safe "
        ldr     r0, [r11, #MW_SAFE]
        bl      pdec
        PS      ", table entries patched "
        ldr     r0, [r11, #MW_PATCHED]
        bl      pdec
        PS      "; tasks ended by the OS "
        ldr     r0, [r11, #MW_FREED]
        bl      pdec
        PS      "; kept past Wimp_CloseDown till exit "
        ldr     r0, [r11, #MW_KEPTCD]
        bl      pdec
        PS      "; threads ended whose SWI on core 0 never came back "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_ORPHN]
        bl      pdec
        bl      pnl
        ldr     r0, [r11, #MW_HDEPTH]     @ (b126)
        cmp     r0, #0
        beq     1f
        PS      "  a page move hasn't ended: "
        add     r4, r11, #MW_EXT
        ldr     r0, [r4, #EX_LTK]
        bl      pdec
        PS      " cs so far, first page at &"
        ldr     r0, [r4, #EX_LLA]
        bl      phex
        PS      " (workers that could reach the pages are held; given up after 300 cs)"
        bl      pnl
1:      add     r4, r11, #MW_EXT
        ldr     r0, [r4, #EX_LOSTN]
        cmp     r0, #0
        beq     1f
        PS      "  page moves that never ended (the OS stopped inside one), given up: "
        ldr     r0, [r4, #EX_LOSTN]
        bl      pdec
        PS      "; the last held the workers for "
        ldr     r0, [r4, #EX_LOSTT]
        bl      pdec
        PS      " cs, pages "
        ldr     r0, [r4, #EX_LOSTP]
        bl      pdec
        PS      " (5: 5 or more, or some moved twice), the first at &"
        ldr     r0, [r4, #EX_LOSTL]
        bl      phex
        PS      "; tasks kept until their table is made again "
        ldr     r0, [r4, #EX_LOSTK]
        bl      pdec
        PS      ", made again "
        ldr     r0, [r4, #EX_LOSTR]
        bl      pdec
        PS      ". Restart the computer when you can."
        bl      pnl
1:
        PS      "  callback frame guard (b90): checked "
        add     r4, r11, #MW_CBF
        ldr     r0, [r4, #CBF_N]
        bl      pdec
        PS      ", changed "
        ldr     r0, [r4, #CBF_BAD]
        bl      pdec
        PS      "; the frame's PSR word last &"
        ldr     r0, [r4, #CBF_PSR]
        bl      phex
        ldr     r0, [r4, #CBF_BAD]
        cmp     r0, #0
        beq     81f
        PS      "; last change: word "
        ldr     r0, [r4, #CBF_W]
        bl      pdec
        PS      " &"
        ldr     r0, [r4, #CBF_OLD]
        bl      phex
        PS      " -> &"
        ldr     r0, [r4, #CBF_NEW]
        bl      phex
        PS      " (put back), after SWI &"
        ldr     r0, [r4, #CBF_SWI]
        bl      phex
81:     add     r4, r11, #MW_EXT          @ (b127)
        ldr     r0, [r4, #EX_CBPN]
        cmp     r0, #0
        beq     81f
        PS      "; PSR not user mode's "
        ldr     r0, [r4, #EX_CBPN]
        bl      pdec
        PS      ", last &"
        ldr     r0, [r4, #EX_CBPV]
        bl      phex
        PS      " (after us &"
        ldr     r0, [r4, #EX_CBPA]
        bl      phex
        PS      ") at pc &"
        ldr     r0, [r4, #EX_CBPC]
        bl      phex
81:     bl      pnl                       @ (b91)
        push    {r4, r5}
        PS      "  interrupt-to-callback check (b91): compared "
        add     r4, r11, #MW_CBF
        add     r4, r4, #ICB
        ldr     r0, [r4, #ICB_N-ICB]
        bl      pdec
        PS      ", different "
        ldr     r0, [r4, #ICB_BAD-ICB]
        bl      pdec
        PS      ", callbacks with nothing to compare "
        ldr     r0, [r4, #ICB_SEEN-ICB]
        bl      pdec
        ldr     r0, [r4, #ICB_BAD-ICB]
        cmp     r0, #0
        beq     82f
        PS      "; last: r"
        ldr     r0, [r4, #ICB_REG-ICB]
        bl      pdec
        PS      " &"
        ldr     r0, [r4, #ICB_CAP-ICB]
        bl      phex
        PS      " at the interrupt, &"
        ldr     r0, [r4, #ICB_FND-ICB]
        bl      phex
        PS      " at the callback, pc &"
        ldr     r0, [r4, #ICB_PC-ICB]
        bl      phex
        PS      "; by register r0-r12:"
        add     r4, r4, #ICB_RN-ICB
        mov     r5, #13
83:     PS      " "
        ldr     r0, [r4], #4
        bl      pdec
        subs    r5, r5, #1
        bne     83b
82:     pop     {r4, r5}
        bl      pnl                       @ (b92)
        PS      "  forwarded SWIs that act on core 0's program (OS_Exit, OS_SetCallBack...): "
        ldr     r0, [r11, #MW_RISKN]
        bl      pdec
        ldr     r0, [r11, #MW_RISKN]
        cmp     r0, #0
        beq     84f
        PS      ", last &"
        ldr     r0, [r11, #MW_RISKS]
        bl      phex
84:     bl      pnl
        PS      "  ; exit handler chained again "
        ldr     r0, [r11, #MW_RECHAINS]
        bl      pdec
        PS      "; tables captured "
        ldr     r0, [r11, #MW_CAPTURES]
        bl      pdec
        PS      " (pages not mapped in: from RISC OS's list "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZC]
        bl      pdec
        PS      ", touched "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZF]
        bl      pdec
        PS      "; lists not usable "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZWN]
        bl      pdec
        PS      ", check "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZW]
        bl      pdec
        PS      "; put off while growing "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LATER]
        bl      pdec
        .ifdef  LZCHECK
        PS      ", checked: different "
        add     r7, r11, #MW_EXT
        ldr     r0, [r7, #EX_LZB0]
        bl      pdec
        PS      ", the last &"
        ldr     r0, [r7, #EX_LZB1]
        bl      phex
        PS      " not &"
        ldr     r0, [r7, #EX_LZB2]
        bl      phex
        .endif
        PS      ")"
        PS      "; after a slot SWI "
        ldr     r0, [r11, #MW_SLOTSV]
        bl      pdec
        PS      "; faults retried "
        ldr     r0, [r11, #MW_RFLT]
        bl      pdec
        PS      " ("
        ldr     r0, [r11, #MW_RFLTN]
        bl      pdec
        PS      " refreshed)"
        PS      "; &8000 mapped in for the task check "   @ (b85)
        ldr     r0, [r11, #MW_NOMAP]
        bl      pdec
        ldr     r0, [r11, #MW_SAFE]
        cmp     r0, #0
        beq     69f
        PS      "; first move &"
        add     r7, r11, #MW_PSRAW
        mov     r8, #0
68:     ldr     r0, [r7, r8, lsl #2]
        bl      phex
        PS      " "
        add     r8, r8, #1
        cmp     r8, #6
        blo     68b
69:     bl      pnl
        ldr     r8, [r11, #MW_LOGN]
        cmp     r8, #8
        movhi   r8, #8
        mov     r7, #0
691:    cmp     r7, r8
        bhs     692f
        PS      "  service &"
        add     r0, r11, #MW_LOG
        add     r0, r0, r7, lsl #4
        push    {r0}
        ldr     r0, [r0, #0]
        bl      phex
        PS      " r0 &"
        ldr     r0, [sp]
        ldr     r0, [r0, #4]
        bl      phex
        PS      " r2 &"
        ldr     r0, [sp]
        ldr     r0, [r0, #8]
        bl      phex
        PS      " paged in &"
        pop     {r0}
        ldr     r0, [r0, #12]
        bl      phex
        bl      pnl
        add     r7, r7, #1
        b       691b
692:    ldr     r7, [r11, #MW_TASKS]
7:      cmp     r7, #0
        beq     8f
        PS      "  task &"
        ldr     r0, [r7, #TK_ID]
        bl      phex
        PS      " (Wimp &"
        ldr     r0, [r7, #TK_WIMP]
        bl      phex
        PS      "): "
        ldr     r0, [r7, #TK_THREADS]
        bl      pdec
        PS      " live threads, table "
        ldr     r0, [r7, #TK_NMB]
        bl      pdec
        PS      " MB, slot end &"
        ldr     r0, [r7, #TK_LIMIT]
        bl      phex
        ldr     r0, [r7, #TK_HOLD]
        tst     r0, #1
        beq     71f
        PS      ", parked"
71:     ldr     r0, [r7, #TK_HOLD]
        tst     r0, #8
        beq     72f
        PS      ", kept until its table is made again"
72:     bl      pnl
        ldr     r7, [r7, #TK_NEXT]
        b       7b
8:      ldr     r7, [r11, #MW_THREADS]
81:     cmp     r7, #0
        beq     89f
        PS      "    &"
        mov     r0, r7
        bl      phex
        PS      ": state "
        ldr     r0, [r7, #T_STATE]
        bl      pdec
        PS      ", slices "
        ldr     r0, [r7, #T_SLICES]
        bl      pdec
        PS      ", moves "
        ldr     r0, [r7, #T_MIGR]
        bl      pdec
        PS      ", cores &"
        ldr     r0, [r7, #T_CORES]
        bl      phex
        PS      ", result &"
        ldr     r0, [r7, #T_RESULT]
        bl      phex
        ldr     r0, [r7, #T_FKIND]
        cmp     r0, #0
        beq     82f
        PS      ", fault "
        bl      pdec
        PS      " at &"
        ldr     r0, [r7, #T_FPC]
        bl      phex
        PS      " FSR &"
        ldr     r0, [r7, #T_FSR]
        bl      phex
        PS      " FAR &"
        ldr     r0, [r7, #T_FAR]
        bl      phex
82:     bl      pnl
        ldr     r7, [r7, #T_LINK]
        b       81b
89:     CLRV
        pop     {r7-r11, pc}

@ *MWCInfo (b121): late aborts, by core. r10 = SC, r11 = MW. Keeps r4-r11.
info_late:
        push    {r4-r9, lr}
        mov     r9, #0                    @ any so far
        mov     r7, #1
1:      ldr     r0, [r11, #MW_WB]
        add     r0, r0, #WH_D2
        ldr     r8, [r0, r7, lsl #2]
        ldr     r0, [r8, #D2_LAN]
        cmp     r0, #0
        beq     2f
        mov     r9, #1
        PS      "  core "
        mov     r0, r7
        bl      pdec
        PS      ": late aborts found in MWC, before a thread started: "
        ldr     r0, [r8, #D2_LAN]
        bl      pdec
        add     r6, r8, #D2_LAFSR
        bl      late_when
        PS      "; the last thread here before it: "
        add     r6, r8, #D2_LAWHO
        bl      late_who
        bl      pnl
2:      ldr     r0, [r8, #D2_LLN]
        cmp     r0, #0
        beq     21f
        mov     r9, #1
        PS      "  core "
        mov     r0, r7
        bl      pdec
        PS      ": late aborts found as a thread left: "
        ldr     r0, [r8, #D2_LLN]
        bl      pdec
        add     r6, r8, #D2_LLFSR
        bl      late_when
        PS      "; the thread, most likely its own access: "
        add     r6, r8, #D2_LLWHO
        bl      late_who
        bl      pnl
21:     ldr     r0, [r8, #D2_LTN]
        cmp     r0, #0
        beq     3f
        mov     r9, #1
        PS      "  core "
        mov     r0, r7
        bl      pdec
        PS      ": late aborts that stopped a running thread: "
        ldr     r0, [r8, #D2_LTN]
        bl      pdec
        add     r6, r8, #D2_LTFSR
        bl      late_when
        PS      "; the thread: "
        add     r6, r8, #D2_LTWHO
        bl      late_who
        PS      ", slices "
        ldr     r0, [r8, #D2_LTSL]
        bl      pdec
        PS      "; the one before it here: "
        add     r6, r8, #D2_LTPREV
        bl      late_who
        bl      pnl
3:      add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     1b
        cmp     r9, #0
        bne     9f
        PS      "  late aborts (b121): none"
        bl      pnl
9:      pop     {r4-r9, pc}
late_when:                                @ r6: FSR, counter low, high
        push    {lr}
        PS      ", the last "
        RDCNT   r2, r3
        ldr     r0, [r6, #4]
        ldr     r1, [r6, #8]
        subs    r0, r2, r0
        sbc     r1, r3, r1
        bl      pago
        PS      ", FSR &"
        ldr     r0, [r6]
        bl      phex
        pop     {pc}
late_who:                                 @ r6: WHO
        push    {r4, lr}
        ldr     r0, [r6]
        cmp     r0, #0
        bne     1f
        PS      "none"
        pop     {r4, pc}
1:      PS      "&"
        bl      phex
        PS      " '"
        add     r4, r6, #8
        mov     r3, #15
2:      ldrb    r0, [r4], #1
        cmp     r0, #32
        blo     3f
        swi     XOS_WriteC
        subs    r3, r3, #1
        bne     2b
3:      PS      "' (Wimp task &"
        ldr     r0, [r6, #4]
        bl      phex
        PS      ")"
        pop     {r4, pc}

@ *MWCInfo (0.10): the last 3 thread faults, newest first, kept after
@ their tasks have gone. r10 = SC, r11 = MW. Keeps r7-r11.
info_flog:
        push    {r4-r9, lr}
        ldr     r9, [r10, #SC_FLOGN]
        cmp     r9, #0
        beq     9f
        RDCNT    r4, r5       @ now
        cmp     r9, #3
        movhi   r9, #3
        ldr     r8, [r10, #SC_FLOGI]
        mov     r7, #0
1:      cmp     r7, r9
        bhs     9f
        subs    r8, r8, #1
        movlo   r8, #2
        mov     r0, #40
        mul     r6, r8, r0
        add     r6, r6, r10
        add     r6, r6, #SC_FLOG
        PS      "  thread fault: &"
        ldr     r0, [r6, #0]
        bl      phex
        PS      " (Wimp task &"
        ldr     r0, [r6, #4]
        bl      phex
        PS      "), "
        ldr     r0, [r6, #8]
        cmp     r0, #1
        bne     2f
        PS      "undefined instruction"
        b       4f
2:      cmp     r0, #3
        bne     3f
        PS      "prefetch abort"
        b       4f
3:      cmp     r0, #4
        bne     31f
        ldr     r0, [r6, #12]             @ (b121)
        movw    r1, #0x40F
        and     r0, r0, r1
        movw    r1, #0x406
        cmp     r0, r1
        movwne  r1, #0x408
        cmpne   r0, r1
        bne     32f
        PS      "late abort (from an earlier access, perhaps not this thread's)"
        b       4f
32:     PS      "data abort"
        b       4f
31:     PS      "kind "
        bl      pdec
4:      PS      " at pc &"
        ldr     r0, [r6, #20]
        bl      phex
        PS      ", address &"
        ldr     r0, [r6, #16]
        bl      phex
        PS      ", FSR &"
        ldr     r0, [r6, #12]
        bl      phex
        PS      ", lr &"
        ldr     r0, [r6, #24]
        bl      phex
        PS      ", sp &"
        ldr     r0, [r6, #28]
        bl      phex
        PS      ", "
        ldr     r0, [r6, #32]
        ldr     r1, [r6, #36]
        subs    r0, r4, r0
        sbc     r1, r5, r1
        bl      pago
        bl      pnl
        add     r7, r7, #1
        b       1b
9:      ldr     r0, [r10, #SC_FREGT]      @ (b86) the last one's registers
        cmp     r0, #0
        beq     8f
        PS      "  last thread fault's registers (r0-r12, sp, lr, pc, cpsr):"
        add     r6, r10, #SC_FREGS
        mov     r7, #0
7:      tst     r7, #7
        bne     71f
        bl      pnl
        PS      "   "
71:     PS      " "
        ldr     r0, [r6, r7, lsl #2]
        bl      phex
        add     r7, r7, #1
        cmp     r7, #17
        blo     7b
        bl      pnl
8:      pop     {r4-r9, pc}

@ Print a time in counter ticks (r0 low, r1 high) as "N ms ago" or "N s ago".
pago:   push    {r4, lr}
        ldr     r2, [r11, #MW_FREQ]
        cmp     r1, #0
        bne     1f
        movw    r3, #1000
        DIVU    r2, r2, r3
        cmp     r2, #0
        moveq   r2, #1
        DIVU    r0, r0, r2
        bl      pdec
        PS      " ms ago"
        pop     {r4, pc}
1:      lsr     r0, r0, #6
        orr     r0, r0, r1, lsl #26
        lsr     r2, r2, #6
        DIVU    r0, r0, r2
        bl      pdec
        PS      " s ago"
        pop     {r4, pc}

@ *MWCInfo (0.10): which Wimp task has core 0 now, and since when (its
@ return from Wimp_Poll). Keeps r7-r11.
info_c0:
        push    {r4-r6, lr}
        add     r4, r11, #MW_C0
        PS      "  core 0: "
        ldr     r0, [r11, #MW_HOLD]
        cmp     r0, #0
        bne     1f
        PS      "in the Wimp"
        b       8f
1:      PS      "Wimp task &"
        bl      phex
        ldr     r0, [r11, #MW_C0CLOSED]
        cmp     r0, #0
        beq     11f
        PS      " (it has called Wimp_CloseDown: it's ending)"
11:     PS      " since its Wimp_Poll returned, "
        ldr     r0, [r11, #MW_HOLDLO]
        ldr     r1, [r11, #MW_HOLDHI]
        orrs    r2, r0, r1
        beq     8f
        RDCNT    r2, r3
        subs    r0, r2, r0
        sbc     r1, r3, r1
        bl      pago
8:      PS      "; paged in &"
        bl      cur_id
        bl      phex
        bl      pnl
        bl      info_smp
        pop     {r4-r6, pc}

@ (0.13) The last user-mode pc samples, taken while one Wimp task had had
@ core 0 for over a second (newest first). Keeps r7-r11.
info_smp:
        push    {r4-r9, lr}
        ldr     r9, [r11, #MW_SMPN]
        cmp     r9, #0
        bne     0f
        PS      "  core 0's pc sampler: "
        ldr     r0, [r11, #MW_IRQTOP]
        cmp     r0, #0
        beq     .Lsampler_off
        PS      "on (IRQ stack top &"
        bl      phex
        PS      "), no samples yet; ticks "
        ldr     r0, [r11, #MW_SMPTK]
        bl      pdec
        PS      ", last &"
        ldr     r0, [r11, #MW_SMPWHY]
        bl      phex
        bl      pnl
        b       9f
.Lsampler_off:     PS      "off"
        bl      pnl
        b       9f
0:      PS      "  core 0's pc while a task kept it over 1 s ("
        mov     r0, r9
        bl      pdec
        PS      " samples in all; newest first):"
        bl      pnl
        RDCNT    r4, r5
        cmp     r9, #8
        movhi   r9, #8
        ldr     r8, [r11, #MW_SMPN]
        mov     r7, #0
1:      cmp     r7, r9
        bhs     9f
        sub     r8, r8, #1
        and     r6, r8, #7
        add     r6, r11, r6, lsl #4
        add     r6, r6, #MW_SMP
        ldr     r0, [r6, #12]
        and     r0, r0, #0x1F
        cmp     r0, #0x10
        bne     2f
        PS      "    user pc &"
        ldr     r0, [r6, #0]
        bl      phex
        PS      ", lr &"
        ldr     r0, [r6, #4]
        bl      phex
        b       3f
2:      cmp     r0, #0x13
        bne     21f
        PS      "    SVC  pc &"
        b       22f
21:     PS      "    mode &"
        bl      phex
        PS      " pc &"
22:     ldr     r0, [r6, #0]
        bl      phex
3:      PS      ", "
        ldr     r0, [r6, #8]
        subs    r0, r4, r0
        mov     r1, #0
        bl      pago
        bl      pnl
        add     r7, r7, #1
        b       1b
9:      pop     {r4-r9, pc}

@ (0.13) The ticker, every 2 cs (SVC mode, IRQs off, r12 = MW): if
@ one Wimp task has had core 0 for over a second, and the interrupt being
@ handled came from user mode, keep the interrupted pc. The kernel's
@ outermost interrupt frame is at the IRQ stack's top: its SPSR at -12 and
@ the interrupted pc at -4 (found with a probe on this ROM; checked by the
@ SPSR's mode, so another layout gives no samples, not wrong ones).
smp_tick:
        push    {r0-r4, lr}
        .ifdef  PLAT_A9
        bl      a9_cntupd                 @ (A9) the counter's top word
        .endif
        ldr     r0, [r12, #MW_SMPTK]
        add     r0, r0, #1
        str     r0, [r12, #MW_SMPTK]
        bl      boost_tick                @ (b78)
        bl      watch_tick                @ (b96)
        .ifdef  PLAT_A9
        bl      volt_tick                 @ (b102)
        bl      cap_check                 @ (b103)
        bl      cap_tick
        bl      slice_track               @ (b111)
        .endif
        ldr     r0, [r12, #MW_HIST]       @ (b97) the history's clock
        cmp     r0, #0
        ldrne   r1, [r12, #MW_SMPTK]
        strne   r1, [r0, #HB_TICK]
        ldr     r0, [r12, #MW_WDON]       @ (0.25) the watchdog's record: where
        cmp     r0, #0                    @ core 0 was at each of its last ticks
        beq     29f
        ldr     r4, [r12, #MW_IRQTOP]
        mvn     r1, #0
        mvn     r2, #0
        cmp     r4, #0
        beq     28f
        SPIRQ   r0
        cmp     r0, r4
        bhs     28f
        ldr     r1, [r4, #-4]
        ldr     r2, [r4, #-12]
28:     ldr     r0, [r12, #MW_WDPCI]
        and     r3, r0, #3
        add     r0, r0, #1
        str     r0, [r12, #MW_WDPCI]
        add     r3, r12, r3, lsl #3
        add     r3, r3, #MW_WDPC-1024
        add     r3, r3, #1024
        stmia   r3, {r1, r2}
29:     ldr     r0, [r12, #MW_ANYPRB]     @ (0.28) other tasks' GPU waits are
        cmp     r0, #0                    @ tried from the callback, each tick
        beq     27f
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
27:     ldr     r0, [r12, #MW_CBPEND]     @ (0.35) a callback asked for but
        cmp     r0, #0                    @ none run for 1 s: assume it was lost,
        moveq   r1, #0                    @ ask again (a stuck CBPEND stops
        streq   r1, [r12, #MW_CBSTALL]    @ every later one being asked)
        beq     26f
        ldr     r0, [r12, #MW_CBRUNS]
        ldr     r1, [r12, #MW_CBLAST]
        cmp     r0, r1
        strne   r0, [r12, #MW_CBLAST]
        movne   r1, #0
        strne   r1, [r12, #MW_CBSTALL]
        bne     26f
        ldr     r1, [r12, #MW_CBSTALL]
        add     r1, r1, #1
        str     r1, [r12, #MW_CBSTALL]
        cmp     r1, #50
        blo     26f
        mov     r1, #0
        str     r1, [r12, #MW_CBSTALL]
        str     r1, [r12, #MW_CBPEND]
        ldr     r1, [r12, #MW_CBHEAL]
        add     r1, r1, #1
        str     r1, [r12, #MW_CBHEAL]
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
26:
        ldr     r4, [r12, #MW_IRQTOP]     @ (0.16b) a forwarded SWI waiting
        cmp     r4, #0                    @ over 1 ms: where is core 0?
        beq     19f
        ldr     r0, [r12, #MW_SC]
        ldr     r0, [r0, #SC_FWDHEAD]
        cmp     r0, #0
        beq     19f
        ldr     r1, [r0, #T_FWDT]
        RDCNT    r2, r3
        sub     r1, r2, r1
        ldr     r2, [r12, #MW_TPMS]
        cmp     r1, r2
        blo     19f
        SPIRQ   r2
        cmp     r2, r4
        bhs     19f
        T2US    r1, r1, r2, r12
        ldr     r2, [r12, #MW_WSN]
        and     r3, r2, #3
        add     r2, r2, #1
        str     r2, [r12, #MW_WSN]
        add     r3, r12, r3, lsl #4
        add     r3, r3, #MW_WSMP
        ldr     r2, [r4, #-4]
        str     r2, [r3, #0]
        ldr     r2, [r4, #-12]
        str     r2, [r3, #4]
        str     r1, [r3, #8]
        ldr     r2, [r0, #T_SWI]
        str     r2, [r3, #12]
19:
        mov     r0, #1
        str     r0, [r12, #MW_SMPWHY]
        ldr     r4, [r12, #MW_IRQTOP]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r12, #MW_HOLD]
        cmp     r0, #0
        beq     9f
        mov     r0, #2
        str     r0, [r12, #MW_SMPWHY]
        RDCNT    r0, r1
        ldr     r2, [r12, #MW_HOLDLO]
        ldr     r3, [r12, #MW_HOLDHI]
        subs    r2, r0, r2
        sbc     r3, r1, r3
        cmp     r3, #0
        bne     1f
        ldr     r1, [r12, #MW_FREQ]
        cmp     r2, r1
        blo     9f
1:      mov     r1, #3
        str     r1, [r12, #MW_SMPWHY]
        SPIRQ   r1
        cmp     r1, r4
        bhs     9f                        @ (no interrupt frame)
        mov     r1, #0                    @ (0.14: any mode; SVC shows where a
        str     r1, [r12, #MW_SMPWHY]     @ task is stuck in a SWI or a handler)
        ldr     r2, [r12, #MW_SMPN]
        and     r3, r2, #7
        add     r2, r2, #1
        str     r2, [r12, #MW_SMPN]
        add     r3, r12, r3, lsl #4
        add     r3, r3, #MW_SMP
        ldr     r1, [r4, #-4]
        str     r1, [r3, #0]
        str     r0, [r3, #8]
        ldr     r2, [r4, #-12]
        str     r2, [r3, #12]
        and     r2, r2, #0x1F
        cmp     r2, #0x10
        .ifdef  PLAT_A9
        movne   r1, #0
        bne     .Lnolrusr
        sub     sp, sp, #4                @ lr_usr, the ARMv7-A way
        stmia   sp, {lr}^
        nop
        ldr     r1, [sp], #4
.Lnolrusr:
        .else
        mrseq   r1, lr_usr
        movne   r1, #0
        .endif
        str     r1, [r3, #4]
9:      pop     {r0-r4, pc}
