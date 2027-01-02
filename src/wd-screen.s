@ MWC, wd-screen.s: the worker cores: the watchdog and the report it draws.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ (0.25) The watchdog, on a worker (r12 = D2). Keeps every register. With
@ D2_WDMW set: the generic timer's event stream wakes idle workers (about
@ every 1.2 ms), and if core 0's ticker (MW_SMPTK, every 2 cs) hasn't moved
@ for MW_WDLIM, one worker draws the record on the screen, once.
wd_check:
        push    {r0-r11, lr}
        ldr     r11, [r12, #D2_WDMW]
        cmp     r11, #0
        beq     9f
        ldr     r0, [r11, #MW_WDON]
        cmp     r0, #0
        beq     9f
        RDCNT    r3, r4
        ldr     r0, [r12, #D2_WDLC]       @ (0.26) the longest gap between looks
        str     r3, [r12, #D2_WDLC]
        cmp     r0, #0
        beq     2f
        sub     r0, r3, r0
        ldr     r1, [r11, #MW_WDGAP]
        cmp     r0, r1
        strhi   r0, [r11, #MW_WDGAP]
2:      ldr     r0, [r11, #MW_WDFORCE]
        cmp     r0, #0
        mvnne   r5, #0                    @ (a test: MW_WDSIL -1)
        bne     5f
        ldr     r1, [r11, #MW_SMPTK]
        ldr     r2, [r11, #MW_WDSEEN]
        cmp     r1, r2
        beq     1f
        str     r1, [r11, #MW_WDSEEN]
        str     r3, [r11, #MW_WDT0]
        b       9f
1:      ldr     r5, [r11, #MW_WDT0]
        dmb                               @ (0.26) read the counter after WDT0:
        isb                               @ (0.29) and really after: a counter
        RDCNT    r3, r4       @ read isn't ordered by DMB alone
        sub     r5, r3, r5
        cmp     r5, #0                    @ (0.29) behind another core's reading
        blt     9f                        @ (by a tick): not a stop
        ldr     r6, [r11, #MW_WDLIM]
        cmp     r5, r6
        blo     9f
        ldr     r0, [r11, #MW_WDFIRED]    @ (0.26) drawn already: again each
        cmp     r0, #2                    @ second while core 0 stays stopped
        bne     5f                        @ (a window may have covered it)
        ldr     r0, [r11, #MW_WDLAST]
        sub     r0, r3, r0
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1
        blo     9f
        mov     r7, #2
        b       6f
5:      mov     r7, #0
6:      add     r0, r11, #MW_WDFIRED
7:      ldrex   r1, [r0]
        cmp     r1, r7
        bne     8f
        mov     r1, #1
        strex   r2, r1, [r0]
        cmp     r2, #0
        bne     7b
        dmb
        str     r5, [r11, #MW_WDSIL]
        bl      wd_draw
        RDCNT    r3, r4
        str     r3, [r11, #MW_WDLAST]
        mov     r0, #2                    @ drawn
        dmb
        str     r0, [r11, #MW_WDFIRED]
        b       9f
8:      clrex
9:      pop     {r0-r11, pc}

@ (0.26) Two copies: at the top and near the bottom (a GPU plane over part
@ of the screen hides what's under it).
wd_draw:
        push    {r0, r1, lr}
        mov     r0, #8
        str     r0, [r11, #MW_WDY]
        bl      wd_draw1
        ldr     r0, [r11, #MW_WDH]
        sub     r0, r0, #13*24+96
        cmp     r0, #13*24+16
        strge   r0, [r11, #MW_WDY]
        blge    wd_draw1
        pop     {r0, r1, pc}

@ Draw the record (r11 = MW) at y MW_WDY. Lines of text built in MW_WDBUF.
wd_draw1:
        push    {r0-r10, lr}
        ldr     r0, [r11, #MW_WDBPP]
        cmp     r0, #5
        cmpne   r0, #4
        bne     99f
        mov     r10, #0                   @ the row
        @ line 0
        add     r8, r11, #0x800           @ MW_WDBUF
        add     r8, r8, #MW_WDBUF-0x800
        mov     r9, r8
        adrl    r0, wds_title
        bl      wd_put
        ldr     r0, [r11, #MW_WDDRAWS]    @ (0.30) the draw number: if it stops
        add     r0, r0, #1                @ going up, the workers stopped too
        str     r0, [r11, #MW_WDDRAWS]
        bl      wd_dec
        mov     r0, #' '
        strb    r0, [r9], #1
        ldr     r0, [r11, #MW_WDSIL]
        cmn     r0, #1
        adrleq  r0, wds_test
        beq     1f
        adrl    r0, wds_stop
        bl      wd_put
        ldr     r0, [r11, #MW_WDSIL]
        ldr     r1, [r11, #MW_FREQ]
        mov     r2, #1000
        DIVU    r1, r1, r2
        DIVU    r0, r0, r1
        bl      wd_dec
        adrl    r0, wds_ms
1:      bl      wd_put
        bl      wd_line
        @ line 1: core 0's pcs at its last 4 ticks, newest first
        mov     r9, r8
        adrl    r0, wds_pcs
        bl      wd_put
        ldr     r4, [r11, #MW_WDPCI]
        mov     r5, #4
2:      sub     r4, r4, #1
        and     r1, r4, #3
        add     r1, r11, r1, lsl #3
        add     r1, r1, #MW_WDPC-1024
        add     r1, r1, #1024
        ldr     r0, [r1]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r1, #4]
        and     r0, r0, #0xFF
        bl      wd_hex2
        mov     r0, #' '
        strb    r0, [r9], #1
        subs    r5, r5, #1
        bne     2b
        bl      wd_line
        @ line 2: what MWC was serving
        mov     r9, r8
        adrl    r0, wds_serv
        bl      wd_put
        ldr     r4, [r11, #MW_SERVING]
        mov     r0, r4
        bl      wd_hex
        cmp     r4, #0
        beq     3f
        adrl    r0, wds_swi
        bl      wd_put
        ldr     r0, [r4, #T_SWI]
        bl      wd_hex
        adrl    r0, wds_r1
        bl      wd_put
        ldr     r0, [r4, #T_CTX+4]
        bl      wd_hex
3:      adrl    r0, wds_inup
        bl      wd_put
        ldr     r0, [r11, #MW_INUPC]
        bl      wd_hex2
        adrl    r0, wds_cbp
        bl      wd_put
        ldr     r0, [r11, #MW_CBPEND]
        bl      wd_hex2
        adrl    r0, wds_def
        bl      wd_put
        ldr     r0, [r11, #MW_DEFER]
        bl      wd_hex2
        bl      wd_line
        @ line 3: the task and the scheduler lock
        mov     r9, r8
        adrl    r0, wds_hold
        bl      wd_put
        ldr     r0, [r11, #MW_HOLD]
        bl      wd_hex
        adrl    r0, wds_lock
        bl      wd_put
        ldr     r4, [r11, #MW_SC]
        ldr     r0, [r4, #SC_LOCK]
        bl      wd_hex
        adrl    r0, wds_fwd
        bl      wd_put
        ldr     r0, [r4, #SC_FWDHEAD]
        bl      wd_hex
        bl      wd_line
        @ lines 4 and 5: the last 8 served inside GPU waits, newest first
        ldr     r4, [r11, #MW_INLOGN]
        mov     r6, #2
4:      mov     r9, r8
        adrl    r0, wds_in
        bl      wd_put
        mov     r5, #4
41:     sub     r4, r4, #1
        and     r1, r4, #7
        add     r1, r11, r1, lsl #3
        add     r1, r1, #MW_INLOG-1024
        add     r1, r1, #1024
        ldr     r0, [r1]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r1, #4]
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
        subs    r5, r5, #1
        bne     41b
        bl      wd_line
        subs    r6, r6, #1
        bne     4b
        @ (0.26) line 6: each worker's thread, and how long since it looked
        mov     r9, r8
        adrl    r0, wds_wk
        bl      wd_put
        RDCNT    r6, r7
        ldr     r7, [r11, #MW_FREQ]
        mov     r0, #1000
        DIVU    r7, r7, r0                @ ticks a ms
        mov     r5, #1
5:      ldr     r0, [r11, #MW_NW]
        cmp     r5, r0
        bhi     6f
        ldr     r4, [r11, #MW_WB]
        add     r4, r4, #WH_D2
        ldr     r4, [r4, r5, lsl #2]
        mov     r0, #'C'
        strb    r0, [r9], #1
        add     r0, r5, #'0'
        strb    r0, [r9], #1
        mov     r0, #' '
        strb    r0, [r9], #1
        ldr     r0, [r4, #D2_CUR]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r4, #D2_WDLC]
        cmp     r0, #0                    @ (not looked yet)
        moveq   r0, #'-'
        strbeq  r0, [r9], #1
        beq     7f
        sub     r0, r6, r0
        DIVU    r0, r0, r7
        bl      wd_dec
7:
        mov     r0, #' '
        strb    r0, [r9], #1
        strb    r0, [r9], #1
        add     r5, r5, #1
        b       5b
6:      adrl    r0, wds_gap
        bl      wd_put
        ldr     r0, [r11, #MW_WDGAP]
        DIVU    r0, r0, r7
        bl      wd_dec
        adrl    r0, wds_ms
        bl      wd_put
        bl      wd_line
        @ (0.27) line 7: the IRQ stack's last frame now, the SVC stack's top
        mov     r9, r8
        adrl    r0, wds_irqf
        bl      wd_put
        ldr     r4, [r11, #MW_IRQTOP]
        cmp     r4, #0                    @ (0.45) none (OS_CallEvery failed)
        adrleq  r4, wd_zero_top
        ldr     r0, [r4, #-4]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r4, #-12]
        and     r0, r0, #0xFF
        bl      wd_hex2
        adrl    r0, wds_svct
        bl      wd_put
        ldr     r0, [r11, #MW_SVCTOP]
        bl      wd_hex
        bl      wd_line
        @ lines 8 and 9: SWI calls still on the SVC stack, outermost first
        bl      wd_svcscan
        mov     r4, #0                    @ frame index
        mov     r6, #2
8:      mov     r9, r8
        adrl    r0, wds_swis
        bl      wd_put
        mov     r5, #5
81:     ldr     r0, [r11, #MW_WDFRN]
        cmp     r4, r0
        bhs     82f
        add     r1, r11, #0x800
        add     r1, r1, #MW_WDFR-0x800
        add     r1, r1, r4, lsl #3
        ldr     r0, [r1]
        bl      wd_hex
        mov     r0, #':'
        strb    r0, [r9], #1
        ldr     r0, [r1, #4]
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
        add     r4, r4, #1
        subs    r5, r5, #1
        bne     81b
82:     bl      wd_line
        subs    r6, r6, #1
        bne     8b
        @ (0.30) line 10: the GIC's active and pending interrupts 32-255
        @ (the words for 0-31 are each core's own; not shown)
        mov     r9, r8
        adrl    r0, wds_gic
        bl      wd_put
        ldr     r4, [r11, #MW_GICD]
        cmp     r4, #0
        beq     87f
        add     r5, r4, #0x300            @ GICD_ISACTIVERn
        bl      wd_gicw
        adrl    r0, wds_pend
        bl      wd_put
        add     r5, r4, #0x200            @ GICD_ISPENDRn
        bl      wd_gicw
87:     bl      wd_line
        @ lines 11 and 12: the top 20 words of the IRQ stack, newest frame at
        @ the top: lr and spsr of the interrupted code, and what IRQ handlers
        @ have pushed
        ldr     r4, [r11, #MW_IRQTOP]
        cmp     r4, #0                    @ (0.45) none: zeros
        adrleq  r4, wd_zero_top
        mov     r6, #2
88:     mov     r9, r8
        adrl    r0, wds_irqs
        bl      wd_put
        mov     r5, #10
89:     ldr     r0, [r4, #-4]!
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
        subs    r5, r5, #1
        bne     89b
        bl      wd_line
        subs    r6, r6, #1
        bne     88b
        dsb
99:     pop     {r0-r10, pc}

@ (0.30) Append "n:word " for each non-zero GIC word n (1-7) at r5.
wd_gicw:
        push    {r0-r2, lr}
        mov     r1, #1
1:      ldr     r2, [r5, r1, lsl #2]
        cmp     r2, #0
        beq     2f
        add     r0, r1, #'0'
        strb    r0, [r9], #1
        mov     r0, #':'
        strb    r0, [r9], #1
        mov     r0, r2
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
2:      add     r1, r1, #1
        cmp     r1, #8
        blo     1b
        pop     {r0-r2, pc}

@ (0.27) Find SWI entry frames on core 0's SVC stack: the kernel pushes
@ {SWI number, return address, r10, r11, r12}. A frame counts when the word
@ before its return address can be read here and is that SWI instruction.
@ Up to 10, from the top (outermost) down, into MW_WDFR.
wd_svcscan:
        push    {r0-r8, lr}
        mov     r8, #0
        ldr     r4, [r11, #MW_SVCTOP]
        cmp     r4, #0
        beq     9f
        sub     r5, r4, #0x1000           @ the bottom: one page, or two if
        sub     r0, r4, #0x2000           @ the page below can be read
        bl      wd_canread
        subeq   r5, r4, #0x2000
        sub     r4, r4, #20               @ the highest place a frame can be
1:      cmp     r4, r5
        blo     9f
        cmp     r8, #10
        bhs     9f
        ldr     r6, [r4]                  @ the SWI number?
        bic     r0, r6, #0x20000
        cmp     r0, #0x100000
        bhs     5f
        ldr     r7, [r4, #4]              @ the return address?
        tst     r7, #3
        bne     5f
        cmp     r7, #0x8000
        blo     5f
        sub     r0, r7, #4
        bl      wd_canread
        bne     5f
        ldr     r0, [r7, #-4]
        and     r1, r0, #0x0F000000
        cmp     r1, #0x0F000000
        bne     5f
        eor     r0, r0, r6
        lsls    r0, r0, #8                @ the low 24 bits match?
        bne     5f
        add     r1, r11, #0x800
        add     r1, r1, #MW_WDFR-0x800
        add     r1, r1, r8, lsl #3
        stmia   r1, {r6, r7}
        add     r8, r8, #1
        sub     r4, r4, #20               @ (past this frame)
        b       1b
5:      sub     r4, r4, #4
        b       1b
9:      str     r8, [r11, #MW_WDFRN]
        pop     {r0-r8, pc}

@ Z set if the word at r0 can be read here (a privileged read, ATS1CPR).
wd_canread:
        push    {r1, lr}
        mrs     r1, cpsr
        cpsid   i
        mcr     p15, 0, r0, c7, c8, 0
        isb
        mrc     p15, 0, lr, c7, c4, 0     @ PAR: bit 0 set = it would fault
        msr     cpsr_c, r1
        tst     lr, #1
        pop     {r1, pc}

@ Append the NUL-terminated string r0 at r9.
wd_put: push    {r1, lr}
1:      ldrb    r1, [r0], #1
        cmp     r1, #0
        strneb  r1, [r9], #1
        bne     1b
        pop     {r1, pc}
@ Append r0 as 8 hex digits (wd_hex) or 2 (wd_hex2) at r9.
wd_hex: push    {r1-r3, lr}
        mov     r2, #28
        b       1f
wd_hex2:
        push    {r1-r3, lr}
        mov     r2, #4
1:      mov     r1, r0, lsr r2
        and     r1, r1, #15
        cmp     r1, #10
        addlo   r1, r1, #'0'
        addhs   r1, r1, #'A'-10
        strb    r1, [r9], #1
        subs    r2, r2, #4
        bpl     1b
        pop     {r1-r3, pc}
@ Append r0 in decimal at r9.
wd_dec: push    {r0-r4, lr}
        mov     r3, #0
        mov     r4, #10
1:      DIVU    r1, r0, r4
        mls     r2, r1, r4, r0
        add     r2, r2, #'0'
        push    {r2}
        add     r3, r3, #1
        movs    r0, r1
        bne     1b
2:      pop     {r2}
        strb    r2, [r9], #1
        subs    r3, r3, #1
        bne     2b
        pop     {r0-r4, pc}

@ Draw the text r8..r9 as row r10 (then r10 += 1), white on dark red, at
@ twice the font's size: 16 x 24 pixels a character, from (8, 8).
@ r11 = MW. Registers: r12 the row's first screen line, r7 line length,
@ r6 log2 bpp, r5 the character's x, r4 the text, r3 colours.
wd_line:
        push    {r0-r12, lr}
        mov     r0, #0
        strb    r0, [r9]
        ldr     r12, [r11, #MW_WDSCR]
        ldr     r7, [r11, #MW_WDLL]
        ldr     r6, [r11, #MW_WDBPP]
        mov     r0, #24
        mul     r0, r10, r0
        ldr     r1, [r11, #MW_WDY]
        add     r0, r0, r1                @ y of the row
        ldr     r1, [r11, #MW_WDH]
        add     r2, r0, #24
        cmp     r2, r1
        bhi     10f
        mla     r12, r0, r7, r12          @ the row's first line
        mov     r5, #8                    @ x in pixels
        mov     r4, r8
1:      ldrb    r0, [r4], #1
        cmp     r0, #0
        beq     9f
        ldr     r2, [r11, #MW_WDW]
        add     r1, r5, #16
        cmp     r1, r2
        bhi     9f
        bl      wd_glyph                  @ r0 -> the glyph's 12 rows
        mov     r1, #0                    @ screen line in the row, 0-23
2:      ldrb    r2, [r0, r1, lsr #1]      @ the glyph row's bits
        mla     r9, r1, r7, r12
        cmp     r6, #5
        addeq   r9, r9, r5, lsl #2
        addne   r9, r9, r5, lsl #1
        mov     lr, #0x80                 @ glyph column bit
3:      tst     r2, lr
        beq     4f
        cmp     r6, #5
        ldreq   r3, wd_white
        ldrne   r3, wd_white16
        b       5f
4:      cmp     r6, #5
        ldreq   r3, wd_red
        ldrne   r3, wd_red16
5:      streq   r3, [r9], #4              @ 32 bpp: 2 pixels
        streq   r3, [r9], #4
        strne   r3, [r9], #4              @ 16 bpp: 2 pixels in one word
        movs    lr, lr, lsr #1
        bne     3b
        add     r1, r1, #1
        cmp     r1, #24
        blo     2b
        add     r5, r5, #16
        b       1b
9:      mov     r1, #0                    @ clean what was drawn to memory, in
        cmp     r6, #5                    @ case the screen is cached here
        moveq   r3, r5, lsl #2
        movne   r3, r5, lsl #1
        moveq   r2, #8*4
        movne   r2, #8*2
11:     mla     r0, r1, r7, r12
        add     r4, r0, r3                @ the line's end
        add     r0, r0, r2
        bic     r0, r0, #63
12:     mcr     p15, 0, r0, c7, c10, 1    @ DCCMVAC
        add     r0, r0, #64
        cmp     r0, r4
        blo     12b
        add     r1, r1, #1
        cmp     r1, #24
        blo     11b
        dsb
10:     pop     {r0-r12, lr}
        add     r10, r10, #1
        mov     pc, lr

@ r0 = a character -> r0 = its glyph (unknown: space).
wd_glyph:
        push    {r1-r3, lr}
        cmp     r0, #'a'
        subhs   r0, r0, #0x20
        adrl    r1, wd_chars
        mov     r2, #0
1:      ldrb    r3, [r1, r2]
        cmp     r3, #0
        moveq   r2, #36                   @ (space)
        beq     2f
        cmp     r3, r0
        addne   r2, r2, #1
        bne     1b
2:      adrl    r0, wd_font
        mov     r1, #12
        mla     r0, r2, r1, r0
        pop     {r1-r3, pc}

wd_white:   .word 0x00FFFFFF
wd_red:     .word 0x00000080
wd_white16: .word 0x7FFF7FFF
wd_red16:   .word 0x00100010
wds_title:  .asciz "MWC WATCHDOG: "
wds_test:   .asciz "TEST (NOT A HANG)"
wds_stop:   .asciz "CORE 0 STOPPED: NO TICK FOR "
wds_ms:     .asciz " MS"
wds_pcs:    .asciz "CORE 0 PC/MODE, LAST TICKS: "
wds_serv:   .asciz "SERVING "
wds_swi:    .asciz " SWI "
wds_r1:     .asciz " R1 "
wds_inup:   .asciz "  IN GPU WAIT "
wds_cbp:    .asciz " CB "
wds_def:    .asciz " DEFER "
wds_hold:   .asciz "CORE 0 TASK "
wds_lock:   .asciz "  SCHED LOCK "
wds_fwd:    .asciz "  FWD QUEUE "
wds_in:     .asciz "INSIDE GPU WAITS: "
wds_wk:     .asciz "WORKERS THREAD/MS SINCE LOOK: "
wds_irqf:   .asciz "LAST IRQ FRAME NOW: "
wds_svct:   .asciz "  SVC STACK TOP "
wds_swis:   .asciz "SWIS ON SVC STACK (SWI:RET): "
wds_gic:    .asciz "GIC ACTIVE (WORD:BITS) "
wds_pend:   .asciz " PENDING "
wds_irqs:   .asciz "IRQ STACK: "
wds_gap:    .asciz "LONGEST GAP "
wd_chars:   .asciz "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ :/&.-(),"
            .balign 4
wd_font:   @ 8x12, one byte a row (bit 7 = left), for: 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ :/&.-(),
        .byte   0x00, 0x00, 0x38, 0x6C, 0x4C, 0x4C, 0x7C, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ '0'
        .byte   0x00, 0x00, 0x70, 0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x7C, 0x00, 0x00   @ '1'
        .byte   0x00, 0x00, 0x78, 0x0C, 0x0C, 0x08, 0x18, 0x30, 0x60, 0x7C, 0x00, 0x00   @ '2'
        .byte   0x00, 0x00, 0x78, 0x0C, 0x0C, 0x38, 0x0C, 0x0C, 0x0C, 0x78, 0x00, 0x00   @ '3'
        .byte   0x00, 0x00, 0x18, 0x18, 0x38, 0x68, 0x48, 0xFC, 0x08, 0x08, 0x00, 0x00   @ '4'
        .byte   0x00, 0x00, 0x78, 0x40, 0x40, 0x78, 0x0C, 0x0C, 0x0C, 0x78, 0x00, 0x00   @ '5'
        .byte   0x00, 0x00, 0x3C, 0x60, 0x40, 0x78, 0x6C, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ '6'
        .byte   0x00, 0x00, 0x7C, 0x0C, 0x18, 0x18, 0x18, 0x30, 0x30, 0x20, 0x00, 0x00   @ '7'
        .byte   0x00, 0x00, 0x38, 0x6C, 0x6C, 0x38, 0x6C, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ '8'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x4C, 0x7C, 0x0C, 0x08, 0x78, 0x00, 0x00   @ '9'
        .byte   0x00, 0x00, 0x30, 0x38, 0x38, 0x68, 0x6C, 0x7C, 0x4C, 0xC4, 0x00, 0x00   @ 'A'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x78, 0x4C, 0x44, 0x4C, 0x78, 0x00, 0x00   @ 'B'
        .byte   0x00, 0x00, 0x38, 0x64, 0x60, 0x60, 0x60, 0x60, 0x64, 0x38, 0x00, 0x00   @ 'C'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x4C, 0x4C, 0x4C, 0x4C, 0x78, 0x00, 0x00   @ 'D'
        .byte   0x00, 0x00, 0x7C, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x60, 0x7C, 0x00, 0x00   @ 'E'
        .byte   0x00, 0x00, 0x7C, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x60, 0x60, 0x00, 0x00   @ 'F'
        .byte   0x00, 0x00, 0x38, 0x64, 0x60, 0x40, 0x4C, 0x64, 0x64, 0x3C, 0x00, 0x00   @ 'G'
        .byte   0x00, 0x00, 0x4C, 0x4C, 0x4C, 0x7C, 0x4C, 0x4C, 0x4C, 0x4C, 0x00, 0x00   @ 'H'
        .byte   0x00, 0x00, 0x7C, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x7C, 0x00, 0x00   @ 'I'
        .byte   0x00, 0x00, 0x38, 0x08, 0x08, 0x08, 0x08, 0x08, 0x18, 0x78, 0x00, 0x00   @ 'J'
        .byte   0x00, 0x00, 0x4C, 0x58, 0x78, 0x70, 0x78, 0x58, 0x4C, 0x4C, 0x00, 0x00   @ 'K'
        .byte   0x00, 0x00, 0x60, 0x60, 0x60, 0x60, 0x60, 0x60, 0x60, 0x7C, 0x00, 0x00   @ 'L'
        .byte   0x00, 0x00, 0xEC, 0xEC, 0xFC, 0xFC, 0xF4, 0xC4, 0xC4, 0xC4, 0x00, 0x00   @ 'M'
        .byte   0x00, 0x00, 0x64, 0x64, 0x64, 0x74, 0x5C, 0x5C, 0x4C, 0x4C, 0x00, 0x00   @ 'N'
        .byte   0x00, 0x00, 0x38, 0x6C, 0x4C, 0xCC, 0xCC, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ 'O'
        .byte   0x00, 0x00, 0x78, 0x6C, 0x6C, 0x6C, 0x78, 0x60, 0x60, 0x60, 0x00, 0x00   @ 'P'
        .byte   0x00, 0x00, 0x38, 0x6C, 0x4C, 0xCC, 0xCC, 0x4C, 0x6C, 0x38, 0x08, 0x00   @ 'Q'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x4C, 0x78, 0x58, 0x4C, 0x44, 0x00, 0x00   @ 'R'
        .byte   0x00, 0x00, 0x38, 0x60, 0x60, 0x70, 0x3C, 0x0C, 0x4C, 0x78, 0x00, 0x00   @ 'S'
        .byte   0x00, 0x00, 0xFC, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x00, 0x00   @ 'T'
        .byte   0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0x4C, 0x6C, 0x78, 0x00, 0x00   @ 'U'
        .byte   0x00, 0x00, 0xC4, 0x4C, 0x4C, 0x6C, 0x68, 0x38, 0x38, 0x38, 0x00, 0x00   @ 'V'
        .byte   0x00, 0x00, 0xC6, 0xC6, 0xF4, 0xF4, 0xFC, 0x6C, 0x6C, 0x6C, 0x00, 0x00   @ 'W'
        .byte   0x00, 0x00, 0xCC, 0x6C, 0x38, 0x30, 0x38, 0x38, 0x6C, 0xCC, 0x00, 0x00   @ 'X'
        .byte   0x00, 0x00, 0xC4, 0x6C, 0x68, 0x38, 0x30, 0x30, 0x30, 0x30, 0x00, 0x00   @ 'Y'
        .byte   0x00, 0x00, 0x7C, 0x0C, 0x18, 0x18, 0x30, 0x60, 0x60, 0x7C, 0x00, 0x00   @ 'Z'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00   @ ' '
        .byte   0x00, 0x00, 0x00, 0x00, 0x30, 0x30, 0x00, 0x00, 0x30, 0x30, 0x00, 0x00   @ ':'
        .byte   0x00, 0x00, 0x04, 0x08, 0x08, 0x10, 0x10, 0x30, 0x20, 0x60, 0x40, 0x00   @ '/'
        .byte   0x00, 0x00, 0x38, 0x68, 0x60, 0x70, 0xF6, 0xDC, 0xCC, 0x7C, 0x00, 0x00   @ '&'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x30, 0x30, 0x00, 0x00   @ '.'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00   @ '-'
        .byte   0x00, 0x18, 0x10, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x10, 0x18, 0x00   @ '('
        .byte   0x00, 0x20, 0x30, 0x10, 0x10, 0x18, 0x18, 0x10, 0x10, 0x30, 0x20, 0x00   @ ')'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x30, 0x30, 0x30, 0x20   @ ','
        .balign 4
