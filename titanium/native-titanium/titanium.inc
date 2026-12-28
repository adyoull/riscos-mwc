@ Additions By Martin Eastwood
@ SPDX-License-Identifier: MIT
@
@ AM5728 platform code for MWC. The 5.31 Titanium HAL has no SMP startup
@ or doorbell device, but still owns the distributor and core 0's IRQs.
        .equ TI_GICD, 0x48211000
        .equ TI_WUGEN, 0x48281000
        .equ TI_SGI, 1
        .equ TI_TIMER_PPI, 27             @ per-core virtual timer
        .equ TI_AUX_STATUS, 0x800
        .equ TI_AUX_ENTRY, 0x804
        .equ TI_C1_RSTCTRL, 0x810
        .equ TI_C1_RSTST, 0x814
        .equ TI_AUX_GP_RELEASE, 0x20
        .equ TI_COUNTER_HZ, 6144000       @ fixed AM5728 generic timer clock

        .macro TI_PRIMARY_CODE
        .ifdef TI_WARM
        ERR e_ti_layout, 44, "MWC: expected 2 GiB Titanium with final page outside OS RAM"
        ERR e_ti_park, 45, "MWC: could not verify the Titanium parking page"
        .endif
ti_name: .asciz "SMPLib"
        .balign 4
        ERR e_ti_platform, 40, "MWC: this build requires Titanium and a Cortex-A15"
        ERR e_ti_coherency, 41, "MWC: Titanium core 0 is outside the coherent cluster"
        ERR e_ti_busy, 42, "MWC: Titanium core 1 was already released (cold restart required)"

@ Check the ROM's platform name and the CPU before touching board MMIO.
@ r7 = one worker on success. May clobber r0-r4, r8-r9 and r12.
        .ifdef TI_REQUIRE_BOX
        .ifdef TI_POWER
ti_fs:  .asciz "MWC$TiTrial"
        .else
ti_fs:  .asciz "TiBoxFS"
        .endif
        .balign 4
        .ifdef TI_GLOBAL
        ERR e_ti_emu, 43, "MWC: global warm reset test requires TitaniumEmu with TiBoxFS"
        .else
        .ifdef TI_POWER
        ERR e_ti_emu, 43, "MWC: Titanium hardware trial is not enabled"
        ERR e_ti_power, 46, "MWC: CPU1 power controller unavailable or not ON"
        .else
        ERR e_ti_emu, 43, "MWC: requires TitaniumEmu with TiBoxFS and PSCI"
        .endif
        .endif
        .endif
ti_identify:
        push    {lr}
        .ifdef TI_REQUIRE_BOX
        .ifdef TI_POWER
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
        .else
        mov     r0, #18
        adr     r1, ti_fs
        swi     XOS_Module
        adrvs   r0, e_ti_emu
        bvs     .Lti_reject
        .endif
        .endif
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
        CLRV
        pop     {pc}

