@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ Additions By Martin Eastwood
@ SPDX-License-Identifier: MIT
@
@ From github.com/RiscOSOne/MWC (a8c02fa), brought up to MWC 1.36: the errors
@ are 64 to 77 (40 is in use), and the ways of stopping core 1 that his
@ released module doesn't use are left out (they're in his repository).
@ The code here is his, except what is marked (Andrew Youll): ti_unboot,
@ ti_failed, ti_rate, ti_door and the rest of core 0's doorbell, all of
@ "Cortex-A15 errata" and *MWCInfo's lines, and short parts inside his
@ routines. The whole list: titanium/CREDITS.md.
@
@ AM5728 platform code for MWC. The 5.31 Titanium HAL has no SMP startup
@ or doorbell device, but still owns the distributor and core 0's IRQs.
        .equ TI_GICD, 0x48211000
        .equ TI_WUGEN, 0x48281000
        .equ TI_SGI, 1
@ Core 0's doorbell (Andrew Youll): MPU_IRQ_159, GIC ID 191. Nothing is
@ wired to it (SPRUHZ6L table 17-2), and any core can make it pending by a
@ write to GICD_ISPENDR. RISC OS's HAL numbers it 159 and sends it to core 0.
        .equ TI_DOOR, 159
        .equ TI_DOORW, ((TI_DOOR + 32) / 32) * 4       @ its word in each GICD set
        .equ TI_DOORB, 1 << ((TI_DOOR + 32) % 32)      @ its bit there
        .equ TI_TIMER_PPI, 27             @ per-core virtual timer
        .equ TI_AUX_STATUS, 0x800
        .equ TI_AUX_ENTRY, 0x804
        .equ TI_C1_RSTCTRL, 0x810
        .equ TI_C1_RSTST, 0x814
        .equ TI_AUX_GP_RELEASE, 0x20
        .equ TI_COUNTER_HZ, 6144000       @ fixed AM5728 generic timer clock

        .macro TI_PRIMARY_CODE
ti_name: .asciz "SMPLib"
        .balign 4
        ERR e_ti_platform, 64, "MWC: this build requires Titanium and a Cortex-A15"
        ERR e_ti_coherency, 65, "MWC: Titanium core 0 is outside the coherent cluster"
        ERR e_ti_busy, 66, "MWC: Titanium core 1 was already released (cold restart required)"

@ Check the ROM's platform name and the CPU before touching board MMIO.
@ r7 = one worker on success. May clobber r0-r4, r8-r9 and r12.
ti_fs:  .asciz "MWC$TiTrial"
        .balign 4
        ERR e_ti_emu, 67, "MWC: Titanium hardware trial is not enabled"
        ERR e_ti_power, 70, "MWC: CPU1 power controller unavailable or not ON"
ti_identify:
        push    {lr}
        sub     sp, sp, #8
        adr     r0, ti_fs
        mov     r1, sp
        mov     r2, #4
        mov     r3, #0
        mov     r4, #0
        swi     XOS_ReadVarVal
        ldr     r1, [sp]
        add     sp, sp, #8
        bvs     .Ltrial_off
        cmp     r2, #3
        ubfx    r1, r1, #0, #24
        movw    r0, #0x3435
        movt    r0, #0x39
        cmpeq   r1, r0
        beq     .Ltrial_on
.Ltrial_off:
        adrl    r0, e_ti_emu
        b       .Lti_reject
