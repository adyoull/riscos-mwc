@ MWC, watch.s: *MWCWatch, *MWCHist, *MWCProbe and the watchdog, on core 0.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ (b96) *MWCWatch [<address> <length> | off | save <file>]
cmd_watch:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     50f
        ldrb    r2, [r0]
        orr     r2, r2, #0x20
        cmp     r2, #'o'                  @ off
        bne     10f
        bl      watch_free
        PS      "MWC watch off"
        bl      pnl
        b       90f
10:     cmp     r2, #'s'                  @ save <file>
        bne     20f
11:     ldrb    r2, [r0], #1              @ skip the word and spaces
        cmp     r2, #' '
        bhi     11b
12:     ldrb    r2, [r0]
        cmp     r2, #' '
        addeq   r0, r0, #1
        beq     12b
        mov     r1, r0
        ldr     r4, [r11, #MW_WBLK]
        cmp     r4, #0
        beq     50f
        mov     r0, #10
        movw    r2, #0xFFD
        add     r5, r4, #0x4000           @ the header and the 4 pages
        add     r5, r5, #WB_CAP
        swi     XOS_File
        bvs     99f
        b       90f
20:     mov     r1, r0                    @ <address> <length>
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     99f
        mov     r7, r2
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     99f
        mov     r8, r2
        bl      watch_free
        bic     r7, r7, #0xFF0
        bic     r7, r7, #0x00F
        add     r8, r8, #0xFF0
        add     r8, r8, #0x00F
        lsr     r8, r8, #12               @ pages
        cmp     r8, #0
        beq     50f
        mov     r0, #6
        mov     r3, r8, lsl #2
        add     r3, r3, #WB_SUMS
        swi     XOS_Module
        bvs     99f
        mov     r4, r2
        mov     r0, #0
        mov     r1, #0
13:     str     r0, [r4, r1]
        add     r1, r1, #4
        cmp     r1, #WB_SUMS
        blo     13b
        str     r7, [r4, #WB_BASE]
        str     r8, [r4, #WB_NP]
        mov     r6, #0                    @ the sums now
14:     add     r0, r7, r6, lsl #12
        bl      watch_sum
        add     r1, r4, #WB_SUMS
        str     r0, [r1, r6, lsl #2]
        add     r6, r6, #1
        cmp     r6, r8
        blo     14b
        str     r4, [r11, #MW_WBLK]
50:     PS      "MWC watch: "             @ the counts
        ldr     r4, [r11, #MW_WBLK]
        cmp     r4, #0
        bne     51f
        PS      "off"
        bl      pnl
        b       90f
51:     PS      "&"
        ldr     r0, [r4, #WB_BASE]
        bl      phex
        PS      ", "
        ldr     r0, [r4, #WB_NP]
        bl      pdec
        PS      " pages; sweeps "
        ldr     r0, [r4, #WB_SWEEPS]
        bl      pdec
        PS      ", pages changed "
        ldr     r0, [r4, #WB_BAD]
        bl      pdec
        PS      ", checks skipped (not mapped) "
        ldr     r0, [r4, #WB_SKIP]
        bl      pdec
        ldr     r0, [r4, #WB_BAD]
        cmp     r0, #0
        beq     52f
        PS      "; first &"
        ldr     r0, [r4, #WB_FADDR]
        bl      phex
        PS      " at "
        ldr     r0, [r4, #WB_FTIME]
        bl      pdec
        PS      " cs, last &"
        ldr     r0, [r4, #WB_LADDR]
        bl      phex
        PS      " at "
        ldr     r0, [r4, #WB_LTIME]
        bl      pdec
        PS      " cs (monotonic); captured "
        ldr     r0, [r4, #WB_NCAP]
        bl      pdec
52:     bl      pnl
90:     CLRV
        pop     {r7-r11, pc}
99:     SETV
        pop     {r7-r11, pc}

@ (b96) r0 = a page's address -> r0 its sum, or &FFFFFFFF if it isn't
@ mapped (privileged read). IRQs off around the ATS/PAR. Keeps r1-r12.
watch_sum:
        push    {r1-r6, lr}
        mov     r5, r0
        mrs     r6, cpsr
        cpsid   i
        mcr     p15, 0, r5, c7, c8, 0     @ ATS1CPR
        isb
        mrc     p15, 0, r1, c7, c4, 0     @ PAR
        msr     cpsr_c, r6
        tst     r1, #1
        mvnne   r0, #0
        bne     9f
        mov     r0, #0
        add     r6, r5, #4096
1:      ldmia   r5!, {r1-r4}
        add     r0, r1, r0, ror #31
        add     r0, r2, r0, ror #31
        add     r0, r3, r0, ror #31
        add     r0, r4, r0, ror #31
        cmp     r5, r6
        blo     1b
        cmn     r0, #1                    @ (the 'not mapped' value)
        moveq   r0, #0
9:      pop     {r1-r6, pc}

@ (b96) From smp_tick (SVC, IRQs off; r12 = MW): check the next 16 pages.
@ Keeps every register and the flags.
watch_tick:
        push    {r0-r11, lr}
        mrs     r11, apsr
        ldr     r4, [r12, #MW_WBLK]
        cmp     r4, #0
        beq     9f
        mov     r7, #16
1:      ldr     r6, [r4, #WB_NEXT]
        ldr     r8, [r4, #WB_NP]
        cmp     r6, r8
        blo     2f
        mov     r6, #0
        ldr     r0, [r4, #WB_SWEEPS]
        add     r0, r0, #1
        str     r0, [r4, #WB_SWEEPS]
2:      add     r0, r6, #1
        str     r0, [r4, #WB_NEXT]
        ldr     r5, [r4, #WB_BASE]
        add     r5, r5, r6, lsl #12       @ the page
        mov     r0, r5
        bl      watch_sum
        cmn     r0, #1
        ldreq   r1, [r4, #WB_SKIP]
        addeq   r1, r1, #1
        streq   r1, [r4, #WB_SKIP]
        beq     8f
        add     r2, r4, #WB_SUMS
        ldr     r1, [r2, r6, lsl #2]
        cmp     r1, r0
        beq     8f
        str     r0, [r2, r6, lsl #2]      @ changed (or newly mapped)
        cmn     r1, #1
        beq     8f
        ldr     r1, [r4, #WB_BAD]
        add     r1, r1, #1
        str     r1, [r4, #WB_BAD]
        str     r5, [r4, #WB_LADDR]
        ldr     r0, [r12, #MW_SMPTK]      @ (2 cs ticks; *2 for cs)
        lsl     r0, r0, #1
        str     r0, [r4, #WB_LTIME]
        cmp     r1, #1
        streq   r5, [r4, #WB_FADDR]
        streq   r0, [r4, #WB_FTIME]
        ldr     r1, [r4, #WB_NCAP]
        cmp     r1, #4
        bhs     8f
        add     r2, r4, #WB_CAPA
        str     r5, [r2, r1, lsl #2]
        add     r2, r4, #WB_CAP
        add     r2, r2, r1, lsl #12
        add     r1, r1, #1
        str     r1, [r4, #WB_NCAP]
        mov     r3, #0
3:      ldr     r0, [r5, r3]
        str     r0, [r2, r3]
        add     r3, r3, #4
        cmp     r3, #4096
        blo     3b
8:      subs    r7, r7, #1
        bne     1b
9:      msr     apsr_nzcvq, r11
        pop     {r0-r11, pc}

@ (b96) Stop watching: the block freed. r11 = MW. Keeps every register.
watch_free:
        push    {r0-r3, lr}
        ldr     r2, [r11, #MW_WBLK]
        cmp     r2, #0
        beq     9f
        mov     r0, #0
        str     r0, [r11, #MW_WBLK]
        mov     r0, #7
        swi     XOS_Module
9:      pop     {r0-r3, pc}

@ (b98) Core 0's interrupt history. Build 97 put veneers on the processor
@ vectors (OS_ClaimProcessorVector), and the abort chain broke behind them
@ (0 A.D. died committing a stack page, then the Filer went wrong): a
@ module that claims and releases a vector itself can't release under a
@ later claimant. Now no vector is claimed: the centisecond ticker
@ (TickerV, in the timer interrupt) and MWC's doorbell interrupt each
@ record where core 0 will return to (the kernel's frame at the top of the
@ IRQ stack), the mode it came from and MWC's tick, in the 4096-entry ring.

@ (b98) Record the interrupted pc and PSR from the IRQ stack's top frame.
@ r0 = type (1 timer, 5 doorbell), r12 = MW. IRQ mode, IRQs off. Keeps
@ every register and the flags.
hist_rec:
        push    {r0-r5, lr}
        mrs     r5, apsr
        ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r1, [r4, #HB_FROZEN]
        cmp     r1, #0
        bne     9f
        ldr     r3, [r12, #MW_IRQTOP]
        cmp     r3, #0
        beq     9f
        ldr     r1, [r4, #HB_IDX]
        add     r1, r1, #1
        ubfx    r1, r1, #0, #12
        str     r1, [r4, #HB_IDX]
        add     r2, r4, #HB_RING
        add     r2, r2, r1, lsl #3
        ldr     r1, [r3, #-4]             @ the return pc
        str     r1, [r2]
        ldr     r1, [r3, #-12]            @ the interrupted PSR
        and     r1, r1, #0xFF
        orr     r1, r1, r0, lsl #8
        ldr     r0, [r12, #MW_SMPTK]
        orr     r1, r1, r0, lsl #16
        str     r1, [r2, #4]
        ldr     r1, [r4, #HB_TOTAL]
        add     r1, r1, #1
        str     r1, [r4, #HB_TOTAL]
9:      msr     apsr_nzcvq, r5
        pop     {r0-r5, pc}

@ (b98) The ring. r11 = MW. Keeps every register; no error.
hist_on:
        push    {r0-r4, lr}
        mov     r0, #6
        movw    r3, #(HB_SIZE & 0xFFFF)
        movt    r3, #(HB_SIZE >> 16)
        swi     XOS_Module
        bvs     9f
        mov     r4, r2
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r4, r1]
        add     r1, r1, #4
        cmp     r1, #HB_RING
        blo     1b
        movw    r0, #0x4948               @ "HIST"
        movt    r0, #0x5453
        str     r0, [r4, #HB_MAGIC]
        str     r4, [r11, #MW_HIST]
        ldr     r1, [r11, #MW_SC]         @ (b103) no cap from an earlier load:
        cmp     r1, #0                    @ the workers run freely
        movne   r0, #0
        strne   r0, [r1, #SC_CAPMODE]
        strne   r0, [r1, #SC_CAPPED]
        strne   r0, [r1, #SC_CAPREQ]
9:      CLRV
        pop     {r0-r4, pc}

@ (b98) Free the ring. r11 = MW. Keeps every register.
hist_off:
        push    {r0-r3, lr}
        ldr     r2, [r11, #MW_HIST]
        cmp     r2, #0
        beq     9f
        mov     r0, #0
        str     r0, [r11, #MW_HIST]
        mov     r0, #7
        swi     XOS_Module
9:      CLRV
        pop     {r0-r3, pc}

@ (b99) MWC$HistFrozen: the tick of the freeze, or 0 when recording, so a
@ program's fault handler can read back that its freeze arrived.
@ r4 = the block, r11 = MW. Keeps every register; no error.
hist_var:
        push    {r0-r4, lr}
        sub     sp, sp, #16
        mov     r0, #0
        ldr     r1, [r4, #HB_FROZEN]
        cmp     r1, #0
        ldrne   r0, [r4, #HB_FRZTK]
        mov     r1, sp
        mov     r2, #16
        swi     XOS_ConvertCardinal4
        bvs     9f
        sub     r2, r1, r0                @ its length
        adr     r0, str_hfvar
        mov     r1, sp
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
9:      add     sp, sp, #16
        CLRV
        pop     {r0-r4, pc}
str_hfvar: .asciz "MWC$HistFrozen"
        .balign 4

@ (b97) *MWCHist [<n> | freeze | on | find <address>]
cmd_hist:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldr     r4, [r11, #MW_HIST]
        cmp     r4, #0
        bne     1f
        PS      "MWC interrupt history: not running"
        bl      pnl
        b       90f
1:      ldr     r2, [r4, #HB_CMDS]        @ (b99)
        add     r2, r2, #1
        str     r2, [r4, #HB_CMDS]
        mov     r7, #32                   @ entries to show
        mvn     r8, #0                    @ find: none
        cmp     r1, #0
        beq     20f
        ldrb    r2, [r0]
        orr     r2, r2, #0x20
        cmp     r2, #'f'
        bne     10f
        ldrb    r3, [r0, #1]
        orr     r3, r3, #0x20
        cmp     r3, #'r'                  @ freeze
        bne     11f
        mov     r3, #1                    @ (b99) latched: only *MWCHist on
        str     r3, [r4, #HB_FROZEN]      @ (or a reload) records again
        ldr     r3, [r11, #MW_SMPTK]
        str     r3, [r4, #HB_FRZTK]
        ldr     r3, [r4, #HB_FRZN]
        add     r3, r3, #1
        str     r3, [r4, #HB_FRZN]
        bl      hist_var                  @ MWC$HistFrozen = the tick
        b       20f
11:     ldrb    r2, [r0], #1              @ find <address>
        cmp     r2, #' '
        bhi     11b
        mov     r1, r0
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     99f
        mov     r8, r2
        movw    r7, #4096
        b       20f
10:     cmp     r2, #'o'                  @ on
        bne     12f
        mov     r3, #0
        str     r3, [r4, #HB_FROZEN]
        bl      hist_var                  @ (b99) MWC$HistFrozen = 0
        b       20f
12:
        mov     r1, r0                    @ <n>
        mov     r0, #10
        swi     XOS_ReadUnsigned
        bvs     99f
        cmp     r2, #4096
        movhi   r2, #4096
        mov     r7, r2
20:     PS      "MWC interrupt history (core 0: timer and doorbell): entries "
        ldr     r0, [r4, #HB_TOTAL]
        bl      pdec
        ldr     r0, [r4, #HB_FROZEN]
        cmp     r0, #0
        beq     21f
        PS      " (frozen at tick "
        ldr     r0, [r4, #HB_FRZTK]
        bl      pdec
        PS      ")"
21:     PS      "; freezes asked "
        ldr     r0, [r4, #HB_FRZN]
        bl      pdec
        PS      ", commands "
        ldr     r0, [r4, #HB_CMDS]
        bl      pdec
        PS      "; tick now "
        ldr     r0, [r11, #MW_SMPTK]
        bl      pdec
        PS      " (2 cs)"
        bl      pnl
        PS      "  CPU speed changes by MWC: "    @ (b100)
        ldr     r0, [r4, #HB_SPIDX]
        bl      pdec
        ldr     r0, [r11, #MW_NOHOLD]
        cmp     r0, #0
        beq     27f
        PS      " (clock hold off)"
27:     ldr     r5, [r4, #HB_SPIDX]
        mov     r6, #0
28:     cmp     r6, #4                    @ the newest 4
        bhs     29f
        cmp     r6, r5
        bhs     29f
        sub     r0, r5, r6
        sub     r0, r0, #1
        and     r0, r0, #15
        add     r9, r4, r0, lsl #3
        PS      "; tick "
        ldr     r0, [r9, #HB_SPLOG]
        bl      pdec
        ldr     r10, [r9, #HB_SPLOG+4]
        and     r0, r10, #0xFF
        cmp     r0, #1
        bne     30f
        PS      " held 'fast' "
        b       31f
30:     PS      " 'slow' back "
31:     lsr     r0, r10, #8
        bl      pdec
        PS      " MHz"
        add     r6, r6, #1
        b       28b
29:     bl      pnl
        PS      "  newest first:"
        bl      pnl
        ldr     r5, [r4, #HB_IDX]         @ newest
        mov     r6, #0                    @ shown/looked
        ldr     r9, [r4, #HB_TOTAL]
        cmp     r9, #4096
        movhi   r9, #4096
22:     cmp     r6, r7
        bhs     90f
        cmp     r6, r9
        bhs     90f
        add     r2, r4, #HB_RING
        add     r2, r2, r5, lsl #3
        ldr     r0, [r2]
        ldr     r10, [r2, #4]
        cmn     r8, #1                    @ find: only near the address
        beq     23f
        sub     r3, r0, r8
        add     r3, r3, #16
        cmp     r3, #32
        bhi     25f
23:     PS      "  &"
        bl      phex
        and     r0, r10, #0xF00
        cmp     r0, #0x100
        bne     24f
        PS      " timer IRQ"
        b       26f
24:     PS      " doorbell IRQ"
26:     PS      " from mode &"
        and     r0, r10, #0x1F
        bl      phex
        PS      " tick "
        lsr     r0, r10, #16
        bl      pdec
        PS      " (#"
        mov     r0, r6
        bl      pdec
        PS      " back)"
        bl      pnl
25:     add     r6, r6, #1
        sub     r5, r5, #1
        ubfx    r5, r5, #0, #12
        b       22b
90:     CLRV
        pop     {r7-r11, pc}
99:     SETV
        pop     {r7-r11, pc}

cmd_prb:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r2, [r0]
        orr     r2, r2, #0x20
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'n'
        moveq   r1, #1
        movne   r1, #0
        cmp     r2, #'a'                  @ (0.31) auto
        moveq   r1, #2
        str     r1, [r11, #MW_ANYPRB]
        ldr     r1, [r11, #MW_SMPTK]      @ (look again now)
        sub     r1, r1, #50
        str     r1, [r11, #MW_V3DCHK]
5:      ldr     r1, [r11, #MW_SMPTK]
        sub     r1, r1, #50
        str     r1, [r11, #MW_V3DCHK]
        PS      "MWC probe of other tasks' GPU waits: "
        ldr     r0, [r11, #MW_ANYPRB]
        cmp     r0, #0
        bne     1f
        PS      "off"
        b       2f
1:      cmp     r0, #2
        beq     3f
        PS      "on"
        b       2f
3:      bl      v3d_check
        PS      "auto: "
        ldr     r0, [r11, #MW_V3DOK]
        cmp     r0, #0
        bne     4f
        PS      "off (V3DRender 0.59 or later isn't loaded)"
        b       2f
4:      PS      "on (V3DRender 0.59 or later is loaded)"
2:      PS      "; answered at once "
        ldr     r0, [r11, #MW_ANYOK]
        bl      pdec
        PS      ", not done yet "
        ldr     r0, [r11, #MW_ANYN]
        bl      pdec
        PS      "; idle workers moved off a freed table "
        ldr     r0, [r11, #MW_TTBDROP]
        bl      pdec
        PS      "; callbacks run "         @ (0.35)
        ldr     r0, [r11, #MW_CBRUNS]
        bl      pdec
        PS      ", pending now "
        ldr     r0, [r11, #MW_CBPEND]
        bl      pdec
        PS      ", lost and asked again "
        ldr     r0, [r11, #MW_CBHEAL]
        bl      pdec
        bl      pnl
        CLRV
        pop     {r7-r11, pc}

@ (0.25) Watchdog on, limit r7 seconds: note the screen, arm, tell the workers.
wd_on:  push    {r0-r6, lr}
        sub     sp, sp, #48
        adr     r0, wd_vars
        mov     r1, sp
        swi     XOS_ReadVduVariables
        ldmvcia sp, {r0-r4}
        movvs   r0, #0
        str     r0, [r11, #MW_WDSCR]
        str     r1, [r11, #MW_WDLL]
        str     r2, [r11, #MW_WDBPP]
        add     r3, r3, #1
        add     r4, r4, #1
        str     r3, [r11, #MW_WDW]
        str     r4, [r11, #MW_WDH]
        add     sp, sp, #48
        ldr     r0, [r11, #MW_FREQ]
        mul     r0, r7, r0
        str     r0, [r11, #MW_WDLIM]
        ldr     r0, [r11, #MW_SMPTK]
        str     r0, [r11, #MW_WDSEEN]
        RDCNT    r0, r1
        str     r0, [r11, #MW_WDT0]
        mov     r0, #0
        str     r0, [r11, #MW_WDFIRED]
        mov     r0, #1
        str     r0, [r11, #MW_WDON]
        mov     r0, r11
        bl      wd_tell
        pop     {r0-r6, pc}
wd_vars: .word  148, 6, 9, 11, 12, -1     @ ScreenStart, LineLength, Log2BPP, XWindLimit, YWindLimit

@ (0.25) Watchdog off (also at finalisation).
wd_off: push    {r0-r2, lr}
        mov     r0, #0
        str     r0, [r11, #MW_WDON]
        bl      wd_tell
        swi     XOS_ReadMonotonicTime     @ (0.35) a worker may be drawing (up
        add     r2, r0, #200              @ to about 0.5 s) into MW: wait for it,
1:      ldr     r1, [r11, #MW_WDFIRED]    @ as finalisation frees MW next
        cmp     r1, #1
        bne     2f
        swi     XOS_ReadMonotonicTime
        cmp     r0, r2
        blo     1b
2:      pop     {r0-r2, pc}

@ r0 -> each worker's D2_WDMW, then wake them.
wd_tell:
        push    {r1-r4, lr}
        ldr     r1, [r11, #MW_WB]
        cmp     r1, #0
        beq     9f
        ldr     r2, [r11, #MW_NW]
        mov     r3, #1
1:      cmp     r3, r2
        bhi     8f
        add     r4, r1, #WH_D2
        ldr     r4, [r4, r3, lsl #2]
        cmp     r4, #0
        strne   r0, [r4, #D2_WDMW]
        add     r3, r3, #1
        b       1b
8:      dsb
        sev
9:      pop     {r1-r4, pc}
