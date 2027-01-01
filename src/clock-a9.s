@ MWC, clock-a9.s: the i.MX6: the clock cap and the supply voltage with their *Commands, and the L2 prefetch (on a Pi the commands only say no).
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

        .ifdef  PLAT_A9
@ (b102) r0 = PMU_REG_CORE, r1 = steps: the ARM (bits 4:0) and SoC (22:18)
@ targets raised by r1 x 25 mV, not past 1300 mV (24); fields that are off
@ (0) or bypassed (31) left alone. Result in r0; keeps r1-r12.
volt_raise:
        push    {r2-r4, lr}
        mov     r4, #0                    @ field shift: 0, then 18
1:      lsr     r2, r0, r4
        and     r2, r2, #31
        cmp     r2, #1
        blo     2f
        cmp     r2, #30
        bhi     2f
        cmp     r2, #24
        bhs     2f                        @ already at or past the cap
        add     r2, r2, r1
        cmp     r2, #24
        movhi   r2, #24
        mov     r3, #31
        bic     r0, r0, r3, lsl r4
        orr     r0, r0, r2, lsl r4
2:      cmp     r4, #18
        moveq   r4, #99
        movne   r4, #18
        cmp     r4, #18
        beq     1b
        pop     {r2-r4, pc}

@ (b102) Every 2 cs on core 0 (r12 = MW): the brownout flags, and MWC's raise
@ put back if the HAL has set the targets again. Keeps every register.
volt_tick:
        push    {r0-r6, lr}
        mrs     r6, apsr
        ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r5, [r4, #HB_VANA]
        cmp     r5, #0
        beq     9f
        ldr     r0, [r4, #HB_VTK]
        add     r0, r0, #1
        str     r0, [r4, #HB_VTK]
        mov     r3, r0
        ldr     r2, [r12, #MW_SC]         @ (b128) and those with the clock capped
        cmp     r2, #0
        ldrne   r2, [r2, #SC_CAPPED]
        cmp     r2, #0
        ldrne   r1, [r4, #HB_VTKCAP]
        addne   r1, r1, #1
        strne   r1, [r4, #HB_VTKCAP]
        ldr     r0, [r5, #0x170]          @ MISC2: brownout status bits 3, 11, 19
        movw    r1, #0x0808
        movt    r1, #0x0008
        ands    r0, r0, r1
        beq     1f
        ldr     r1, [r4, #HB_VBOOR]
        orr     r1, r1, r0
        str     r1, [r4, #HB_VBOOR]
        ldr     r1, [r4, #HB_VBO]
        add     r1, r1, #1
        str     r1, [r4, #HB_VBO]
        cmp     r2, #0                    @ (b128) capped, when, and at what clock
        ldrne   r1, [r4, #HB_VBOCAP]
        addne   r1, r1, #1
        strne   r1, [r4, #HB_VBOCAP]
        str     r3, [r4, #HB_VBOLAST]
        bl      arm_khz
        mov     r1, #1000
        DIVU    r3, r3, r1
        str     r3, [r4, #HB_VBOMHZ]
1:      ldr     r1, [r4, #HB_VSTEP]
        cmp     r1, #0
        beq     9f
        ldr     r0, [r5, #0x140]          @ PMU_REG_CORE
        ldr     r2, [r4, #HB_VMINE]
        cmp     r0, r2
        beq     9f                        @ still MWC's
        str     r0, [r4, #HB_VBASE]       @ the HAL set it again: raise it again
        bl      volt_raise
        dsb
        str     r0, [r5, #0x140]
        dsb
        str     r0, [r4, #HB_VMINE]
        ldr     r0, [r4, #HB_VFIX]
        add     r0, r0, #1
        str     r0, [r4, #HB_VFIX]
9:      msr     apsr_nzcvq, r6
        pop     {r0-r6, pc}

@ r0 = a regulator target (0-31) -> printed as mV
volt_pmv:
        push    {r0, lr}
        cmp     r0, #0
        bne     1f
        PS      "off"
        pop     {r0, pc}
1:      cmp     r0, #31
        bne     2f
        PS      "bypassed"
        pop     {r0, pc}
2:      sub     r0, r0, #1
        mov     lr, #25
        mul     r0, r0, lr
        add     r0, r0, #700
        add     r0, r0, #25
        bl      pdec
        PS      " mV"
        pop     {r0, pc}
        .endif

@ (b102) *MWCVoltage [+<mV> | off]
cmd_volt:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifndef PLAT_A9
        adrl    r0, e_notimx
        b       cmd_err
        .else
        mov     r7, r0                    @ the argument
        mov     r8, r1                    @ its count
        ldr     r9, [r11, #MW_HIST]
        cmp     r9, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldr     r10, [r9, #HB_VANA]
        cmp     r10, #0
        bne     2f
        mov     r0, #13                   @ map CCM_ANALOG/PMU
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13
        bvs     cmd_err
        ldr     r0, [r3, #0x260]          @ DIGPROG: &0063xxxx 6Q, &0061xxxx 6DL/S
        lsr     r0, r0, #16
        cmp     r0, #0x63
        cmpne   r0, #0x61
        adrlne  r0, e_notimx
        bne     cmd_err
        mov     r10, r3
        str     r10, [r9, #HB_VANA]
2:      cmp     r8, #0
        beq     50f
        ldrb    r0, [r7]
        orr     r0, r0, #0x20
        cmp     r0, #'o'                  @ off
        bne     20f
        mrs     r3, cpsr
        cpsid   i
        ldr     r0, [r9, #HB_VSTEP]
        cmp     r0, #0
        beq     11f
        mov     r0, #0
        str     r0, [r9, #HB_VSTEP]
        ldr     r0, [r10, #0x140]
        ldr     r1, [r9, #HB_VMINE]
        cmp     r0, r1                    @ still MWC's: give the HAL's back
        ldreq   r0, [r9, #HB_VBASE]
        dsb
        streq   r0, [r10, #0x140]
        dsb
11:     msr     cpsr_c, r3
        b       50f
20:     ldrb    r0, [r7]
        cmp     r0, #'+'
        addeq   r7, r7, #1
        mov     r0, #10
        mov     r1, r7
        swi     XOS_ReadUnsigned
        bvs     cmd_err
        add     r2, r2, #12               @ to 25 mV steps, 1 to 3
        mov     r0, #25
        DIVU    r1, r2, r0
        cmp     r1, #1
        movlo   r1, #1
        cmp     r1, #3
        movhi   r1, #3
        ldr     r0, [r10, #0x140]
        and     r2, r0, #31               @ refuse off or bypassed regulators
        cmp     r2, #0
        cmpne   r2, #31
        beq     21f
        lsr     r2, r0, #18
        and     r2, r2, #31
        cmp     r2, #0
        cmpne   r2, #31
        beq     21f
        mrs     r3, cpsr
        cpsid   i
        ldr     r2, [r9, #HB_VSTEP]       @ already raising: start from the HAL's
        cmp     r2, #0
        beq     22f
        ldr     r2, [r9, #HB_VMINE]
        cmp     r0, r2
        ldreq   r0, [r9, #HB_VBASE]
22:     str     r0, [r9, #HB_VBASE]
        str     r1, [r9, #HB_VSTEP]
        bl      volt_raise
        dsb
        str     r0, [r10, #0x140]
        dsb
        str     r0, [r9, #HB_VMINE]
        msr     cpsr_c, r3
        b       50f
21:     adrl    r0, e_vbypass
        b       cmd_err
50:     PS      "i.MX6 CPU clock: PLL_ARM &"
        ldr     r0, [r10, #0]
        bl      phex
        PS      " = "
        and     r0, r0, #0x7F
        mov     r1, #12
        mul     r0, r0, r1
        bl      pdec
        PS      " MHz (before ARM_PODF)"
        bl      pnl
        PS      "Regulator targets (PMU_REG_CORE &"
        ldr     r7, [r10, #0x140]
        mov     r0, r7
        bl      phex
        PS      "): ARM "
        and     r0, r7, #31
        bl      volt_pmv
        PS      ", SoC "
        lsr     r0, r7, #18
        and     r0, r0, #31
        bl      volt_pmv
        bl      pnl
        PS      "MWC's raise: "
        ldr     r0, [r9, #HB_VSTEP]
        cmp     r0, #0
        bne     51f
        PS      "off (the HAL's values)"
        b       52f
51:     mov     r1, #25
        mul     r0, r0, r1
        PS      "+"
        bl      pdec
        PS      " mV over the HAL's (&"
        ldr     r0, [r9, #HB_VBASE]
        bl      phex
        PS      ": ARM "
        ldr     r0, [r9, #HB_VBASE]
        and     r0, r0, #31
        bl      volt_pmv
        PS      "), put back after a HAL change "
        ldr     r0, [r9, #HB_VFIX]
        bl      pdec
        PS      " times"
52:     bl      pnl
        PS      "Brownout (MISC2 &"
        ldr     r7, [r10, #0x170]
        mov     r0, r7
        bl      phex
        PS      "; detection on: ARM "
        tst     r7, #0x20
        bl      volt_yn
        PS      ", SoC "
        tst     r7, #0x200000
        bl      volt_yn
        PS      "): ticks with a status bit set "
        ldr     r0, [r9, #HB_VBO]
        bl      pdec
        PS      " of "
        ldr     r0, [r9, #HB_VTK]
        bl      pdec
        PS      " (bits seen &"
        ldr     r0, [r9, #HB_VBOOR]
        bl      phex
        PS      ")"
        bl      pnl
        PS      "  with the clock capped "  @ (b128)
        ldr     r0, [r9, #HB_VBOCAP]
        bl      pdec
        PS      " of "
        ldr     r0, [r9, #HB_VTKCAP]
        bl      pdec
        PS      ", not capped "
        ldr     r1, [r9, #HB_VBOCAP]      @ (the part first: a tick may come between)
        ldr     r0, [r9, #HB_VBO]
        sub     r0, r0, r1
        bl      pdec
        PS      " of "
        ldr     r1, [r9, #HB_VTKCAP]
        ldr     r0, [r9, #HB_VTK]
        sub     r0, r0, r1
        bl      pdec
        ldr     r0, [r9, #HB_VBOMHZ]
        cmp     r0, #0
        beq     53f
        PS      "; the last at "
        bl      pdec
        PS      " MHz, "
        ldr     r1, [r9, #HB_VBOLAST]
        ldr     r0, [r9, #HB_VTK]
        sub     r0, r0, r1
        mov     r1, #50                   @ 2 cs ticks
        DIVU    r0, r0, r1
        bl      pdec
        PS      " s ago"
53:     bl      pnl
        CLRV
        pop     {r7-r11, pc}
volt_yn:
        push    {lr}
        bne     1f
        PS      "no"
        pop     {pc}
1:      PS      "yes"
        pop     {pc}
        .endif

        .ifdef  PLAT_A9
@ (b103) Switch the ARM PLL to DIV_SELECT r0 the safe way: the cores onto
@ the step clock, the PLL reprogrammed and locked, the cores back. r5 = the
@ ANATOP mapping, r6 = the CCM's. IRQs must be off. Returns C clear if it
@ locked; C set if not (the PLL is then set back as it was). Keeps r0-r12.
cap_pll:
        push    {r0-r4, lr}
        ldr     r4, [r5, #0]              @ PLL_ARM as it is
        and     r1, r4, #0x7F
        cmp     r1, r0
        beq     8f                        @ already there
        ldr     r1, [r6, #0x0C]           @ CCSR: pll1_sw_clk_sel (bit 2) = the
        orr     r1, r1, #4                @ step clock (as Linux and U-Boot do)
        dsb
        str     r1, [r6, #0x0C]
        dsb
        ldr     r1, [r6, #0x0C]
        bic     r2, r4, #0x7F
        orr     r2, r2, r0
        str     r2, [r5, #0]
        dsb
        movw    r3, #(400000 & 0xFFFF)    @ wait for LOCK (bit 31): tens of us
        movt    r3, #(400000 >> 16)
1:      ldr     r2, [r5, #0]
        tst     r2, #0x80000000
        bne     2f
        subs    r3, r3, #1
        bne     1b
        str     r4, [r5, #0]              @ no lock: as it was
        dsb
        movw    r3, #(400000 & 0xFFFF)
        movt    r3, #(400000 >> 16)
3:      ldr     r2, [r5, #0]
        tst     r2, #0x80000000
        bne     4f
        subs    r3, r3, #1
        bne     3b
4:      bl      5f
        msr     cpsr_f, #0x20000000       @ C set: failed
        pop     {r0-r4, pc}
2:      bl      5f
8:      msr     cpsr_f, #0                @ C clear
        pop     {r0-r4, pc}
5:      ldr     r1, [r6, #0x0C]           @ the cores back onto the PLL
        bic     r1, r1, #4
        dsb
        str     r1, [r6, #0x0C]
        dsb
        ldr     r1, [r6, #0x0C]
        isb
        bx      lr

@ (b103) Wait about r0 counter ticks (EPIT2 / CNTVCT rate). Keeps r1-r12.
cap_wait:
        push    {r1-r5, lr}
        mov     r5, r0
        RDCNT   r3, r4
1:      RDCNT   r1, r2
        sub     r1, r1, r3
        cmp     r1, r5
        blo     1b
        pop     {r1-r5, pc}

@ (b103) Put the cap on: the clock down, then the regulators down to the
@ cap's step (never up). r4 = the history block, r12 = MW. IRQs off.
@ Returns C clear done, C set failed. Keeps r0-r12.
cap_on:
        push    {r0-r8, lr}
        ldr     r5, [r4, #HB_VANA]
        ldr     r6, [r4, #HB_CCM]
        RDCNT   r7, r8
        ldr     r0, [r5, #0]
        str     r0, [r4, #HB_HIPLL]
        ldr     r0, [r5, #0x140]
        ldr     r1, [r4, #HB_VSTEP]       @ (b118) with *MWCVoltage's raise on
        cmp     r1, #0                    @ it: the HAL's own value (cap_off
        beq     7f                        @ raises it again, and took the
        ldr     r1, [r4, #HB_VMINE]       @ raised one for the HAL's: a step
        cmp     r1, r0                    @ more each time)
        ldreq   r0, [r4, #HB_VBASE]
7:      str     r0, [r4, #HB_HIREG]
        ldr     r0, [r4, #HB_HIPLL]
        and     r0, r0, #0x7F
        ldr     r1, [r4, #HB_CAPDIV]
        cmp     r0, r1
        bls     6f                        @ already at or under the cap
        mov     r0, r1
        bl      cap_pll
        bcs     9f
        ldr     r0, [r5, #0x140]          @ then the regulators down to the
        ldr     r1, [r4, #HB_CAPSEL]      @ cap's step, field by field
        and     r2, r0, #31
        cmp     r2, #1
        blo     1f
        cmp     r2, #30
        bhi     1f
        cmp     r2, r1
        bichi   r0, r0, #31
        orrhi   r0, r0, r1
1:      lsr     r2, r0, #18
        and     r2, r2, #31
        cmp     r2, #1
        blo     2f
        cmp     r2, #30
        bhi     2f
        cmp     r2, r1
        bichi   r0, r0, #(31 << 18)
        orrhi   r0, r0, r1, lsl #18
2:      lsr     r2, r0, #9                @ (b105) and the PU's (GPU/VPU, bits
        and     r2, r2, #31               @ 13:9) as the HAL does at that speed
        cmp     r2, #1
        blo     3f
        cmp     r2, #30
        bhi     3f
        cmp     r2, r1
        bichi   r0, r0, #(31 << 9)
        orrhi   r0, r0, r1, lsl #9
3:      dsb
        str     r0, [r5, #0x140]
        dsb
        ldr     r1, [r4, #HB_VSTEP]       @ (*MWCVoltage: its tick sees a new
        cmp     r1, #0                    @ value and raises from this one)
6:      ldr     r0, [r4, #HB_CAPN]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPN]
        RDCNT   r0, r1
        sub     r0, r0, r7
        ldr     r1, [r4, #HB_CAPLONG]
        cmp     r0, r1
        strhi   r0, [r4, #HB_CAPLONG]
        msr     cpsr_f, #0
        pop     {r0-r8, pc}
9:      ldr     r0, [r4, #HB_CAPFAIL]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPFAIL]
        msr     cpsr_f, #0x20000000
        pop     {r0-r8, pc}

@ (b103) Take the cap off: the regulators back up first, a wait for them to
@ ramp, then the clock back up. r4 = the history block. IRQs off.
@ Keeps r0-r12.
cap_off:
        push    {r0-r8, lr}
        ldr     r5, [r4, #HB_VANA]
        ldr     r6, [r4, #HB_CCM]
        RDCNT   r7, r8
        ldr     r0, [r4, #HB_HIREG]
        ldr     r1, [r4, #HB_VSTEP]       @ *MWCVoltage on: its raise on top,
        cmp     r1, #0                    @ straight away
        blne    volt_raise
        dsb
        str     r0, [r5, #0x140]
        dsb
        cmp     r1, #0
        strne   r0, [r4, #HB_VMINE]
        ldrne   r1, [r4, #HB_HIREG]
        strne   r1, [r4, #HB_VBASE]
        ldr     r0, [r12, #MW_FREQ]       @ ~100 us for the regulators (25 mV
        movw    r1, #10000                @ per 2.7 us at the slowest step)
        DIVU    r0, r0, r1
        bl      cap_wait
        ldr     r0, [r4, #HB_HIPLL]
        and     r0, r0, #0x7F
        bl      cap_pll                   @ (a failed lock leaves the cap's
        ldrcs   r0, [r4, #HB_UNCAPFAIL]   @ clock: safe; b112 counted)
        addcs   r0, r0, #1
        strcs   r0, [r4, #HB_UNCAPFAIL]
        ldr     r0, [r4, #HB_UNCAPN]
        add     r0, r0, #1
        str     r0, [r4, #HB_UNCAPN]
        RDCNT   r0, r1
        sub     r0, r0, r7
        ldr     r1, [r4, #HB_CAPLONG]
        cmp     r0, r1
        strhi   r0, [r4, #HB_CAPLONG]
        pop     {r0-r8, pc}

@ (b128) The CPU clock now, from the CCM (as below). r12 = MW. Returns r3 = kHz,
@ or 0 before the CCM is mapped. Keeps the others; changes the flags.
arm_khz:
        push    {r0-r2, r4, lr}
        add     r4, r12, #MW_EXT
        mov     r3, #0
        ldr     r0, [r4, #EX_CCMVA]
        ldr     r1, [r4, #EX_ANAVA]
        cmp     r0, #0
        cmpne   r1, #0
        beq     9f
        ldr     r2, [r0, #0x0C]           @ CCSR
        tst     r2, #4                    @ pll1_sw_clk_sel: the step clock?
        beq     1f
        tst     r2, #0x100                @ step_sel: 0 the 24 MHz oscillator
        movweq  r3, #24000
        beq     2f
        movw    r3, #(396000 & 0xFFFF)    @ else PLL2 PFD2, 396 MHz (6Q/DL: bit 3
        movt    r3, #(396000 >> 16)       @ is reserved, the step mux only these)
        b       2f
1:      ldr     r3, [r1, #0]              @ PLL_ARM
        tst     r3, #0x10000              @ BYPASS: the 24 MHz oscillator
        movwne  r3, #24000
        bne     2f
        and     r3, r3, #0x7F             @ DIV_SELECT: 12,000 kHz each
        movw    r2, #12000
        mul     r3, r3, r2
2:      ldr     r2, [r0, #0x10]           @ CACRR: ARM_PODF, / (n + 1)
        and     r2, r2, #7
        add     r2, r2, #1
        DIVU    r3, r3, r2                @ the CPU clock, kHz
9:      pop     {r0-r2, r4, pc}

@ (b111, A9) The workers' slice follows the CPU clock. Their private timers
@ count at PERIPHCLK, half the CPU clock, so D2_SLICE (ticks a ms) set once
@ at load was 1 ms only at the load's speed: with the cap (852 MHz) or
@ Portable's idle speed it was up to 2.5x off. Every 2 cs (core 0's
@ ticker, r12 = MW) the CPU clock is worked out from the CCM: PLL_ARM
@ (24 MHz x DIV_SELECT / 2, or 24 MHz in bypass) or the step clock (CCSR
@ bit 2: 24 MHz or PLL2 PFD2 396 MHz), / (CACRR ARM_PODF + 1). A
@ new figure is used once two ticks agree (a speed change half done isn't
@ copied), written to every worker's D2_SLICE; each takes it at its next
@ slice. Keeps every register and the flags.
slice_track:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        add     r4, r12, #MW_EXT
        bl      arm_khz
        cmp     r3, #0
        beq     9f
        str     r3, [r4, #EX_ARMKHZ]
        lsr     r3, r3, #1                @ private timer ticks a ms
        movw    r2, #6000                 @ (sense: PERIPHCLK 6 to 600 MHz)
        cmp     r3, r2
        blo     9f
        movw    r2, #(600000 & 0xFFFF)
        movt    r2, #(600000 >> 16)
        cmp     r3, r2
        bhi     9f
        ldr     r2, [r4, #EX_SLICEP]
        str     r3, [r4, #EX_SLICEP]
        cmp     r2, r3                    @ two ticks agree?
        bne     9f
        ldr     r2, [r4, #EX_SLICE]
        cmp     r2, r3                    @ and it's new?
        beq     9f
        str     r3, [r4, #EX_SLICE]
        ldr     r2, [r4, #EX_SLICEN]
        add     r2, r2, #1
        str     r2, [r4, #EX_SLICEN]
        ldr     r0, [r12, #MW_WB]
        cmp     r0, #0
        beq     9f
        ldr     r1, [r12, #MW_NW]
        add     r0, r0, #WH_D2
        mov     r2, #1
3:      ldr     r4, [r0, r2, lsl #2]
        cmp     r4, #0
        strne   r3, [r4, #D2_SLICE]
        add     r2, r2, #1
        cmp     r2, r1
        bls     3b
9:      msr     cpsr_f, r5
        pop     {r0-r5, pc}

@ (b103) Core 0, from the doorbell IRQ and the ticker (r12 = MW): a worker
@ has work and the clock isn't capped yet: cap it and let the workers go.
@ A failed lock turns the cap off (the workers then run as before MWC 103).
@ Keeps every register.
cap_check:
        push    {r0-r4, lr}
        mrs     r3, cpsr
        ldr     r2, [r12, #MW_SC]
        cmp     r2, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPMODE]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        bne     9f
        ldr     r0, [r2, #SC_CAPREQ]
        cmp     r0, #0
        bne     1f
        ldr     r0, [r2, #SC_HEAD]
        ldr     r1, [r2, #SC_TAIL]
        cmp     r0, r1
        beq     9f
1:      ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        cpsid   i
        bl      cap_on
        mov     r0, #0
        movcs   r1, #0                    @ failed: cap mode off
        strcs   r1, [r2, #SC_CAPMODE]
        movcc   r1, #1
        strcc   r1, [r2, #SC_CAPPED]
        str     r0, [r4, #HB_CAPIDLE]
        str     r0, [r2, #SC_CAPREQ]
        ldr     r0, [r2, #SC_REL]         @ the workers look again
        add     r0, r0, #1
        str     r0, [r2, #SC_REL]
        dsb
        sev
9:      msr     cpsr_c, r3
        msr     cpsr_f, r3
        pop     {r0-r4, pc}

@ (b103) Core 0's ticker (r12 = MW): capped, and the workers idle with an
@ empty queue for 1 s: stop them starting anything (CAPPED = 0, checked in
@ pop under the lock), make sure no pop is in the middle, then full speed
@ back. Keeps every register.
cap_tick:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        ldr     r2, [r12, #MW_SC]
        cmp     r2, #0
        beq     9f
        ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPMODE]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r4, #HB_VANA]        @ something else moved the PLL above
        ldr     r0, [r0, #0]              @ the cap (Portable, the HAL): back
        and     r0, r0, #0x7F             @ down at once
        ldr     r1, [r4, #HB_CAPDIV]
        cmp     r0, r1
        bls     3f
        cpsid   i
        bl      cap_on
        ldr     r0, [r4, #HB_CAPRE]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPRE]
        msr     cpsr_c, r5
3:      bl      cap_idle                  @ r0 = 1 if every worker is idle
        cmp     r0, #0                    @ and the queue empty
        moveq   r0, #0
        streq   r0, [r4, #HB_CAPIDLE]
        beq     9f
        ldr     r0, [r4, #HB_CAPIDLE]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPIDLE]
        cmp     r0, #50                   @ 1 s
        blo     9f
        cpsid   i
        mov     r0, #0
        str     r0, [r2, #SC_CAPPED]
        dsb
        ldr     r0, [r2, #0]              @ the scheduler lock held? a pop may be
        cmp     r0, #0                    @ in the middle: try again next tick
        bne     7f
        dmb
        bl      cap_idle
        cmp     r0, #0
        beq     7f
        bl      cap_off
        mov     r0, #0
        str     r0, [r4, #HB_CAPIDLE]
        b       8f
7:      mov     r0, #1                    @ not now: still capped
        str     r0, [r2, #SC_CAPPED]
        ldr     r0, [r4, #HB_CAPBUSY]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPBUSY]
        dsb
        sev
8:      msr     cpsr_c, r5
9:      msr     cpsr_f, r5
        pop     {r0-r5, pc}

@ r2 = SC -> r0 = 1 if no worker runs a thread and the queue is empty.
@ Keeps r1-r12.
cap_idle:
        push    {r1, lr}
        mov     r0, #0
        ldr     r1, [r2, #SC_FWDHEAD]     @ (b104) threads waiting for core 0 to
        cmp     r1, #0                    @ run a SWI for them count as work
        bne     1f
        ldr     r1, [r2, #SC_LIVE]        @ (b105) and so does any live MWC
        cmp     r1, #0                    @ thread: a program using threads
        bne     1f                        @ stays capped till they've all ended
        ldr     r1, [r2, #SC_BUSY+4]
        cmp     r1, #0
        ldreq   r1, [r2, #SC_BUSY+8]
        cmpeq   r1, #0
        ldreq   r1, [r2, #SC_BUSY+12]
        cmpeq   r1, #0
        bne     1f
        ldr     r0, [r2, #SC_HEAD]
        ldr     r1, [r2, #SC_TAIL]
        cmp     r0, r1
        moveq   r0, #1
        movne   r0, #0
1:      pop     {r1, pc}

@ (b103) At MWC's exit (r11 = MW): cap off, full speed and Portable back.
cap_final:
        push    {r0-r5, r12, lr}
        mov     r12, r11
        ldr     r2, [r11, #MW_SC]
        ldr     r4, [r11, #MW_HIST]
        cmp     r2, #0
        cmpne   r4, #0
        beq     9f
        ldr     r0, [r4, #HB_CAPMHZ]
        cmp     r0, #0
        beq     9f
        bl      cap_stop
9:      pop     {r0-r5, r12, pc}

@ r2 = SC, r4 = history block, r12 = MW: cap mode off, the clock back if
@ capped, Portable's indices back. SVC, IRQs on at entry. Keeps r0-r12.
cap_stop:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        cpsid   i
        mov     r0, #0
        str     r0, [r2, #SC_CAPMODE]
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        blne    cap_off
        mov     r0, #0
        str     r0, [r2, #SC_CAPPED]
        str     r0, [r2, #SC_CAPREQ]
        str     r0, [r4, #HB_CAPMHZ]
        dsb
        sev
        msr     cpsr_c, r5
        mov     r0, #8                    @ Portable's slow/fast indices back
        ldr     r1, [r4, #HB_SAVSLOW]
        ldr     r2, [r4, #HB_SAVFAST]
        swi     0x62FCE                   @ XPortable_Speed2
        CLRV
        pop     {r0-r5, pc}
        .endif

        .ifdef  PLAT_A9
@ (b118) *MWCVoltage's raise off, the HAL's own regulator targets back (at
@ unload and at a restart; before, a reload raised the raised value again).
@ r11 = MW. Keeps every register.
volt_final:
        push    {r0-r5, lr}
        mrs     r3, cpsr
        ldr     r4, [r11, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #HB_VSTEP]
        ldr     r5, [r4, #HB_VANA]
        cmp     r0, #0
        cmpne   r5, #0
        beq     9f
        cpsid   i
        ldr     r0, [r5, #0x140]          @ PMU_REG_CORE: still MWC's value?
        ldr     r1, [r4, #HB_VMINE]
        cmp     r0, r1
        ldreq   r0, [r4, #HB_VBASE]
        dsb
        streq   r0, [r5, #0x140]
        dsb
        mov     r0, #0
        str     r0, [r4, #HB_VSTEP]
9:      msr     cpsr_c, r3
        msr     cpsr_f, r3
        pop     {r0-r5, pc}

@ (b118) At a restart: MWC's L2 prefetch setting back to the ROM's 0 (any
@ other value isn't MWC's). Keeps every register.
l2pf_off:
        push    {r0-r2, r4, lr}
        mrs     r2, cpsr
        adrl    r4, a9_l2va
        ldr     r4, [r4]
        cmp     r4, #0
        beq     9f
        add     r4, r4, #0xF00
        ldr     r0, [r4, #0x60]
        movw    r1, #0x000F
        movt    r1, #0x1000
        cmp     r0, r1
        moveq   r0, #0
        dsb
        streq   r0, [r4, #0x60]
        dsb
9:      msr     cpsr_f, r2
        pop     {r0-r2, r4, pc}

@ (b115) At load (r11 = MW): the L2C-310's data prefetch on, offset 15
@ (Prefetch Control &1000000F). ROOL's HAL leaves it off (0), so every L1
@ miss waited the whole DRAM latency: on the ARMX6, 16 MB reads went from
@ 139 to 393 MB/s with it on, and an 8 MB memset/memcpy stream from 454 to
@ 740 rounds; the MWCTest44/46 soak had no error (20 Dec 2026). Linux's
@ i.MX6 setting also turns on instruction prefetch; that adds nothing here
@ and was on in the one unexplained JIT failure, so it stays off, as does
@ double linefill (erratum 752271 on r3p1). MWC$L2Prefetch "off" (or 0)
@ before loading: not set, and MWC's own earlier setting is put back to 0.
@ Kept at unload (like WAITEN). Keeps every register.
l2pf_load:
        push    {r0-r6, lr}
        mrs     r6, cpsr
        adrl    r0, a9_l2va
        ldr     r4, [r0]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #0x100]          @ the L2 on?
        tst     r0, #1
        beq     9f
        add     r5, r11, #MW_EXT
        add     r4, r4, #0xF00
        ldr     r0, [r4, #0x60]           @ Prefetch Control as found
        str     r0, [r5, #EX_L2PF0]
        str     r0, [r5, #EX_L2PF1]
        sub     sp, sp, #16
        adrl    r0, str_l2pfvar
        mov     r1, sp
        mov     r2, #15
        mov     r3, #0
        mov     r4, #3                    @ expanded to a string
        swi     XOS_ReadVarVal
        movvs   r2, #0
        cmp     r2, #0
        ldrbne  r0, [sp]
        ldrbne  r1, [sp, #1]
        add     sp, sp, #16
        adrl    r4, a9_l2va
        ldr     r4, [r4]
        add     r4, r4, #0xF00
        beq     1f                        @ unset: on
        cmp     r0, #'0'                  @ "0" or "off"
        beq     3f
        orr     r0, r0, #0x20
        orr     r1, r1, #0x20
        cmp     r0, #'o'
        cmpeq   r1, #'f'
        bne     1f
3:
        ldr     r0, [r4, #0x60]           @ off: undo an earlier MWC's setting
        movw    r1, #0x000F               @ only (anything else is the HAL's)
        movt    r1, #0x1000
        cmp     r0, r1
        bne     9f
        mov     r0, #0
        b       2f
1:      movw    r0, #0x000F               @ data prefetch, offset 15
        movt    r0, #0x1000
2:      cpsid   i
        dsb
        str     r0, [r4, #0x60]
        dsb
        msr     cpsr_c, r6
        ldr     r0, [r4, #0x60]
        str     r0, [r5, #EX_L2PF1]
9:      msr     cpsr_f, r6
        pop     {r0-r6, pc}

@ (1.06) Callback after MWC's init (r12 = MW): turn the clock cap on, as
@ "*MWCClockCap <MHz>", on an i.MX6 Quad/DualLite. MWC$ClockCap sets the
@ speed ("852" when unset; 948 from 1.18 to 1.30) or "off" (or 0) leaves it off. On anything else
@ the command's own check refuses quietly. No errors reach anyone.
cap_auto:
        push    {r0-r6, lr}
        sub     sp, sp, #64
        adrl    r0, str_capvar
        add     r1, sp, #12               @ the value after "MWCClockCap "
        mov     r2, #30
        mov     r3, #0
        mov     r4, #3                    @ expanded to a string
        swi     XOS_ReadVarVal
        movvs   r2, #0
        add     r1, sp, #12
        cmp     r2, #0
        bne     1f
        mov     r0, #'8'                  @ unset: 852 (b131)
        strb    r0, [r1]
        mov     r0, #'5'
        strb    r0, [r1, #1]
        mov     r0, #'2'
        strb    r0, [r1, #2]
        mov     r2, #3
1:      add     r5, r1, r2                @ " { > null: }" after it: no output
        adrl    r6, str_capnull
3:      ldrb    r0, [r6], #1
        strb    r0, [r5], #1
        cmp     r0, #0
        bne     3b
        ldrb    r0, [r1]
        orr     r0, r0, #0x20
        cmp     r0, #'o'                  @ off
        cmpne   r0, #'0'
        beq     9f
        adrl    r0, str_capcmd            @ "MWCClockCap " in front
        mov     r1, sp
        mov     r2, #12
2:      ldrb    r3, [r0], #1
        strb    r3, [r1], #1
        subs    r2, r2, #1
        bne     2b
        mov     r0, sp
        swi     0x20005                   @ XOS_CLI
9:      add     sp, sp, #64
        CLRV
        pop     {r0-r6, pc}
str_capnull: .asciz " { > null: }"
str_l2pfvar: .asciz "MWC$L2Prefetch"
str_capvar: .asciz "MWC$ClockCap"
str_capcmd: .ascii "MWCClockCap "
        .balign 4
        .endif

@ (b103) *MWCClockCap [<MHz> | off]
cmd_cap:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifndef PLAT_A9
        adrl    r0, e_notimx
        b       cmd_err
        .else
        mov     r7, r0
        mov     r8, r1
        ldr     r9, [r11, #MW_HIST]
        cmp     r9, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        mov     r12, r11                  @ (the cap routines want r12 = MW)
        ldr     r10, [r9, #HB_VANA]       @ map ANATOP (as *MWCVoltage) and the CCM
        cmp     r10, #0
        bne     1f
        mov     r0, #13
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        bvs     cmd_err
        ldr     r0, [r3, #0x260]
        lsr     r0, r0, #16
        cmp     r0, #0x63
        cmpne   r0, #0x61
        adrlne  r0, e_notimx
        bne     cmd_err
        str     r3, [r9, #HB_VANA]
1:      ldr     r0, [r9, #HB_CCM]
        cmp     r0, #0
        bne     2f
        mov     r0, #13
        movw    r1, #(CCM_PHYS & 0xFFFF)
        movt    r1, #(CCM_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        bvs     cmd_err
        str     r3, [r9, #HB_CCM]
2:      cmp     r8, #0
        beq     50f
        ldr     r2, [r11, #MW_SC]
        ldrb    r0, [r7]
        orr     r0, r0, #0x20
        cmp     r0, #'o'
        bne     20f
        ldr     r0, [r9, #HB_CAPMHZ]      @ off
        cmp     r0, #0
        beq     50f
        ldr     r0, [r2, #SC_LIVE]
        cmp     r0, #0
        adrlne  r0, e_caplive
        bne     cmd_err
        mov     r4, r9
        bl      cap_stop
        b       50f
20:     mov     r0, #10                   @ <MHz>
        mov     r1, r7
        swi     XOS_ReadUnsigned
        bvs     cmd_err
        cmp     r2, #648
        blo     29f
        movw    r0, #996
        cmp     r2, r0
        bhi     29f
        mov     r0, #12                   @ DIV_SELECT = MHz / 12 (24 MHz x DIV / 2)
        DIVU    r1, r2, r0
        cmp     r1, #54
        blo     29f
        mul     r0, r1, r0
        str     r0, [r9, #HB_CAPMHZ]
        str     r1, [r9, #HB_CAPDIV]
        movw    r3, #852                  @ the regulator step the HAL uses
        cmp     r0, r3                    @ there: 1175 mV (19) to 852 MHz,
        movls   r1, #19                   @ 1225 mV (21) to 948, else 1250 (22)
        bls     21f
        movw    r3, #948
        cmp     r0, r3
        movls   r1, #21
        movhi   r1, #22
21:     str     r1, [r9, #HB_CAPSEL]
        ldr     r2, [r11, #MW_SC]
        ldr     r0, [r2, #SC_CAPMODE]
        cmp     r0, #0
        bne     22f                       @ already on: a new cap from the next switch
        mov     r0, #9                    @ hold Portable's slow at its fast, so
        swi     0x62FCE                   @ only MWC moves the clock
        bvs     cmd_err
        str     r1, [r9, #HB_SAVSLOW]
        str     r2, [r9, #HB_SAVFAST]
        mov     r1, r2
        mov     r0, #8
        swi     0x62FCE
        ldr     r0, [r9, #HB_CCM]         @ (b104, after the hold: the HAL's slow
        ldr     r1, [r0, #0x10]           @ setting may differ) the clock must
        tst     r1, #7                    @ come straight from the PLL: CACRR
        ldreq   r1, [r0, #0x0C]           @ ARM_PODF /1, CCSR on pll1_main
        tsteq   r1, #4
        beq     23f
        mov     r0, #8                    @ no: Portable back, refuse
        ldr     r1, [r9, #HB_SAVSLOW]
        ldr     r2, [r9, #HB_SAVFAST]
        swi     0x62FCE
        mov     r0, #0
        str     r0, [r9, #HB_CAPMHZ]
        b       29f
23:     ldr     r2, [r11, #MW_SC]
        mov     r0, #0
        str     r0, [r2, #SC_CAPPED]
        str     r0, [r2, #SC_CAPREQ]
        str     r0, [r9, #HB_CAPIDLE]
        dsb
        mov     r0, #1
        str     r0, [r2, #SC_CAPMODE]
        dsb
22:     b       50f
29:     adrl    r0, e_capbad
        b       cmd_err
50:     PS      "MWC clock cap: "
        ldr     r0, [r9, #HB_CAPMHZ]
        cmp     r0, #0
        bne     51f
        PS      "off"
        b       52f
51:     bl      pdec
        PS      " MHz while the workers have work ("
        ldr     r2, [r11, #MW_SC]
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        bne     53f
        PS      "not capped now"
        b       54f
53:     PS      "capped now"
54:     PS      "); capped "
        ldr     r0, [r9, #HB_CAPN]
        bl      pdec
        PS      " times, given back "
        ldr     r0, [r9, #HB_UNCAPN]
        bl      pdec
        PS      ", re-capped after another change "
        ldr     r0, [r9, #HB_CAPRE]
        bl      pdec
        PS      ", give-backs put off (lock held) "
        ldr     r0, [r9, #HB_CAPBUSY]
        bl      pdec
        PS      ", PLL lock failures capping "
        ldr     r0, [r9, #HB_CAPFAIL]
        bl      pdec
        PS      ", giving back "          @ (b112) left at the cap's clock
        ldr     r0, [r9, #HB_UNCAPFAIL]
        bl      pdec
        PS      "; longest switch "
        ldr     r0, [r9, #HB_CAPLONG]
        movw    r1, #1000                 @ ticks -> us (counter MHz)
        ldr     r2, [r11, #MW_FREQ]
        DIVU    r2, r2, r1
        DIVU    r2, r2, r1
        cmp     r2, #0
        moveq   r2, #1
        DIVU    r0, r0, r2
        bl      pdec
        PS      " us; Portable's slow/fast indices to restore "
        ldr     r0, [r9, #HB_SAVSLOW]
        bl      pdec
        PS      "/"
        ldr     r0, [r9, #HB_SAVFAST]
        bl      pdec
52:     bl      pnl
        ldr     r10, [r9, #HB_VANA]
        PS      "Clock now: PLL_ARM &"
        ldr     r0, [r10, #0]
        bl      phex
        PS      " = "
        and     r0, r0, #0x7F
        mov     r1, #12
        mul     r0, r0, r1
        bl      pdec
        PS      " MHz; regulators (PMU_REG_CORE &"
        ldr     r7, [r10, #0x140]
        mov     r0, r7
        bl      phex
        PS      "): ARM "
        and     r0, r7, #31
        bl      volt_pmv
        PS      ", SoC "
        lsr     r0, r7, #18
        and     r0, r0, #31
        bl      volt_pmv
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
        .endif