.Ltrial_on:
        mov     r0, #18
        adr     r1, ti_name
        swi     XOS_Module
        adrvc   r0, e_ti_busy
        bvc     .Lti_reject
        mrc     p15, 0, r0, c0, c0, 0
        ubfx    r0, r0, #4, #12
        movw    r1, #0xc0f
        cmp     r0, r1
        bne     .Lti_wrong
        mrc     p15, 4, r0, c15, c0, 0    @ CBAR
        lsr     r0, r0, #15
        movw    r1, #(0x48210000 >> 15)
        cmp     r0, r1
        bne     .Lti_wrong
        mov     r0, #0
        mov     r8, #0
        mov     r9, #97                  @ HAL_PlatformName
        swi     XOS_Hardware
        bvs     .Lti_wrong
        cmp     r0, #0
        beq     .Lti_wrong
        ldr     r1, [r0]
        movw    r2, #0x6954
        movt    r2, #0x6174
        cmp     r1, r2
        bne     .Lti_wrong
        ldr     r1, [r0, #4]
        movw    r2, #0x696e
        movt    r2, #0x6d75
        cmp     r1, r2
        bne     .Lti_wrong
        ldrb    r1, [r0, #8]
        cmp     r1, #0
        bne     .Lti_wrong
        mov     r7, #1
        CLRV
        pop     {pc}
.Lti_wrong:
        adrl    r0, e_ti_platform
.Lti_reject:
        SETV
        pop     {pc}

@ Map the distributor and its banked CPU interface. Use the GIC's
@ interface count because the 5.31 HAL's CPUCount is a stub.
ti_platform:
        push    {lr}
        mov     r0, #13
        movw    r1, #(TI_GICD & 0xffff)
        movt    r1, #(TI_GICD >> 16)
        mov     r2, #0x2000
        swi     0x20068
        popvs   {pc}
        ldr     r0, [r3, #4]
        ubfx    r0, r0, #5, #3
        cmp     r0, #1
        adrlne  r0, e_nocores
        bne     .Lti_reject
        str     r3, [r11, #MW_DB]
        mov     r0, #1
        str     r0, [r11, #MW_NODB]       @ forwarded SWIs use the OS ticker
        mrc     p15, 0, r0, c1, c0, 1
        tst     r0, #0x40                @ ACTLR.SMP
        adrleq  r0, e_ti_coherency
        beq     .Lti_reject
        @ (Andrew Youll) TI's erratum i878 (SPRZ429): the processor can lock up
        @ when it writes to memory by both its paths at once. Bits 1 and 2 of
        @ this MPU_MA register make that far less likely. Left set for good.
        mov     r0, #13
        movw    r1, #0xF000
        movt    r1, #0x482A
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        bvs     1f
        ldr     r0, [r3, #0x400]
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_TI_MA0]
        orr     r0, r0, #6
        str     r0, [r3, #0x400]
        dsb     sy
        ldr     r0, [r3, #0x400]
        str     r0, [r1, #EX_TI_MA1]
1:      CLRV
        pop     {pc}

@ Map MPU_WUGEN and reject a previously released core before allocating
@ bootstrap RAM. On success, r0 is the MPU_WUGEN logical address.
ti_prepare_core:
        push    {lr}
        @ SPRUHZ6L tables 4-39 and 4-41. An echo page reading zero
        @ must never be mistaken for a completed OFF transition.
        mov     r0, #13
        movw    r1, #0x3000
        movt    r1, #0x4824
        mov     r2, #0x1000
        swi     0x20068
        popvs   {pc}
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_C1]
        mov     r0, #13
        movw    r1, #(TI_WUGEN & 0xffff)
        movt    r1, #(TI_WUGEN >> 16)
        mov     r2, #0x1000
        swi     0x20068
        popvs   {pc}
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_WUGEN]
        ldr     r0, [r3, #TI_AUX_STATUS]
        tst     r0, #0xf0
        adrlne  r0, e_ti_busy
        bne     .Lti_reject
        @ Leave C1 off across OS_Reset. Wake only on a new load with
        @ both boot words clear and the exact forced-off signature.
        ldr     r0, [r3, #TI_AUX_ENTRY]
        cmp     r0, #0
        adrlne  r0, e_ti_busy
        bne     .Lti_reject
        add     r0, r11, #MW_EXT
        ldr     r12, [r0, #EX_TI_C1]
        ldr     r0, [r12, #TI_C1_CTRL]
        movw    r1, #0x184
        movt    r1, #3
        cmp     r0, r1
        bne     .Lc1_check_on
        ldr     r0, [r12, #TI_C1_STAT]
        bic     r0, r0, #0x03000000
        cmp     r0, #0
        ldreq   r0, [r12, #TI_C1_CLK]
        cmpeq   r0, #3
        bne     .Lc1_bad
        @ Validate only. The bootstrap does not exist yet.
        b       .Lc1_ready
.Lc1_check_on:
        ldr     r0, [r12, #TI_C1_CTRL]
        movw    r1, #0x107
        movt    r1, #3
        cmp     r0, r1
        ldr     r2, [r12, #TI_C1_STAT]
        bic     r2, r2, #0x03000000
        cmpeq   r2, #0x37
        beq     .Lc1_ready
.Lc1_bad:
        adrl    r0, e_ti_power
        b       .Lti_reject
.Lc1_ready:
        mov     r0, r3
        CLRV
        pop     {pc}

@ r0 = MPU_WUGEN mapping, r1 = physical address of the stage-1 bootstrap.
ti_start_core:
        @ CPU1 may sample the boot words as soon as its clock starts.
        @ Publish the finished stage 1 before leaving OFF. Keep the
        @ cold path to a single release and never wake on stale words.
        push    {r4-r5, lr}
        mov     r4, r0
        mov     r5, r1
        add     r2, r11, #MW_EXT
        ldr     r12, [r2, #EX_TI_C1]
        ldr     r0, [r4, #TI_AUX_STATUS]
        tst     r0, #0xf0
        ldreq   r0, [r4, #TI_AUX_ENTRY]
        cmpeq   r0, #0
        adrlne  r0, e_ti_busy
        bne     .Lc1_fail
        ldr     r0, [r12, #TI_C1_CTRL]
        movw    r1, #0x184
        movt    r1, #3
        cmp     r0, r1
        bne     .Lc1_cold
        ldr     r0, [r12, #TI_C1_STAT]
        bic     r0, r0, #0x03000000
        cmp     r0, #0
        ldreq   r0, [r12, #TI_C1_CLK]
        cmpeq   r0, #3
        bne     .Lc1_failed
        mov     r0, #1
        str     r0, [r2, #EX_TI_ACTIVE]
        str     r5, [r4, #TI_AUX_ENTRY]
        dsb     sy
        ldr     r0, [r4, #TI_AUX_ENTRY]
        cmp     r0, r5
        bne     .Lc1_failed
        mov     r0, #2                   @ SW_WKUP
        str     r0, [r12, #TI_C1_CLK]
        dsb     sy
        RDCNT   r0, r1
        mov     r3, #0x1000000
.Lc1_wake:
        ldr     r2, [r12, #TI_C1_STAT]
        bic     r2, r2, #0x03000000
        cmp     r2, #0x37
        beq     .Lc1_restore
        subs    r3, r3, #1
        beq     .Lc1_failed
        RDCNT   r1, r2
        sub     r1, r1, r0
        cmp     r1, #(TI_COUNTER_HZ / 10)
        blo     .Lc1_wake
        b       .Lc1_failed
.Lc1_restore:
        movw    r0, #0x107
        movt    r0, #3
        str     r0, [r12, #TI_C1_CTRL]
        dsb     sy
        @ Re-enter the secondary reset path with its clock forced on.
        @ Leave AUX status clear until the local reset completes.
        mov     r0, #1
        str     r0, [r12, #TI_C1_RSTST]   @ clear stale status (W1C)
        dsb     sy
        ldr     r1, [r12, #TI_C1_RSTST]
        tst     r1, #1
        bne     .Lc1_failed
        str     r0, [r12, #TI_C1_RSTCTRL]
        dsb     sy
        ldr     r1, [r12, #TI_C1_RSTCTRL]
        cmp     r1, #1
        bne     .Lc1_failed
        mov     r0, #0
        str     r0, [r12, #TI_C1_RSTCTRL]
        dsb     sy
        ldr     r1, [r12, #TI_C1_RSTCTRL]
        cmp     r1, #0
        bne     .Lc1_failed
        RDCNT   r0, r1
        mov     r3, #0x1000000
.Lc1_reset_wait:
        ldr     r1, [r12, #TI_C1_RSTST]
        tst     r1, #1
        bne     .Lc1_reset_done
        subs    r3, r3, #1
        beq     .Lc1_failed
        RDCNT   r1, r2
        sub     r1, r1, r0
        cmp     r1, #(TI_COUNTER_HZ / 10)
        blo     .Lc1_reset_wait
        b       .Lc1_failed
.Lc1_reset_done:
        mov     r0, #3
        str     r0, [r12, #TI_C1_CLK]
        dsb     sy
        ldr     r0, [r12, #TI_C1_CTRL]
        movw    r1, #0x107
        movt    r1, #3
        cmp     r0, r1
        ldreq   r0, [r12, #TI_C1_STAT]
        bic     r0, r0, #0x03000000
        cmpeq   r0, #0x37
        bne     .Lc1_failed
        mov     r0, #TI_AUX_GP_RELEASE
        str     r0, [r4, #TI_AUX_STATUS]
        dsb     sy
        ldr     r0, [r4, #TI_AUX_STATUS]
        cmp     r0, #TI_AUX_GP_RELEASE
        bne     .Lc1_failed
        sev
        @ ON is a power observation, not a stage-1 acknowledgement.
        @ Send another event every 5 ms for at most 100 ms while the
        @ same bootstrap remains pending. Keep the normal READY check.
        RDCNT   r2, r3
        mov     r12, #0x1000000         @ independent stopped-clock bound
        mov     r3, #0                  @ first event immediately
.Lc1_notify:
        dmb     sy
        ldr     r0, [r6, #D1_PROG]
        cmp     r0, #0
        bne     .Lc1_notified
        subs    r12, r12, #1
        beq     .Lc1_failed
        RDCNT   r0, r1
        sub     r0, r0, r2
        cmp     r0, #(TI_COUNTER_HZ / 10)
        bhs     .Lc1_notified           @ caller still waits for READY
        cmp     r0, r3
        blo     .Lc1_notify
        add     r3, r0, #(TI_COUNTER_HZ / 200)
        ldr     r0, [r4, #TI_AUX_ENTRY]
        cmp     r0, r5
        ldreq   r0, [r4, #TI_AUX_STATUS]
        cmpeq   r0, #TI_AUX_GP_RELEASE
        bne     .Lc1_changed
        ldr     r0, [r6, #D1_PROG]
        cmp     r0, #0
        bne     .Lc1_notified
        mov     r0, #TI_AUX_GP_RELEASE
        str     r0, [r4, #TI_AUX_STATUS]
        dsb     sy
        sev
        b       .Lc1_notify
.Lc1_changed:
        @ Stop signalling if firmware has consumed or changed either
        @ word. Only the caller's progress and READY checks can succeed.
        dmb     sy
.Lc1_notified:
        CLRV
        pop     {r4-r5, pc}
.Lc1_failed:
        adrl    r0, e_ti_power
.Lc1_fail:
        SETV
        pop     {r4-r5, pc}
.Lc1_cold:
        mov     r0, #1
        str     r0, [r2, #EX_TI_ACTIVE]
        mov     r0, r4
        mov     r1, r5
        pop     {r4-r5, lr}
        str     r1, [r0, #TI_AUX_ENTRY]
        dsb     sy
        mov     r1, #TI_AUX_GP_RELEASE   @ AM5728 GP ROM secondary release
        str     r1, [r0, #TI_AUX_STATUS]
        dsb     sy
        sev
        CLRV
        bx      lr

ti_reset_syntax:
        .asciz "Syntax: *MWCReset"
ti_reset_help:
        .asciz "Stops CPU1 before restarting. If shutdown fails the desktop stays up."
        .balign 4
        ERR e_ti_kill, 77, "MWC can't be removed or replaced on a Titanium while core 1 runs: switch the computer off and on"
        ERR e_ti_start, 76, "MWC: core 1 didn't start, or didn't stop again. Switch the computer off and on before you restart it"

@ (Andrew Youll) Core 1 has read the ROM's words, or never will: clear the
@ one that says "go" (it outlasts a restart), or a restart MWC doesn't hear
@ of could send core 1 to memory that is something else's by then. The
@ address stays, so a second load still finds core 1 in use. r11 = MW.
@ Keeps every register and flag.
ti_unboot:
        push    {r0, r1, lr}
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_TI_WUGEN]
        mov     r1, #0
        str     r1, [r0, #TI_AUX_STATUS]
        dsb     sy
        pop     {r0, r1, pc}

@ (Andrew Youll) A load that failed once core 1 was let go (r0 = the error): stop it again,
@ as nothing of MWC will be left to do it at a restart. If it can't be
@ stopped, say what to do. Returns r0; keeps the rest.
ti_failed:
        push    {r0-r4, r12, lr}
        add     r4, r11, #MW_EXT
        ldr     r1, [r4, #EX_TI_ACTIVE]
        cmp     r1, #0
        beq     1f
        bl      ti_unboot
        bl      ti_stop
        bvc     1f
        adrl    r0, e_ti_start
        str     r0, [sp]
1:      pop     {r0-r4, r12, pc}

@ (Andrew Youll) How fast does the counter run? The ROM leaves CNTFRQ 0, and
@ RISC OS doesn't set the counter's increment, whose reset value is for a
@ crystal no Titanium has (SPRUHZ6L tables 4-4, 4-18, 4-20). So time it: 20 cs
@ of the monotonic clock. Within 1/64 of what MW_FREQ says: that stands. If
@ it can't be timed (no ticks), too. r11 = MW, SVC mode. Corrupts r0-r3.
ti_rate:
        push    {r4-r8, lr}
        mrs     r8, cpsr
        cpsie   i
        mov     r7, #0x1000000            @ (a limit, should the clock stand still)
        swi     0x20042                   @ XOS_ReadMonotonicTime
        mov     r4, r0
1:      subs    r7, r7, #1
        beq     9f
        swi     0x20042
        cmp     r0, r4
        beq     1b                        @ to the start of a centisecond
        RDCNT   r5, r6
        mov     r4, r0
2:      subs    r7, r7, #1
        beq     9f
        swi     0x20042
        sub     r1, r0, r4
        cmp     r1, #20
        blo     2b
        RDCNT   r0, r6
        sub     r0, r0, r5
        mov     r2, #100
        mul     r0, r0, r2
        udiv    r0, r0, r1                @ Hz
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_TI_RATE]
        ldr     r1, [r11, #MW_FREQ]
        subs    r2, r0, r1
        rsblo   r2, r2, #0
        cmp     r2, r1, lsr #6
        strhi   r0, [r11, #MW_FREQ]
9:      msr     cpsr_c, r8
        CLRV
        pop     {r4-r8, pc}

        ERR e_ti_stopping, 71, "MWC: CPU1 shutdown started. Use MWCReset to retry"
        ERR e_ti_ack, 72, "MWCReset cancelled: no CPU1 acknowledgement"
        ERR e_ti_active, 73, "MWCReset cancelled: CPU1 not active"
        ERR e_ti_arm, 74, "MWCReset cancelled: CPU1 power control did not latch"
        ERR e_ti_off, 75, "MWCReset cancelled: CPU1 did not power off"
ti_reset_command:
        push    {r1-r12,lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     .Lcmd_fail
        ldr     r10, [r11, #MW_SC]
        ldr     r0, [r10, #SC_LIVE]
        cmp     r0, #0
        adrlne  r0, e_inuse
        bne     .Lcmd_fail
        bl      ti_stop
        bvs     .Lcmd_fail
        mov     r0, #0
        swi     0x2006a                 @ XOS_Reset, only after OFF
        pop     {r1-r12,pc}
.Lcmd_fail:
        SETV
        pop     {r1-r12,pc}

@ r11 = workspace. Return V with a phase-specific error while the OS
@ still owns the worker allocation. A retry continues the same handshake.
@ EX_TI_ACTIVE: 1 running, 2 stopping, 0 confirmed off / never started.
ti_stop:
        push    {r4-r10,lr}
        add     r3, r11, #MW_EXT
        ldr     r0, [r3, #EX_TI_ACTIVE]
        cmp     r0, #0
        beq     .Lc1_done
        ldr     r10, [r11, #MW_SC]
        ldr     r8, [r3, #EX_TI_WUGEN]
        ldr     r9, [r3, #EX_TI_C1]
        cmp     r0, #1
        bne     .Lc1_resume
        mov     r0, #2
        str     r0, [r3, #EX_TI_ACTIVE]
        str     r8, [r10, #SC_A15DEV]     @ (Andrew Youll) for ti_reset_park (erratum 799270)
        dmb
        mov     r0, #1
        str     r0, [r10, #SC_RSTPARK]
        dsb     sy
.Lc1_resume:
        RDCNT   r4, r5
        mov     r5, #0x1000000          @ independent limit if CNTVCT stops
        ldr     r0, [r10, #SC_RSTPARK]
        cmp     r0, #3
        beq     .Lc1_off_wait
        cmp     r0, #2
        beq     .Lc1_prepare
        sev
        ldr     r0, [r11, #MW_DB]
        mov     r1, #2
        DBRING
.Lc1_ack:
        ldr     r0, [r10, #SC_RSTPARK]
        cmp     r0, #2
        beq     .Lc1_prepare
        adrl    r7, e_ti_ack
        bl      .Lc1_deadline
        b       .Lc1_ack
.Lc1_prepare:
        dmb     sy
        ldr     r0, [r9, #TI_C1_STAT]
        bic     r0, r0, #0x03000000
        cmp     r0, #0x37
        beq     .Lc1_request
        adrl    r7, e_ti_active
        bl      .Lc1_deadline
        b       .Lc1_prepare
.Lc1_request:
        @ SPRUHZ6L table 4-5 steps 6 and 7. Select OFF before FORCED_OFF.
        movw    r6, #0x104
        movt    r6, #3
        str     r6, [r9, #TI_C1_CTRL]
        dsb     sy
        orr     r6, r6, #0x80
        str     r6, [r9, #TI_C1_CTRL]
        dsb     sy
        mov     r0, #3
        str     r0, [r9, #TI_C1_CLK]
        dsb     sy
.Lc1_armed:
        ldr     r1, [r9, #TI_C1_CTRL]
        cmp     r1, r6
        ldreq   r1, [r9, #TI_C1_CLK]
        cmpeq   r1, #3
        beq     .Lc1_grant_wfi
        adrl    r7, e_ti_arm
        bl      .Lc1_deadline
        b       .Lc1_armed
.Lc1_grant_wfi:
        mov     r0, #3
        str     r0, [r10, #SC_RSTPARK]
        dsb     sy
.Lc1_off_wait:
        movw    r6, #0x184
        movt    r6, #3
        ldr     r0, [r9, #TI_C1_STAT]
        bic     r0, r0, #0x03000000     @ LASTPOWERSTATEENTERED is history
        cmp     r0, #0
        bne     .Lc1_wait_more
        dsb     sy
        ldr     r0, [r9, #TI_C1_CTRL]
        cmp     r0, r6
        bne     .Lc1_wait_more
        ldr     r0, [r9, #TI_C1_STAT]
        bic     r0, r0, #0x03000000
        cmp     r0, #0
        beq     .Lc1_off
.Lc1_wait_more:
        adrl    r7, e_ti_off
        bl      .Lc1_deadline
        b       .Lc1_off_wait
.Lc1_deadline:
        RDCNT   r0, r1
        sub     r0, r0, r4
        subs    r5, r5, #1
        movw    r1, #(TI_COUNTER_HZ & 0xffff)
        movt    r1, #(TI_COUNTER_HZ >> 16)
        cmpne   r0, r1      @ one second
        bxlo    lr
        mov     r0, r7
        SETV
        pop     {r4-r10,pc}
.Lc1_off:
        ldr     r7, [r8, #TI_AUX_STATUS]
        bic     r7, r7, #TI_AUX_GP_RELEASE
        str     r7, [r8, #TI_AUX_STATUS]
        dsb     sy
        str     r0, [r8, #TI_AUX_ENTRY]
        dsb     sy
        add     r3, r11, #MW_EXT
        str     r0, [r3, #EX_TI_ACTIVE]
.Lc1_done:
        CLRV
        pop     {r4-r10,pc}
ti_prereset:
        push    {r0-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     .Lti_reset_done
        @ A direct OS_Reset is already committed. Never release the
        @ worker image on failure. MWCReset stops CPU1 before OS_Reset.
        @ (Andrew Youll) But not for ever: core 1 may be past answering, and
        @ the HAL's reset is of the whole chip, core 1 too. With the ROM's
        @ "go" word cleared it then waits in the ROM.
        bl      ti_stop
        blvs    ti_stop
        blvs    ti_unboot
.Lti_reset_done:
        pop     {r0-r12, pc}
@ ---- Core 0's doorbell (Andrew Youll, 29 Dec 2026) --------------------
@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ Claim the spare line as any driver would, check that the HAL turned on
@ the one we meant and that it goes to core 0, and ring it once. If anything
@ isn't as expected, put it back and leave the ticker to serve the workers'
@ SWIs, as before. EX_TI_DOOR says how far it got (0: it works). Never an
@ error. r11 = MW; SVC mode, the workers started. Corrupts r0-r4, r8, r9, r12.
ti_door:
        push    {r5-r7, lr}
        ldr     r5, [r11, #MW_DB]
        add     r6, r11, #MW_EXT
        mov     r0, #1                    @ 1: another driver has the line
        str     r0, [r6, #EX_TI_DOOR]
        ldr     r0, [r5, #(0x100 + TI_DOORW)]          @ GICD_ISENABLER
        ldr     r1, [r5, #(0x200 + TI_DOORW)]          @ GICD_ISPENDR
        orr     r0, r0, r1
        ldr     r1, [r5, #(0x300 + TI_DOORW)]          @ GICD_ISACTIVER
        orr     r0, r0, r1
        tst     r0, #TI_DOORB
        bne     .Ldoor_out
        mov     r0, #2                    @ 2: RISC OS won't let us have it
        str     r0, [r6, #EX_TI_DOOR]
        mov     r8, #1
        mov     r9, #3                    @ HAL_IRQClear
        swi     XOS_Hardware
        bvs     .Ldoor_out
        str     r0, [r11, #MW_IRQCLR]
        str     r1, [r11, #MW_HALSB]
        mov     r0, #TI_DOOR
        str     r0, [r11, #MW_DEV0]
        adrl    r1, hub_irq
        mov     r2, r11
        swi     XOS_ClaimDeviceVector
        bvs     .Ldoor_out
        mov     r0, #3                    @ 3: the HAL turned on another line, or
        str     r0, [r6, #EX_TI_DOOR]     @ sends it elsewhere
        mov     r0, #TI_DOOR
        mov     r8, #0
        mov     r9, #1                    @ HAL_IRQEnable
        swi     XOS_Hardware
        bvs     .Ldoor_undo
        ldr     r0, [r5, #(0x100 + TI_DOORW)]
        tst     r0, #TI_DOORB
        beq     .Ldoor_undo
        ldrb    r0, [r5, #(0x800 + TI_DOOR + 32)]      @ GICD_ITARGETSR
        cmp     r0, #1
        bne     .Ldoor_undo
        mov     r0, #4                    @ 4: rung, and nothing came in 5 ms
        str     r0, [r6, #EX_TI_DOOR]
        ldr     r7, [r11, #MW_IRQS]
        mrs     r4, cpsr
        cpsie   i
        mov     r0, r5
        mov     r1, #1
        bl      ti_ring
        RDCNT   r8, r0
        ldr     r9, [r11, #MW_TPMS]
        add     r9, r9, r9, lsl #2
1:      ldr     r0, [r11, #MW_IRQS]
        cmp     r0, r7
        bne     2f
        RDCNT   r0, r1
        sub     r0, r0, r8
        cmp     r0, r9
        blo     1b
        msr     cpsr_c, r4
        b       .Ldoor_undo
2:      msr     cpsr_c, r4
        mov     r0, #1
        str     r0, [r11, #MW_CLAIMED]
        mov     r0, #0
        str     r0, [r6, #EX_TI_DOOR]
        str     r0, [r11, #MW_NODB]
        ldr     r1, [r11, #MW_SC]
        str     r0, [r1, #SC_NODB]        @ the worker may ring now
        dsb
        b       .Ldoor_out
.Ldoor_undo:
        mov     r0, #TI_DOOR
        mov     r8, #0
        mov     r9, #2                    @ HAL_IRQDisable
        swi     XOS_Hardware
        mov     r0, #TI_DOORB
        str     r0, [r5, #(0x280 + TI_DOORW)]          @ GICD_ICPENDR
        dsb
        mov     r0, #TI_DOOR
        adrl    r1, hub_irq
        mov     r2, r11
        swi     XOS_ReleaseDeviceVector
.Ldoor_out:
        CLRV
        pop     {r5-r7, pc}

@ ---- Cortex-A15 errata (Andrew Youll, 29 Dec 2026) --------------------
@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ The AM5728's cores are r2p2. ARM's list: ARM-EPM-028090.
@
@ 798181: after TLBI*IS and DSB, another core may still be finishing
@ accesses through the old translation. The cure, as Linux does it: a dummy
@ TLBIMVAIS and DSB here, then a DMB and CLREX on the other core before the
@ old page is used for anything else. REVIDR bit 4 set: a fixed chip, and
@ the dummy is enough. Core 1 does its part in l1_answer, from its doorbell
@ or its idle loop. Interrupts are off while we wait, at most 5 ms: a core 1
@ that can't answer (it is waiting for a lock we hold, say) is counted, and
@ we go on as MWC did without this. r11 = MW. Keeps every register and flag.
a15_tlb:
        push    {r0-r9, lr}
        mrs     r9, cpsr
        cpsid   i
        bl      a15_dummy
        mrc     p15, 0, r0, c0, c0, 6     @ REVIDR
        tst     r0, #0x10
        bne     .La15_out
        clrex                             @ (this core's part)
        dmb
        ldr     r8, [r11, #MW_SC]
        ldr     r7, [r11, #MW_WB]
        cmp     r8, #0
        cmpne   r7, #0
        beq     .La15_out                 @ (no worker yet)
        add     r6, r11, #MW_EXT
        ldr     r0, [r6, #EX_TI_ACTIVE]
        cmp     r0, #1
        bne     .La15_out                 @ (stopping, or off)
        ldr     r0, [r7, #WH_D2 + 4]
        cmp     r0, #0
        beq     .La15_out
        ldr     r1, [r0, #D2_READY]       @ (still starting)
        cmp     r1, #0
        beq     .La15_out
        ldr     r0, [r0, #D2_FAULT]       @ (stopped at a fault in MWC)
        cmp     r0, #0
        bne     .La15_out
        ldr     r5, [r8, #SC_A15REQ]
        add     r5, r5, #1
        dmb
        str     r5, [r8, #SC_A15REQ]
        dsb
        sev
        ldr     r0, [r11, #MW_DB]
        mov     r1, #2
        bl      ti_ring
        RDCNT   r4, r0
        ldr     r7, [r11, #MW_TPMS]
        add     r7, r7, r7, lsl #2
        ldr     r0, [r6, #EX_A15N]
        add     r0, r0, #1
        str     r0, [r6, #EX_A15N]
.La15_wait:
        ldr     r2, [r8, #SC_A15ACK]
        RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r2, r5
        beq     .La15_done
        cmp     r0, r7
        blo     .La15_wait
        ldr     r1, [r6, #EX_A15BAD]
        add     r1, r1, #1
        str     r1, [r6, #EX_A15BAD]
.La15_done:
        ldr     r1, [r6, #EX_A15MAX]
        cmp     r0, r1
        strhi   r0, [r6, #EX_A15MAX]
        dmb
.La15_out:
        msr     cpsr_cf, r9
        pop     {r0-r9, pc}

@ The dummy alone: for an address only this core uses.
a15_dummy:
        push    {r0}
        mov     r0, #0
        mcr     p15, 0, r0, c8, c3, 1     @ TLBIMVAIS
        dsb
        isb
        pop     {r0}
        bx      lr

@ *MWCInfo: what a tester should send. The settings are the ROM's: MWC only
@ reads them.
a15_info:
        push    {r4, r5, lr}
        add     r4, r11, #MW_EXT
        ldr     r4, [r4, #EX_A15N]
        RDCNT   r5, r0
        bl      a15_tlb                   @ (core 1's ACTLR, up to date)
        PS      "  Counter: "
        ldr     r0, [r11, #MW_FREQ]
        bl      pdec
        PS      " Hz in use, measured "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_TI_RATE]
        bl      pdec
        PS      ", CNTFRQ "
        mrc     p15, 0, r0, c14, c0, 0
        bl      pdec
        add     r0, r11, #MW_EXT          @ core 1 asked just now, and answered?
        ldr     r0, [r0, #EX_A15N]
        cmp     r0, r4
        beq     8f
        ldr     r4, [r11, #MW_SC]
        ldr     r0, [r4, #SC_A15REQ]
        ldr     r1, [r4, #SC_A15ACK]
        cmp     r0, r1
        bne     8f
        PS      "; core 1's less core 0's &"  @ (small, and not negative, if they agree)
        ldr     r0, [r4, #SC_A15CNT]
        sub     r0, r0, r5
        bl      phex
        b       9f
8:      PS      "; core 1's not known"
9:
        PS      "; NSACR &"               @ (bit 18: we may change ACTLR.SMP)
        mrc     p15, 0, r0, c1, c1, 2
        bl      phex
        bl      pnl
        PS      "  Cortex-A15: MIDR &"
        mrc     p15, 0, r0, c0, c0, 0
        bl      phex
        PS      ", REVIDR &"
        mrc     p15, 0, r0, c0, c0, 6
        bl      phex
        PS      ", L2ACTLR &"
        mrc     p15, 1, r0, c15, c0, 0
        mov     r4, r0
        bl      phex
        PS      ", L2CTLR &"
        mrc     p15, 1, r0, c9, c0, 2
        bl      phex
        PS      ", ACTLR core 0 &"
        mrc     p15, 0, r0, c1, c0, 1
        bl      phex
        PS      ", core 1 &"
        ldr     r0, [r11, #MW_SC]
        cmp     r0, #0
        ldrne   r0, [r0, #SC_A15ACR]
        bl      phex
        bl      pnl
        PS      "  Errata: 798870 "
        mrc     p15, 0, r0, c0, c0, 6
        tst     r0, #4                    @ REVIDR bit 2: a fixed chip
        beq     5f
        PS      "not needed"
        b       2f
5:      tst     r4, #0x80
        beq     1f
        PS      "on"
        b       2f
1:      PS      "NOT on (the ROM's job)"
2:      PS      "; 801819 "
        mrc     p15, 0, r0, c0, c0, 6
        tst     r0, #8                    @ REVIDR bit 3: a fixed chip
        beq     3f
        PS      "not needed"
        b       4f
3:      PS      "core 0 "
        mrc     p15, 0, r0, c1, c0, 1
        bl      a15_ws
        PS      ", core 1 "
        ldr     r0, [r11, #MW_SC]
        cmp     r0, #0
        ldrne   r0, [r0, #SC_A15ACR]
        bl      a15_ws
4:      PS      "; 798181: core 1 asked "
        add     r4, r11, #MW_EXT
        ldr     r0, [r4, #EX_A15N]
        bl      pdec
        PS      " times, no answer "
        ldr     r0, [r4, #EX_A15BAD]
        bl      pdec
        PS      ", longest wait "
        ldr     r0, [r4, #EX_A15MAX]
        T2US    r0, r0, r1, r11
        bl      pdec
        PS      " us; TI i878 &"
        ldr     r0, [r4, #EX_TI_MA0]
        bl      phex
        PS      " -> &"
        ldr     r0, [r4, #EX_TI_MA1]
        bl      phex
        PS      "; core 0's doorbell: "
        ldr     r0, [r11, #MW_CLAIMED]
        cmp     r0, #0
        beq     6f
        PS      "line 159"
        ldr     r0, [r11, #MW_NODB]
        cmp     r0, #0
        beq     7f
        PS      " (off: the ticker)"
        b       7f
6:      PS      "none, the ticker (step "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_TI_DOOR]
        bl      pdec
        PS      ")"
7:
        bl      pnl
        pop     {r4, r5, pc}
a15_ws: push    {lr}                      @ r0 = an ACTLR: write streaming
        mvn     r0, r0
        tst     r0, #0x1E000000           @ bits 25-28 all set: turned off
        beq     1f
        PS      "NOT on"
        pop     {pc}
1:      PS      "on"
        pop     {pc}
        .endm

        .macro TI_WORKER_CODE
@ Ring core 1 by SGI. Core 0's HAL does not expose its SGIs to DeviceV, so
@ core 0 is rung by its spare line (Andrew Youll; nobody asks for it unless
@ ti_door set it up). r0 = distributor mapping, r1 = target CPU mask.
@ Corrupts r1, r3.
ti_ring:
        tst     r1, #1
        beq     1f
        mov     r3, #TI_DOORB
        dsb     sy
        str     r3, [r0, #(0x200 + TI_DOORW)]          @ GICD_ISPENDR
1:      tst     r1, #2
        bxeq    lr
        mov     r1, #0x20000
        orr     r1, r1, #TI_SGI
        dsb     sy
        str     r1, [r0, #0xf00]
        bx      lr

@ Once on core 1, configure only its banked registers and private IRQs.
ti_worker_enable:
        ldr     r2, [r12, #D2_DBELL]
        movw    r3, #((1 << TI_SGI) & 0xffff)
        movt    r3, #((1 << TI_TIMER_PPI) >> 16)
        ldr     r0, [r2, #0x80]          @ GICD_IGROUPR0
        bic     r0, r0, r3
        str     r0, [r2, #0x80]
        str     r3, [r2, #0x100]         @ GICD_ISENABLER0
        add     r2, r2, #0x1000          @ GICC
        mov     r0, #0xf0
        str     r0, [r2, #4]             @ GICC_PMR
        mov     r0, #3
        str     r0, [r2, #8]             @ GICC_BPR
        mov     r0, #1
        str     r0, [r2]                 @ GICC_CTLR: Group 0 to IRQ
        ldr     r2, [r12, #D2_SCHED]     @ (Andrew Youll) for *MWCInfo
        mrc     p15, 0, r0, c1, c0, 1
        str     r0, [r2, #SC_A15ACR]
        dsb     sy
        isb
        bx      lr

@ r4 retains the full IAR, including the SGI's sending CPU, until EOI.
ti_worker_irq:
        ldr     r3, [r12, #D2_DBELL]
        add     r3, r3, #0x1000
        ldr     r4, [r3, #0xc]
        ubfx    r0, r4, #0, #10
        cmp     r0, #1020
        mvnhs   r0, #0
        bx      lr
ti_worker_eoi:
        ldr     r3, [r12, #D2_DBELL]
        add     r3, r3, #0x1000
        str     r4, [r3, #0x10]
        dsb     sy
        bx      lr

ti_reset_park:
        cpsid   aif
        mov     r0, #0
        TMRCTL  r0
        isb
        mov     r1, #0                    @ (Andrew Youll) off a program's table:
        bl      setttb                    @ it may end, and free it, if the
        mov     r0, #0                    @ reset is cancelled
        str     r0, [r12, #D2_CURTTB]
        ldr     r1, [r12, #D2_DBELL]
        add     r1, r1, #0x1000
        str     r0, [r1]                 @ silence this banked GIC interface
        dsb     sy
        ldr     r1, [r12, #D2_DBELL]
        mvn     r0, #0
        str     r0, [r1, #0x180]         @ banked interrupt disables
        str     r0, [r1, #0x280]         @ clear pending private interrupts
        mov     r0, #0xff00              @ SGI 1, all sources
        str     r0, [r1, #0xf10]         @ GICD_CPENDSGIR0
        dsb     sy
        ldr     r1, [r12, #D2_SCHED]
        mov     r0, #2
        str     r0, [r1, #SC_RSTPARK]
        dsb     sy
        ldr     r7, [r1, #SC_A15DEV]
.Lc1_grant:
        ldr     r0, [r1, #SC_RSTPARK]
        cmp     r0, #3
        bne     .Lc1_grant
        dmb     sy
        .equ TI_DROP_L1, 1
        mrc     p15, 0, r0, c1, c0, 0
        bic     r0, r0, #4
        mcr     p15, 0, r0, c1, c0, 0
        isb
        @ No stack accesses after disabling the data cache. Walk the
        @ private L1 only, with set and way counts taken from CCSIDR.
        mov     r0, #0
        mcr     p15, 2, r0, c0, c0, 0
        isb
        mrc     p15, 1, r0, c0, c0, 0
        and     r1, r0, #7
        add     r1, r1, #4
        ubfx    r2, r0, #3, #10
        ubfx    r3, r0, #13, #15
        clz     r4, r2
        dsb     sy
.Lti_way:
        mov     r5, r3
.Lti_set:
        lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c14, 2
        subs    r5, r5, #1
        bge     .Lti_set
        subs    r2, r2, #1
        bge     .Lti_way
        dsb     sy
        mrc     p15, 0, r0, c1, c0, 1
        bic     r0, r0, #0x40            @ leave SMP before CPU1 FORCED_OFF
        ldr     r1, [r7, #TI_AUX_STATUS]  @ (Andrew Youll) erratum 799270: the L2
        and     r1, r1, #0                @ must have been used just before, or
        orr     r0, r0, r1                @ core 0 can wait for this core for ever
        mcr     p15, 0, r0, c1, c0, 1
        isb
        dsb     sy
.Lc1_sleep:
        wfi
        b       .Lc1_sleep
        .endm
