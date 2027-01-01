@ MWC, init-a9.s: i.MX6 only: its timers, errata, clock rate, and the counter emulation.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

        .ifdef  PLAT_A9
@ (b61, A9) The timers. The ARMX6's CPU clock changes as it runs, and the
@ Cortex-A9's global and private timers run at half of it, so neither can
@ be the counter. The counter is the i.MX6's EPIT2 (HAL timer 2, found
@ stopped: the HAL has GPT as its centisecond timer) on ipg_clk, which
@ doesn't follow the CPU clock: a 32-bit down-counter, made 64-bit by
@ a9_cntupd every 2 cs (MW_CX*). The private timers (CBAR+&600) still
@ time slices; their rate is measured here, at load, for D2_SLICE (a
@ slice is longer while the CPU runs slower). r11 = MW. V set, r0 an
@ error, if it can't.
        .equ    EPIT2_PHYS, 0x020D4000
a9_tminit:
        push    {r0-r7, r12, lr}
        mrc     p15, 4, r1, c15, c0, 0    @ CBAR: the private memory region
        lsr     r1, r1, #13
        lsl     r1, r1, #13
        str     r1, [r11, #MW_GTPHYS]
        mov     r0, #13
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        bvs     9f
        add     r3, r3, #0x200
        adrl    r0, a9_gtva
        str     r3, [r0]
        mov     r0, #13
        movw    r1, #(EPIT2_PHYS & 0xFFFF)
        movt    r1, #(EPIT2_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        bvs     9f
        adrl    r0, a9_epva
        str     r3, [r0]
        ldr     r1, [r11, #MW_GTPHYS]     @ (b65) the GIC distributor
        add     r1, r1, #0x1000
        mov     r0, #13
        mov     r2, #0x1000
        swi     0x20068
        bvs     9f
        adrl    r0, a9_gicdva
        str     r3, [r0]
        ldr     r1, [r11, #MW_GTPHYS]     @ (b65) the L2C-310
        add     r1, r1, #0x2000
        mov     r0, #13
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0                    @ (none: CacheOp stays L1 only)
        adrl    r0, a9_l2va
        str     r3, [r0]
        mov     r0, #13                   @ (b72) the SRC (i.MX6: &020D8000),
        movw    r1, #0x8000               @ to hold the workers in reset at
        movt    r1, #0x020D               @ a restart
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0
        adrl    r0, a9_srcva
        str     r3, [r0]
        bl      a9_emuinit                @ (b69) the extension's block, and
        bvs     9f                        @ core 0's counter reads
        @ EPIT2: free running from &FFFFFFFF (set-and-forget, reload),
        @ ipg_clk, no interrupt. Left alone if a reload of MWC set it so.
        adrl    r3, a9_epva               @ (b67: the mappings above use r3)
        ldr     r3, [r3]
        ldr     r0, [r3, #0]              @ CR
        movw    r1, #0x000F
        movt    r1, #0x0300
        and     r2, r0, r1                @ EN ENMOD OCIEN RLD, CLKSRC
        movw    r1, #0x000B
        movt    r1, #0x0100               @ EN, ENMOD, RLD, CLKSRC = ipg_clk
        cmp     r2, r1
        ldreq   r2, [r3, #8]
        cmneq   r2, #1                    @ LR = &FFFFFFFF?
        beq     1f
        mov     r0, #0
        str     r0, [r3, #0]              @ stopped
        mvn     r0, #0
        str     r0, [r3, #8]              @ LR
        mov     r0, #1
        str     r0, [r3, #4]              @ SR: compare flag cleared
        movw    r0, #0x000A               @ ENMOD, RLD; prescaler 0; ipg_clk;
        movt    r0, #0x010C               @ counting in WAIT and DOZE modes too
        str     r0, [r3, #0]
        orr     r0, r0, #1                @ EN
        str     r0, [r3, #0]
1:      bl      a9_cntupd                 @ (the block keeps its words over a reload)
        @ (b110) The GPT (HAL timer 0: the centisecond tick, the monotonic
        @ time and the clock) keeps counting in WAIT mode. The HAL leaves
        @ GPT_CR's WAITEN (bit 3) clear and CCM_CLPCR's LPM at its reset
        @ value, WAIT, so whenever every core is in WFI the SoC enters WAIT
        @ and the GPT stops: RISC OS's clock loses the time the machine was
        @ idle (ROOL ticket #526). Linux sets WAITEN for this. Done with
        @ IRQs off, as the HAL's tick handler rewrites GPT_CR too. Kept at
        @ unload (it's a fix). A failed mapping leaves the GPT alone.
        mov     r0, #13
        movw    r1, #0x8000               @ GPT: &02098000
        movt    r1, #0x0209
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        bvs     4f
        mrs     r4, cpsr
        orr     r0, r4, #0x80             @ IRQs off
        msr     cpsr_c, r0
        add     r1, r11, #MW_EXT
        ldr     r0, [r3, #0]              @ GPT_CR
        str     r0, [r1, #EX_GPTCR]
        orr     r0, r0, #8                @ WAITEN
        str     r0, [r3, #0]
        ldr     r0, [r3, #0]
        str     r0, [r1, #EX_GPTCR+4]
        msr     cpsr_c, r4
4:      mov     r0, #13                   @ (b111) the CCM and CCM_ANALOG, for
        movw    r1, #(CCM_PHYS & 0xFFFF)  @ slice_track (none: slices stay as
        movt    r1, #(CCM_PHYS >> 16)     @ measured here)
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0
        add     r1, r11, #MW_EXT
        str     r3, [r1, #EX_CCMVA]
        mov     r0, #13
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0
        add     r1, r11, #MW_EXT
        str     r3, [r1, #EX_ANAVA]
        bl      l2pf_load                 @ (b115) the L2's data prefetch on
        CLRV
        @ core 0's private timer, briefly, for the private timers' rate
        adrl    r7, a9_gtva
        ldr     r7, [r7]
        add     r7, r7, #0x400
        mov     r0, #0
        str     r0, [r7, #8]              @ off
        mvn     r0, #0
        str     r0, [r7, #0]              @ load &FFFFFFFF
        mov     r0, #1
        str     r0, [r7, #12]
        str     r0, [r7, #8]              @ on, no IRQ, no reload
        @ both rates over 20 cs
        mov     r6, #0x8000000            @ (a bound: interrupts off would
        swi     XOS_ReadMonotonicTime     @ stop the clock)
        mov     r4, r0
2:      subs    r6, r6, #1
        beq     8f
        swi     XOS_ReadMonotonicTime
        cmp     r0, r4
        beq     2b
        mov     r4, r0
        bl      a9_rdcnt
        mov     r5, r0
        ldr     r2, [r7, #4]
        push    {r2}
3:      subs    r6, r6, #1
        beq     7f
        swi     XOS_ReadMonotonicTime
        sub     r0, r0, r4
        cmp     r0, #20
        blo     3b
        bl      a9_rdcnt
        ldr     r3, [r7, #4]              @ private timer: counted down
        pop     {r2}
        sub     r2, r2, r3                @ private timer ticks in 20 cs
        mov     r1, #0
        str     r1, [r7, #8]              @ core 0's private timer off again
        str     r1, [r7, #12]
        mov     r1, #1
        str     r1, [r7, #12]
        sub     r0, r0, r5                @ counter ticks in 20 cs
        bl      a9_rate
        str     r0, [r11, #MW_FREQ]
        mov     r0, r2
        bl      a9_rate
        str     r0, [r11, #MW_PTFREQ]
        ldr     r0, [r11, #MW_FREQ]
        cmp     r0, #0
        beq     8f
        CLRV
        pop     {r0-r7, r12, pc}
7:      pop     {r2}
8:      adrl    r0, e_gtrate
9:      str     r0, [sp]
        SETV
        pop     {r0-r7, r12, pc}


@ (b69, A9) Core 0's half of the counter read: a copy of this block in the
@ RMA, kept for good (MWC$A9Emu names it, and a reload of MWC uses it again),
@ on the undefined instruction vector (OS_ClaimProcessorVector). A user mode
@ MRRC p15, 1, Rt, Rt2, c14 (CNTVCT) is answered with the counter; anything
@ else goes on to the handler before it. It stays after MWC goes (as the
@ Pi's counter access does), so a program that has decided to read the
@ counter doesn't trap then. Its first words are the counter's 64-bit
@ extension (a9_cxblk points here): the seqlock count, top word and last
@ bottom word, kept by a9_cntupd every 2 cs while MWC is loaded and by
@ each read here.
        .balign 4
a9e_start:
        .word   0                         @ +0 seq
        .word   0                         @ +4 top word
        .word   0                         @ +8 last bottom word
        .word   0                         @ +12 EPIT2's logical address
a9e_prev: .word 0                         @ +16 the handler before this one
        .word   0x45435745                @ +20 "EWCE"
        .word   0                         @ +24 reads answered
a9e_h:  push    {r0-r12, lr}
        mrs     r0, spsr                  @ (b70) any mode but UND and FIQ (whose
        and     r1, r0, #0x1F             @ r8-r12 aren't these): the Pi lets
        cmp     r1, #0x1B                 @ privileged code read CNTVCT too, and
        cmpne   r1, #0x11                 @ UnixLib may in a callback
        beq     .Le_no
        movw    r1, #0xFC00
        movt    r1, #0x0600
        tst     r0, r1
        bne     .Le_no
        tst     r0, #0x20
        bne     .Le_t
        ldr     r2, [lr, #-4]             @ ARM: MRRC p15, 1, Rt, Rt2, c14
        movw    r3, #0x0FFF
        movt    r3, #0x0FF0
        and     r3, r2, r3
        movw    r1, #0x0F1E
        movt    r1, #0x0C50
        cmp     r3, r1
        bne     .Le_no
        lsr     r7, r2, #28               @ (b80) its condition: AL, or
        cmp     r7, #0xE                  @ tested against the caller's flags
        beq     .Lec_go                 @ (a conditional MRRC that fails
        cmp     r7, #0xF                  @ may still trap: then it does
        beq     .Le_no                  @ nothing). &F: not this instruction
        mov     r9, #0
        msr     cpsr_f, r0
        adr     r8, .Lec_tab
        add     pc, r8, r7, lsl #3
.Lec_tab:
        moveq   r9, #1
        b       .Lec_chk
        movne   r9, #1
        b       .Lec_chk
        movhs   r9, #1
        b       .Lec_chk
        movlo   r9, #1
        b       .Lec_chk
        movmi   r9, #1
        b       .Lec_chk
        movpl   r9, #1
        b       .Lec_chk
        movvs   r9, #1
        b       .Lec_chk
        movvc   r9, #1
        b       .Lec_chk
        movhi   r9, #1
        b       .Lec_chk
        movls   r9, #1
        b       .Lec_chk
        movge   r9, #1
        b       .Lec_chk
        movlt   r9, #1
        b       .Lec_chk
        movgt   r9, #1
        b       .Lec_chk
        movle   r9, #1
        b       .Lec_chk
.Lec_chk:
        cmp     r9, #0
        ldmfdeq sp!, {r0-r12, pc}^      @ condition failed: on to the next
.Lec_go:
        ubfx    r4, r2, #12, #4
        ubfx    r5, r2, #16, #4
        mov     r6, #0
        b       .Le_go
.Le_t:    ldrh    r2, [lr, #-2]             @ Thumb-2: EC5x xF1E
        ldrh    r3, [lr]
        bic     r1, r2, #0xF
        movw    r7, #0xEC50
        cmp     r1, r7
        bne     .Le_no
        movw    r1, #0x0FFF
        and     r1, r3, r1
        movw    r7, #0x0F1E
        cmp     r1, r7
        bne     .Le_no
        and     r5, r2, #0xF
        ubfx    r4, r3, #12, #4
        mov     r6, #2
.Le_go:   cmp     r4, #13                   @ r0-r12 only, two different ones
        bhs     .Le_no
        cmp     r5, #13
        bhs     .Le_no
        cmp     r4, r5
        beq     .Le_no
        adr     r7, a9e_start
        ldr     r3, [r7, #12]
        ldr     r0, [r3, #16]             @ EPITCNR
        mvn     r0, r0
        ldr     r1, [r7, #4]
        ldr     r2, [r7, #8]
        cmp     r0, r2
        addlo   r1, r1, #1                @ it wrapped since the last look
        ldr     r8, [r7, #0]              @ (a writer, as a9_cntupd: IRQs are
        add     r8, r8, #1                @ off here, so not inside it)
        str     r8, [r7, #0]
        dmb
        str     r1, [r7, #4]
        str     r0, [r7, #8]
        dmb
        add     r8, r8, #1
        str     r8, [r7, #0]
        ldr     r8, [r7, #24]
        add     r8, r8, #1
        str     r8, [r7, #24]
        str     r0, [sp, r4, lsl #2]
        str     r1, [sp, r5, lsl #2]
        ldr     lr, [sp, #52]
        add     lr, lr, r6
        str     lr, [sp, #52]
        ldmfd   sp!, {r0-r12, pc}^
.Le_no: pop     {r0-r12, lr}
        ldr     pc, a9e_prev
        .balign 4
a9e_end:
        .equ    A9E_SIZE, a9e_end - a9e_start
        .equ    A9E_H, a9e_h - a9e_start
        .equ    A9E_ROOM, 512             @ (b70) the block's size: later code fits

@ (b95) The Cortex-A9 errata workarounds Linux sets in the diagnostic
@ register on every core (r2p* parts, as the i.MX6's r2p10): 743622 (bit 6,
@ store buffer data corruption), 751472 (bit 11), 761320 (bit 21, full-line
@ writes from two cores: SCU deadlock), 794072 (bit 4), 845369 (bit 22).
@ The ARMX6's boot loader set only bits 11 and 22, and on core 0 only.
@ Sets them on core 0 now (IRQs off) and returns them in r0 for the workers'
@ stage 1. Not an r2 Cortex-A9: r0 = 0, nothing changed. Keeps r1-r12.
a9_errata:
        push    {r1-r3, lr}
        mov     r0, #0
        mrc     p15, 0, r1, c0, c0, 0     @ MIDR: ARM, Cortex-A9, variant 2
        movw    r2, #0xFFF0
        movt    r2, #0xFFF0
        and     r1, r1, r2
        movw    r2, #0xC090
        movt    r2, #0x4120
        cmp     r1, r2
        bne     9f
        mrs     r3, cpsr
        cpsid   i
        mrc     p15, 0, r1, c15, c0, 1
        str     r1, [r11, #MW_DIAG]
        movw    r0, #0x0850               @ bits 4, 6, 11
        movt    r0, #0x0060               @ bits 21, 22
        orr     r1, r1, r0
        dsb
        mcr     p15, 0, r1, c15, c0, 1
        isb
        mrc     p15, 0, r1, c15, c0, 1
        str     r1, [r11, #MW_DIAG+4]
        adrl    r2, a9_gtva               @ (b99) erratum 764369 (i.MX6
        ldr     r2, [r2]                  @ ERR004325): bit 0 of the SCU's
        cmp     r2, #0                    @ diagnostic register (PERIPHBASE
        beq     8f                        @ +&30), as Linux sets it. The
        sub     r2, r2, #0x200            @ mapping is CBAR's 4 KB page
        ldr     r1, [r2, #0x30]
        str     r1, [r11, #MW_SCUD]
        orr     r1, r1, #1
        dsb
        str     r1, [r2, #0x30]
        dsb
        ldr     r1, [r2, #0x30]
        str     r1, [r11, #MW_SCUD+4]
8:      msr     cpsr_c, r3
9:      pop     {r1-r3, pc}

str_a9e: .asciz "MWC$A9Emu"
        .balign 4

@ (b69) The block above: found again (MWC$A9Emu, its marker) or made and
@ put on the undefined instruction vector. r11 = MW. -> a9_cxblk set.
@ V set, r0 an error, if it can't.
a9_emuinit:
        push    {r0-r6, lr}
        mov     r5, #0                    @ (b70) an older block to take words from
        sub     sp, sp, #16
        adrl    r0, str_a9e
        mov     r1, sp
        mov     r2, #15
        mov     r3, #0
        mov     r4, #3                    @ expanded
        swi     XOS_ReadVarVal
        bvs     2f
        mov     r0, #0
        strb    r0, [sp, r2]
        mov     r0, #16
        mov     r1, sp
        swi     XOS_ReadUnsigned
        bvs     2f
        tst     r2, #3
        bne     2f
        mov     r6, r2
        mov     r5, #0
        ldr     r0, [r6, #20]             @ (the variable is ours, set this boot)
        movw    r1, #0x5745
        movt    r1, #0x4543
        cmp     r0, r1
        bne     2f
        ldr     r0, [r6, #-4]             @ (b70) the heap block's size: room
        sub     r0, r0, #4                @ for this MWC's code? If not, a new
        cmp     r0, #A9E_SIZE             @ block in front of it (the old one
        movlo   r5, r6                    @ stays on the vector behind ours,
        blo     2f                        @ its words copied)
        adrl    r1, a9e_start             @ (b70) found, still on the vector:
        mov     r3, #A9E_H                @ this MWC's code in it (IRQs off:
        mrs     r4, cpsr                  @ the words above it stay)
        cpsid   i
4:      ldr     r0, [r1, r3]
        str     r0, [r6, r3]
        add     r3, r3, #4
        cmp     r3, #A9E_SIZE
        blo     4b
        msr     cpsr_c, r4
        mov     r0, #1
        mov     r1, r6
        add     r2, r6, #A9E_SIZE
        sub     r2, r2, #4
        swi     XOS_SynchroniseCodeAreas
        b       5f
2:      mov     r0, #6                    @ make it
        mov     r3, #A9E_ROOM
        swi     XOS_Module
        bvs     9f
        mov     r6, r2
        adrl    r1, a9e_start
        mov     r3, #0
3:      ldr     r0, [r1, r3]
        str     r0, [r6, r3]
        add     r3, r3, #4
        cmp     r3, #A9E_SIZE
        blo     3b
        adrl    r0, a9_epva
        ldr     r0, [r0]
        str     r0, [r6, #12]
        cmp     r5, #0                    @ (b70) an older block: its extension
        ldrne   r0, [r5, #4]              @ words, so the counter goes on
        strne   r0, [r6, #4]
        ldrne   r0, [r5, #8]
        strne   r0, [r6, #8]
        mov     r0, #1
        mov     r1, r6
        add     r2, r6, #A9E_SIZE
        sub     r2, r2, #4
        swi     XOS_SynchroniseCodeAreas
        mov     r0, #0x101                @ claim: undefined instruction
        add     r1, r6, #A9E_H
        swi     0x20069                   @ XOS_ClaimProcessorVector
        bvs     8f
        str     r1, [r6, #16]             @ the handler before ours
        mov     r0, r6                    @ MWC$A9Emu
        add     r1, sp, #0
        mov     r2, #16
        swi     XOS_ConvertHex8
        adrl    r0, str_a9e
        add     r1, sp, #0
        mov     r2, #8
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
5:      adrl    r0, a9_epva
        ldr     r0, [r0]
        str     r0, [r6, #12]             @ (the same mapping on a reload)
        adrl    r1, a9_cxblk
        str     r6, [r1]
        add     sp, sp, #16
        CLRV
        pop     {r0-r6, pc}
8:      mov     r1, r0
        mov     r0, #7
        mov     r2, r6
        swi     XOS_Module                @ (not on the vector: free it)
        mov     r0, r1
9:      add     sp, sp, #16
        str     r0, [sp]
        SETV
        pop     {r0-r6, pc}

@ r0 ticks in 20 cs -> r0 Hz, to the nearest 100 kHz. Keeps r1-r12.
a9_rate:
        push    {r1, lr}
        add     r0, r0, r0, lsl #2        @ a second
        movw    r1, #(50000 & 0xFFFF)
        movt    r1, #(50000 >> 16)
        add     r0, r0, r1
        add     r1, r1, r1                @ 100 kHz
        DIVU    r0, r0, r1
        mul     r0, r0, r1
        pop     {r1, pc}
        .endif