@ Map MPU_WUGEN and reject a previously released core before allocating
@ bootstrap RAM. On success, r0 is the MPU_WUGEN logical address.
ti_prepare_core:
        push    {lr}
        .ifdef TI_POWER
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
        .endif
        .ifdef TI_GLOBAL
        @ Map the device PRM page now, never in the reset notification.
        mov     r0, #13
        movw    r1, #0x7000
        movt    r1, #0x4ae0
        mov     r2, #4096
        swi     0x20068
        popvs   {pc}
        add     r3, r3, #0xd00
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_PRM]
        .endif
        mov     r0, #13
        movw    r1, #(TI_WUGEN & 0xffff)
        movt    r1, #(TI_WUGEN >> 16)
        mov     r2, #0x1000
        swi     0x20068
        popvs   {pc}
        .ifdef TI_POWER
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_WUGEN]
        .endif
        .ifdef TI_GLOBAL
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_WUGEN]
        .endif
        .ifdef TI_EMU
        @ Require an offline secondary even when the boot words are empty.
        push    {r3, r12}
        @ Check both operations before releasing the secondary.
        .irp    fn, 2, 4
        movw    r0, #10                   @ PSCI_FEATURES
        movt    r0, #0x8400
        movw    r1, #\fn
        movt    r1, #0x8400
        smc     #0
        cmp     r0, #0
        popmi   {r3, r12}
        adrlmi  r0, e_ti_emu
        bmi     .Lti_reject
        .endr
        bl      ti_affinity
        pop     {r3, r12}
        cmp     r0, #1
        adrlne  r0, e_ti_busy
        bne     .Lti_reject
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_WUGEN]
        .endif
        .ifdef TI_WARM
        add     r0, r11, #MW_EXT
        str     r3, [r0, #EX_TI_WUGEN]
        bl      ti_page
        pop     {pc}
        .endif
        ldr     r0, [r3, #TI_AUX_STATUS]
        tst     r0, #0xf0
        adrlne  r0, e_ti_busy
        bne     .Lti_reject
        .ifdef TI_POWER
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
        .endif
        mov     r0, r3
        CLRV
        pop     {pc}

@ r0 = MPU_WUGEN mapping, r1 = physical address of the stage-1 bootstrap.
ti_start_core:
        .ifdef TI_WARM
        ldr     r2, [r0, #TI_AUX_STATUS]
        tst     r2, #0xf0
        bne     ti_resume
        .endif
        .ifdef TI_POWER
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
        .endif
        str     r1, [r0, #TI_AUX_ENTRY]
        dsb     sy
        mov     r1, #TI_AUX_GP_RELEASE   @ AM5728 GP ROM secondary release
        str     r1, [r0, #TI_AUX_STATUS]
        dsb     sy
        sev
        CLRV
        bx      lr

        .ifdef TI_EMU
@ QEMU implements PSCI on SMC. Ask the worker to stop itself. Never
@ recycle its bootstrap until AFFINITY_INFO confirms that CPU 1 is off.
ti_affinity:
        movw    r0, #4                    @ PSCI AFFINITY_INFO
        movt    r0, #0x8400
        mov     r1, #1                    @ core 1
        mov     r2, #0                    @ query individual CPU
        smc     #0
        bx      lr

        .endif
        .ifdef TI_WARM
@ The 2 GiB HAL excludes the final page to avoid a wrapped OS_AddRAM end.
@ Prove the adjacent page belongs to RISC OS and the last one does not.
@ Never overwrite another resident or trust a stale release flag.
ti_slot_var: .asciz "MWC$ParkSlot"
ti_assigned: .ascii "FFFFFF00"
        .balign 4
ti_page:
        push    {r4-r10,lr}
        mov     r8, r3
        mov     r10, #0
        ldr     r9, [r8, #TI_AUX_STATUS]
        ands    r9, r9, #0xf0
        beq     .Lti_check_layout
        cmp     r9, #TI_AUX_GP_RELEASE
        bne     .Lti_busy
        ldr     r0, [r8, #TI_AUX_ENTRY]
        @ Only our parked, request and reply tokens are resumable.
        @ An interrupted RMload may leave either side of a probe pending.
        adds    r1, r0, #4096
        bcc     .Lti_busy
        bic     r10, r1, #255
        and     r1, r1, #255
        cmp     r1, #16
        bhi     .Lti_busy
        tst     r1, #3
        bne     .Lti_busy
.Lti_check_layout:
        add     r4, r11, #MW_BUF
        mvn     r5, #0
        lsl     r5, r5, #13
        str     r5, [r4, #8]
        mov     r1, r4
        mov     r0, #0xc00
        mov     r2, #1
        swi     0x20068
        bvs     .Lti_layout
        mvn     r5, #0
        lsl     r5, r5, #12
        str     r5, [r4, #8]
        mov     r1, r4
        mov     r0, #0xc00
        mov     r2, #1
        swi     0x20068
        bvc     .Lti_layout
        ldr     r0, [r0]
        cmp     r0, #252                  @ only OS BadAddress is expected
        bne     .Lti_layout
        @ Explicit scratch assignment for the last 256 bytes. This is a
        @ caller promise of exclusive use across reset, not a RAM claim.
        cmp     r9, #0
        bne     .Lti_map
        adr     r0, ti_slot_var
        add     r1, r11, #MW_BUF
        mov     r2, #16
        mov     r3, #0
        mov     r4, #0
        swi     XOS_ReadVarVal
        bvs     .Lti_map
        cmp     r2, #8
        bne     .Lti_fail
        adr     r0, ti_assigned
        add     r1, r11, #MW_BUF
.Lti_arg:
        ldrb    r3, [r0], #1
        ldrb    r4, [r1], #1
        cmp     r3, r4
        bne     .Lti_fail
        subs    r2, r2, #1
        bne     .Lti_arg
        mov     r10, #3840
        b       .Lti_selected
.Lti_map:
        mov     r0, #14
        mvn     r1, #0
        lsl     r1, r1, #12
        swi     0x20068
        bvs     .Lti_layout
        mov     r6, r3
        add     r2, r2, r10
        @ Without assignment retain the conservative blank-slot fallback.
        @ A live worker must already be executing this exact TIP3 stub.
.Lti_slot:
        mov     r7, #0
        mov     r1, #0
        adrl    r4, ti_spin
        cmp     r9, #0
        moveq   r5, #256
        movne   r5, #160
.Lti_verify:
        ldr     r0, [r2, r1]
        cmp     r9, #0
        ldrne   r3, [r4, r1]
        moveq   r3, #0
        eor     r0, r0, r3
        orr     r7, r7, r0
        add     r1, r1, #4
        cmp     r1, r5
        blo     .Lti_verify
        cmp     r7, #0
        beq     .Lti_release
        cmp     r9, #0
        bne     .Lti_release
        add     r10, r10, #256
        cmp     r10, #4096
        addlo   r2, r2, #256
        blo     .Lti_slot
.Lti_release:
        mov     r0, #15
        mov     r1, r6
        swi     0x20068
        bvs     .Lti_fail
        cmp     r7, #0
        bne     .Lti_fail
.Lti_selected:
        sub     r10, r10, #4096
        add     r1, r11, #MW_EXT
        str     r10, [r1, #EX_TI_SLOT]
        mov     r0, r8
        CLRV
        pop     {r4-r10,pc}
.Lti_layout:
        adrl    r0, e_ti_layout
        b       .Lti_error
.Lti_busy:
        adrl    r0, e_ti_busy
        b       .Lti_error
.Lti_fail:
        adrl    r0, e_ti_park
.Lti_error:
        SETV
        pop     {r4-r10,pc}

@ A fresh challenge must be answered before the new bootstrap is offered.
ti_resume:
        push    {r4-r8,lr}
        mov     r8, r0
        mov     r7, r1
        ldr     r0, [r8, #TI_AUX_ENTRY]
        @ Alternate token pairs so even a delayed reply to the previous
        @ request cannot be mistaken for a live worker on this load.
        add     r2, r11, #MW_EXT
        ldr     r2, [r2, #EX_TI_SLOT]
        sub     r1, r0, r2
        cmp     r1, #16
        bhi     .Lti_no_ack
        tst     r1, #3
        bne     .Lti_no_ack
        cmp     r1, #8
        addhi   r0, r2, #4
        addls   r0, r2, #12
        add     r3, r0, #4
        str     r0, [r8, #TI_AUX_ENTRY]
        dsb     sy
        RDCNT   r4, r5
        ldr     r6, [r11, #MW_FREQ]
.Lti_probe:
        sev
        ldr     r0, [r8, #TI_AUX_ENTRY]
        cmp     r0, r3
        beq     .Lti_ready
        @ A previously sampled request can complete over our new token.
        @ Repost only if that other reply is actually observed.
        eor     r2, r3, #0x18
        cmp     r0, r2
        subeq   r2, r3, #4
        streq   r2, [r8, #TI_AUX_ENTRY]
        dsb     sy
        RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lti_probe
.Lti_no_ack:
        adrl    r0, e_ti_busy
        SETV
        pop     {r4-r8,pc}
.Lti_ready:
        dsb     sy
        str     r7, [r8, #TI_AUX_ENTRY]
        dsb     sy
        sev
        CLRV
        pop     {r4-r8,pc}

        .endif
        .ifdef TI_POWER
ti_reset_syntax:
        .asciz "Syntax: *MWCReset"
ti_reset_help:
        .asciz "Stops CPU1 before restarting. If shutdown fails the desktop stays up."
        .balign 4
        ERR e_ti_stopping, 47, "MWC: CPU1 shutdown started. Use MWCReset to retry"
        ERR e_ti_ack, 48, "MWCReset cancelled: no CPU1 acknowledgement"
        ERR e_ti_active, 49, "MWCReset cancelled: CPU1 not active"
        ERR e_ti_arm, 50, "MWCReset cancelled: CPU1 power control did not latch"
        ERR e_ti_off, 51, "MWCReset cancelled: CPU1 did not power off"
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
        .endif
        .ifdef TI_GLOBAL
ti_prereset:
        push    {r0-r12,lr}
        @ The kernel passes the power-off magic through Service_PreReset.
        movw    r2, #0x4f26
        movt    r2, #0x4646
        cmp     r0, r2
        beq     .Lglobal_return
        ldr     r11, [r12]
        cmp     r11, #0
        beq     .Lglobal_return
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     .Lglobal_return
        add     r3, r11, #MW_EXT
        ldr     r8, [r3, #EX_TI_WUGEN]
        ldr     r9, [r3, #EX_TI_PRM]
        cmp     r8, #0
        cmpne   r9, #0
        beq     .Lglobal_return
        ldr     r7, [r8, #TI_AUX_STATUS]
        and     r0, r7, #0xf0
        cmp     r0, #TI_AUX_GP_RELEASE
        bne     .Lglobal_return
        cpsid   if
        mov     r0, #1
        str     r0, [r10, #SC_RSTPARK]
        dsb     sy
        sev
        ldr     r0, [r11, #MW_DB]
        mov     r1, #2
        DBRING
        RDCNT   r4, r5
        ldr     r6, [r11, #MW_TPMS]
        mov     r0, #100
        mul     r6, r6, r0
.Lglobal_wait:
        ldr     r0, [r10, #SC_RSTPARK]
        cmp     r0, #2
        beq     .Lglobal_reset
        RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lglobal_wait
.Lglobal_reset:
        @ A stalled worker also requires a whole-chip reset. Never
        @ return to a RAM-only restart once the worker has been released.
        bic     r7, r7, #TI_AUX_GP_RELEASE
        str     r7, [r8, #TI_AUX_STATUS]
        mov     r0, #0
        str     r0, [r8, #TI_AUX_ENTRY]
        dsb     sy
        mov     r0, #1                   @ RST_GLOBAL_WARM_SW only
        str     r0, [r9]
        dsb     sy
.Lglobal_stop:
        wfi
        b       .Lglobal_stop
.Lglobal_return:
        pop     {r0-r12,pc}
        .else
        .ifdef TI_SHUTDOWN
ti_prereset:
        push    {r0-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     .Lti_reset_done
        .ifdef TI_POWER
        @ A direct OS_Reset is already committed. Never release the
        @ worker image on failure. MWCReset stops CPU1 before OS_Reset.
.Lc1_committed:
        bl      ti_stop
        bvs     .Lc1_committed
        .else
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     .Lti_reset_done
        add     r3, r11, #MW_EXT
        ldr     r8, [r3, #EX_TI_WUGEN]
        cmp     r8, #0
        beq     .Lti_reset_done
        ldr     r7, [r8, #TI_AUX_STATUS]
        and     r0, r7, #0xf0
        cmp     r0, #TI_AUX_GP_RELEASE
        bne     .Lti_reset_done
        mov     r0, #1
        str     r0, [r10, #SC_RSTPARK]
        dsb     sy
        sev
        ldr     r0, [r11, #MW_DB]
        mov     r1, #2
        DBRING
        RDCNT   r4, r5
        ldr     r6, [r11, #MW_TPMS]
        mov     r0, #100
        mul     r6, r6, r0
.Lti_park_wait:
        .ifdef TI_WARM
        ldr     r0, [r8, #TI_AUX_ENTRY]
        add     r1, r11, #MW_EXT
        ldr     r1, [r1, #EX_TI_SLOT]
        cmp     r0, r1
        beq     .Lti_reset_done
        .else
        bl      ti_affinity
        cmp     r0, #1                    @ OFF
        beq     .Lti_off
        .endif
        RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lti_park_wait
        b       .Lti_reset_done           @ leave the busy guard in place
        .ifdef TI_EMU
.Lti_off:
        bic     r7, r7, #TI_AUX_GP_RELEASE
        str     r7, [r8, #TI_AUX_STATUS]
        dsb     sy
        mov     r0, #0
        str     r0, [r8, #TI_AUX_ENTRY]
        dsb     sy
        .endif
        .endif                          @ non-power targets
.Lti_reset_done:
        pop     {r0-r12, pc}
        .endif
        .endif
        .endm

        .macro TI_WORKER_CODE
@ Ring core 1 only. Core 0's HAL does not expose its SGIs to DeviceV.
@ r0 = distributor mapping, r1 = target CPU mask.
ti_ring:
        tst     r1, #2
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

        .ifdef TI_SHUTDOWN
ti_reset_park:
        cpsid   aif
        mov     r0, #0
        TMRCTL  r0
        isb
        .ifdef TI_WARM
        ldr     r8, [r12, #D2_TI_TTBR]
        ldr     r7, [r12, #D2_TI_SLOT]
        .endif
        .ifndef TI_GLOBAL
        ldr     r1, [r12, #D2_DBELL]
        add     r1, r1, #0x1000
        str     r0, [r1]                 @ silence this banked GIC interface
        dsb     sy
        .endif
        .ifdef TI_POWER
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
.Lc1_grant:
        ldr     r0, [r1, #SC_RSTPARK]
        cmp     r0, #3
        bne     .Lc1_grant
        dmb     sy
        .equ TI_DROP_L1, 1
        .endif
        .ifdef TI_WARM
        .equ TI_DROP_L1, 1
        .endif
        .ifdef TI_DROP_L1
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
        .ifdef TI_POWER
        dsb     sy
        mrc     p15, 0, r0, c1, c0, 1
        bic     r0, r0, #0x40            @ leave SMP before CPU1 FORCED_OFF
        mcr     p15, 0, r0, c1, c0, 1
        isb
        dsb     sy
.Lc1_sleep:
        wfi
        b       .Lc1_sleep
        .else
        mov     r0, #0
        mov     r9, r7
        dsb     sy
        mcr     p15, 0, r8, c2, c0, 0
        isb
        mcr     p15, 0, r0, c2, c0, 2
        isb
        mcr     p15, 0, r0, c8, c7, 0
        mcr     p15, 0, r0, c7, c5, 0
        mcr     p15, 0, r0, c7, c5, 6
        dsb     sy
        isb
        @ The private table maps the worker and physical scratch page.
        @ Keep the old bytes in the secondary CPU, never in OS-owned RAM.
        mov     r4, r9
        vldmia  r4!, {d0-d15}
        vldmia  r4, {d16-d19}
        dsb     sy
        adr     r4, ti_spin
        mov     r5, #0
.Lti_install:
        ldr     r6, [r4, r5]
        str     r6, [r9, r5]
        add     r5, r5, #4
        cmp     r5, #160
        blo     .Lti_install
        dsb     sy
        mcr     p15, 0, r0, c7, c5, 0
        mcr     p15, 0, r0, c7, c5, 6
        dsb     sy
        isb
        bx      r9
@ Identity mapped on entry. After switching off translation no data,
@ stack or code from the old RISC OS instance is referenced.
ti_spin:
        mrc     p15, 0, r0, c1, c0, 0
        bic     r0, r0, #1
        bic     r0, r0, #0x1000
        dsb     sy
        mcr     p15, 0, r0, c1, c0, 0
        isb
        mov     r0, #0
        mcr     p15, 0, r0, c8, c7, 0
        mcr     p15, 0, r0, c7, c5, 0
        mcr     p15, 0, r0, c7, c5, 6
        dsb     sy
        isb
        movw    r8, #0x1804
        movt    r8, #0x4828
        mov     r1, r9                  @ physical slot, also the parked token
        str     r1, [r8]
        dsb     sy
        mov     r3, #0
.Lti_wait_probe:
        wfe
        ldr     r0, [r8]
        sub     r2, r0, r1
        cmp     r2, #4
        cmpne   r2, #12
        bne     .Lti_check_entry
        add     r3, r0, #4
        str     r3, [r8]
        dsb     sy
        b       .Lti_wait_probe
.Lti_check_entry:
        cmp     r3, #0
        beq     .Lti_wait_probe
        tst     r0, #0x80000000
        beq     .Lti_wait_probe
        cmn     r0, #4096
        bcs     .Lti_wait_probe
        lsls    r2, r0, #20
        bne     .Lti_wait_probe
        dsb     sy
        isb
        bx      r0
        .word   0x33504954               @ TIP3: d0-d19 contain the saved bytes
ti_spin_end:
        .if (ti_spin_end - ti_spin) != 160
        .error "Titanium parking code must match d0-d19"
        .endif
        .endif
        .else
        bl      l1_clean
        dsb     sy
        .ifdef TI_GLOBAL
        @ The scheduler is still allocated. No execution here after reset.
        ldr     r1, [r12, #D2_SCHED]
        mov     r0, #2
        str     r0, [r1, #SC_RSTPARK]
        dsb     sy
.Lglobal_idle:
        wfi
        b       .Lglobal_idle
        .else
        movw    r0, #2                    @ PSCI CPU_OFF, current CPU only
        movt    r0, #0x8400
        smc     #0
1:      wfi                               @ unexpected return, keep guard
        b       1b
        .endif
        .endif
        .endif
        .endm
