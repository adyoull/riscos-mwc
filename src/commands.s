@ MWC, commands.s: *MWCKill, *MWCWatchdog, *MWCDoorbell, *MWCL2Prefetch and *MWCClockHold.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

cmd_kill:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldrb    r1, [r0]
        orr     r1, r1, #0x20
        cmp     r1, #'a'
        mvneq   r0, #0
        beq     1f
        mov     r1, r0
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     9f
        mov     r0, r2
1:      bl      kill_entry
        bvs     9f
        bl      pdec
        PS      " thread(s) stopped"
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
9:      SETV
        pop     {r7-r11, pc}
cmd_err:
        SETV
        pop     {r7-r11, pc}

@ (0.25) *MWCWatchdog [on [<s>] | off | test]
cmd_wdog:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r1, [r0]
        orr     r1, r1, #0x20
        cmp     r1, #'t'
        beq     4f
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'f'                  @ "off"
        beq     3f
        mov     r7, #2                    @ "on [<s>]"
        add     r1, r0, #2
6:      ldrb    r2, [r1]
        cmp     r2, #' '
        addeq   r1, r1, #1
        beq     6b
        cmp     r2, #'0'
        blo     7f
        cmp     r2, #'9'
        bhi     7f
        mov     r0, #10
        swi     XOS_ReadUnsigned
        movvc   r7, r2
        cmp     r7, #1
        movlo   r7, #1
        cmp     r7, #60
        movhi   r7, #60
7:      bl      wd_on
        PS      "MWC watchdog on: a worker draws a record on the screen if core 0's ticker stops for "
        mov     r0, r7
        bl      pdec
        PS      " s"
        bl      pnl
        b       8f
3:      bl      wd_off
        PS      "MWC watchdog off"
        bl      pnl
        b       8f
4:      ldr     r0, [r11, #MW_WDON]       @ test: draw now (turning it on first)
        cmp     r0, #0
        moveq   r7, #2
        bleq    wd_on
        mov     r0, #0
        str     r0, [r11, #MW_WDFIRED]
        mov     r0, #1
        str     r0, [r11, #MW_WDFORCE]
        dsb
        sev
        swi     XOS_ReadMonotonicTime
        add     r7, r0, #200              @ (drawing takes ~0.5 s)
41:     ldr     r1, [r11, #MW_WDFIRED]
        cmp     r1, #2                    @ drawn
        beq     42f
        swi     XOS_ReadMonotonicTime
        cmp     r0, r7
        blo     41b
42:     mov     r0, #0
        str     r0, [r11, #MW_WDFORCE]
        ldr     r7, [r11, #MW_WDFIRED]
        str     r0, [r11, #MW_WDFIRED]    @ (armed again)
        PS      "MWC watchdog test: "
        cmp     r7, #0
        bne     43f
        PS      "no worker drew the record (are the workers running?)"
        b       44f
43:     PS      "the record is on the screen (a redraw clears it); the watchdog is on"
44:     bl      pnl
        b       8f
5:      PS      "MWC watchdog "
        ldr     r0, [r11, #MW_WDON]
        cmp     r0, #0
        bne     51f
        PS      "off"
        b       52f
51:     PS      "on, limit "
        ldr     r0, [r11, #MW_WDLIM]
        ldr     r1, [r11, #MW_FREQ]
        DIVU    r0, r0, r1
        bl      pdec
        PS      " s"
        ldr     r0, [r11, #MW_WDFIRED]
        cmp     r0, #0
        beq     52f
        PS      "; it has fired"
52:     bl      pnl
8:      CLRV
        pop     {r7-r11, pc}

@ (0.28) *MWCProbe [on | off]
@ (b94) *MWCDoorbell [on | off]
cmd_db:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifdef PLAT_TI
        ldr     r2, [r11, #MW_CLAIMED]    @ no doorbell (ti_door): the ticker only
        cmp     r2, #0
        beq     5f
        .endif
        cmp     r1, #0
        beq     5f
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'n'                  @ "on"
        moveq   r1, #0
        movne   r1, #1
        ldr     r2, [r11, #MW_NODB]
        cmp     r1, r2
        beq     5f
        str     r1, [r11, #MW_NODB]       @ (the GIC can't disable an SGI:
        ldr     r0, [r11, #MW_SC]         @ the workers stop ringing instead)
        str     r1, [r0, #SC_NODB]
        dsb
        bl      addcb                     @ turned on: SWIs queued since the last
                                          @ tick didn't ring, and the ticker has
                                          @ just stopped looking for them
5:      PS      "MWC doorbell interrupt on core 0: "
        ldr     r0, [r11, #MW_NODB]
        cmp     r0, #0
        bne     1f
        PS      "on"
        b       2f
1:      PS      "off (serving from the ticker)"
2:      bl      pnl
        CLRV
        pop     {r7-r11, pc}

@ (b114) *MWCL2Prefetch [<hex>]: the L2C-310's Prefetch Control, shown or set.
cmd_l2pf:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifndef PLAT_A9
        adrl    r0, e_notimx
        b       cmd_err
        .else
        adrl    r7, a9_l2va
        ldr     r7, [r7]
        cmp     r7, #0
        beq     8f
        cmp     r1, #0
        beq     5f
        mov     r1, r0
        mov     r0, #16
        swi     XOS_ReadUnsigned          @ -> r2
        bvs     cmd_err
        bic     r2, r2, #0x40000000       @ no double linefill (erratum 752271)
        bic     r2, r2, #0x00800000       @ nor its incrementing form
        add     r3, r7, #0xF00
        mrs     r4, cpsr
        cpsid   i
        dsb
        str     r2, [r3, #0x60]           @ Prefetch Control
        dsb
        msr     cpsr_c, r4
5:      PS      "L2C-310 prefetch control &"
        add     r3, r7, #0xF00
        ldr     r0, [r3, #0x60]
        bl      phex
        PS      ", aux &"
        ldr     r0, [r7, #0x104]
        bl      phex
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
8:      PS      "MWC: no L2C-310 mapped"
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
        .endif

@ (b100) *MWCClockHold [on | off]
cmd_ch:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'n'                  @ "on"
        moveq   r1, #0
        movne   r1, #1
        str     r1, [r11, #MW_NOHOLD]     @ (the ticker puts 'slow' back)
5:      PS      "MWC CPU clock hold: "
        ldr     r0, [r11, #MW_NOHOLD]
        cmp     r0, #0
        bne     1f
        PS      "on"
        b       2f
1:      PS      "off (MWC leaves the CPU speeds alone)"
2:      PS      "; held now: "
        ldr     r0, [r11, #MW_BOOSTED]
        bl      pdec
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
