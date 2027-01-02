@ MWC, hub.s: core 0: the doorbell, callbacks, and the checks before RISC OS can be called.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ The hub: core 0's side.

@ Device vector handler for core 0's doorbell (IRQ mode).
hub_irq:
        push    {r0-r4, r9, r11, lr}
        mov     r0, #5                    @ (b98) the interrupt history
        bl      hist_rec
        .ifdef  PLAT_A9
        bl      cap_check                 @ (b103) a worker asking for the cap
        .endif
        mov     r11, r12
        ldr     r0, [r11, #MW_IRQS]
        add     r0, r0, #1
        str     r0, [r11, #MW_IRQS]
        .ifndef PLAT_TI                   @ (a Titanium's needs only the EOI)
        ldr     r0, [r11, #MW_DB]
        ldr     r2, [r0, #56]             @ ClearIRQ (core 0's mailbox)
        blx     r2
        .endif
        dsb                               @ (b136) before looking for work, or a ring
                                          @ after the look is wiped (the HAL has no
                                          @ barrier here on a Pi 2 or 3)
        ldr     r0, [r11, #MW_DEV0]
        bic     r0, r0, #0x80000000
        ldr     r9, [r11, #MW_HALSB]
        ldr     r2, [r11, #MW_IRQCLR]
        blx     r2
        ldr     r4, [r11, #MW_IRQTOP]     @ (0.16) where was core 0? In user
        cmp     r4, #0                    @ mode with IRQs on, the callback
        beq     1f                        @ runs as this IRQ returns; else
        ldr     r0, [r4, #-12]            @ when it next gets back to user
        and     r0, r0, #0x9F             @ mode (or the next tick)
        cmp     r0, #0x10
        ldreq   r0, [r11, #MW_DBUSR]
        addeq   r0, r0, #1
        streq   r0, [r11, #MW_DBUSR]
        ldrne   r0, [r11, #MW_DBOTH]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_DBOTH]
        beq     3f                        @ (0.47b) core 0 not in user mode, so
        ldr     r0, [r11, #MW_TASK]       @ the callback would wait for some
        cmp     r0, #0                    @ task's next turn: wake MWC's own
        movgt   r0, #1                    @ task, so the Wimp returns to user
        strgt   r0, [r11, #MW_PWORD]      @ mode at its next pass
        b       1f
@ (b91) Core 0 was in user mode and a thread waits for it, so MWC's callback
@ runs as this interrupt returns. Keep the program's registers as found
@ here: r0-r3, r11, r12, pc and PSR from the kernel's frame at the top of
@ the IRQ stack, r4 and r9 from our push, r5-r8 and r10 as they are (IRQ
@ handlers keep them). hub_cb compares them with what the kernel hands on.
3:      ldr     r0, [r11, #MW_SC]
        ldr     r0, [r0, #SC_FWDHEAD]
        cmp     r0, #0
        beq     1f
        add     r0, r11, #MW_CBF
        add     r0, r0, #ICB
        ldr     r1, [r4, #-8]
        str     r1, [r0, #0]
        ldr     r1, [r4, #-32]
        str     r1, [r0, #4]
        ldr     r1, [r4, #-28]
        str     r1, [r0, #8]
        ldr     r1, [r4, #-24]
        str     r1, [r0, #12]
        ldr     r1, [sp, #16]
        str     r1, [r0, #16]
        str     r5, [r0, #20]
        str     r6, [r0, #24]
        str     r7, [r0, #28]
        str     r8, [r0, #32]
        ldr     r1, [sp, #20]
        str     r1, [r0, #36]
        str     r10, [r0, #40]
        ldr     r1, [r4, #-20]
        str     r1, [r0, #44]
        ldr     r1, [r4, #-16]
        str     r1, [r0, #48]
        ldr     r1, [r4, #-4]
        str     r1, [r0, #52]
        ldr     r1, [r4, #-12]
        str     r1, [r0, #56]
        mov     r1, #1
        str     r1, [r0, #ICB_OK-ICB]
1:      bl      addcb
        pop     {r0-r4, r9, r11, pc}

@ Ask for a callback if any thread waits for core 0. Any mode; r11 = MW.
addcb_any:                                @ (b130) with nothing queued, or paused, too
        push    {r0-r3, lr}
        b       5f
addcb:  push    {r0-r3, lr}
        ldr     r0, [r11, #MW_DEFER]      @ (level 8) paused: the ticker resumes
        cmp     r0, #0
        bne     9f
        ldr     r0, [r11, #MW_SC]
        ldr     r0, [r0, #SC_FWDHEAD]
        cmp     r0, #0
        beq     9f
5:      ldr     r0, [r11, #MW_CBPEND]
        cmp     r0, #0
        bne     9f
        mov     r0, #1
        str     r0, [r11, #MW_CBPEND]
        mrs     r3, cpsr
        and     r0, r3, #0x1f
        cmp     r0, #0x10
        beq     1f                        @ USR (a filter): just the SWI
        bic     r0, r3, #0x1f
        orr     r0, r0, #0x93             @ SVC, IRQs off
        msr     cpsr_c, r0
        mrs     r2, spsr                  @ (b89) SPSR_svc too, not only lr_svc:
        push    {r2, lr}                  @ the SWI overwrites both, and the code
        adrl    r0, hub_cb                @ we interrupted may be between an
        mov     r1, r11                   @ MSR SPSR and its MOVS pc (kernel
        swi     XOS_AddCallBack           @ Docs/32bit asks that code to keep
        movvs   r0, #0                    @ IRQs off there, but MWC's doorbells
        strvs   r0, [r11, #MW_CBPEND]     @ make IRQ-time SWIs far more often
        pop     {r2, lr}                  @ than before, so be safe)
        msr     spsr_cxsf, r2
        msr     cpsr_c, r3
        b       9f
1:      adrl    r0, hub_cb
        mov     r1, r11
        swi     XOS_AddCallBack
        movvs   r0, #0                    @ (0.35)
        strvs   r0, [r11, #MW_CBPEND]
9:      pop     {r0-r3, pc}

@ The callback (SVC mode, r12 = MW).
@ (0.22) The task paged in now: if its record has no Wimp task handle yet
@ (its first thread was made before it called Wimp_Initialise, as UnixLib's
@ and SpiderMonkey's threads are in 0 A.D.), read it now. !Cores showed
@ such a task's threads as "(not a Wimp task)". Keeps every register.
fill_wimp:
        push    {r0-r3, lr}
        bl      cur_idt
        cmp     r0, #0
        beq     9f
        bl      find_task
        cmp     r0, #0
        beq     9f
        ldr     r1, [r0, #TK_WIMP]
        cmp     r1, #0
        bne     9f
        mov     r3, r0
        mov     r0, #5
        swi     XWimp_ReadSysInfo
        bvs     9f
        cmp     r0, #0
        strne   r0, [r3, #TK_WIMP]
9:      CLRV
        pop     {r0-r3, pc}

@ (0.20) Is thread r4's forwarded SWI a GPU wait that could block: V3DRender's
@ ioctl (&5AFC3) with WAIT_BO or SYNCOBJ_WAIT and a timeout other than 0, or
@ any RISC OS ('R') request? Then Z set. Served inside another thread's GPU
@ wait it could wait for work that thread has yet to do (Strada 0.0.0.131:
@ 150-230 ms waits, and a hang at close). Keeps r4-r12. No SWIs (IRQs may be
@ off and the image lock held).
isblk:  push    {r0-r3, lr}
        mov     r0, #0
        str     r0, [r11, #MW_PRBOK]
        ldr     r0, [r4, #T_SWI]
        bic     r0, r0, #0x20000
        movw    r1, #0xAF80               @ (0.24) RISC3D's and V3DRender's
        movt    r1, #0x0005               @ SWIs other than the ioctl (Open,
        sub     r2, r0, r1                @ Close, Reset...): never inside
        cmp     r2, #0x80                 @ another thread's GPU wait
        bhs     8f
        movw    r1, #0xAFC3
        movt    r1, #0x0005
        cmp     r0, r1
        bne     4f
        ldr     r0, [r4, #T_CTX+4]        @ the request
        movw    r1, #0xFFFF               @ (0.24) closes: GEM_CLOSE (&09),
        and     r2, r0, r1                @ SYNCOBJ_DESTROY (&C0), the sync-
        movw    r1, #0x6409               @ file close (R&01). The outer wait
        cmp     r2, r1                    @ may be on what they free (Strada's
        movw    r1, #0x64C0               @ hang at close, 0.19 and 0.23)
        cmpne   r2, r1
        movw    r1, #0x5201
        cmpne   r2, r1
        beq     4f
        and     r1, r0, #0xFF00
        cmp     r1, #0x5200               @ 'R': RISC OS requests. (0.23) Only
        @ (R&01, the close, is taken above)
        bne     2f                        @ two can wait: R&00, the sync-file
        ands    r1, r0, #0xFF             @ wait (timeout_ms at +4, 0 = a poll),
        beq     1f                        @ and R&05, RESERVE. The rest (the
        cmp     r1, #5                    @ sync-file close the GL thread makes
        bne     8f                        @ per job, PRESENT, ...) never wait
        b       6f
1:      ldr     r1, [r4, #T_CTX+8]
        bl      okmem
        bne     5f
        ldr     r2, [r1, #4]
        cmp     r2, #0
        beq     8f
6:      ldr     r0, [r11, #MW_SKIPR]
        add     r0, r0, #1
        str     r0, [r11, #MW_SKIPR]
        b       7f
2:      movw    r1, #0xFFFF
        and     r2, r0, r1
        movw    r1, #0x6441               @ DRM_IOCTL_V3D_WAIT_BO
        cmp     r2, r1
        movw    r1, #0x64C3               @ DRM_IOCTL_SYNCOBJ_WAIT
        cmpne   r2, r1
        bne     8f
        ldr     r1, [r4, #T_CTX+8]        @ its structure: timeout at +8 (64 bits)
        bl      okmem                     @ (0.23: wherever the task has it, a
        bne     5f                        @ dynamic area or a thread's stack)
        ldr     r2, [r1, #8]
        ldr     r3, [r1, #12]
        orrs    r2, r2, r3
        beq     8f                        @ timeout 0: a busy check, never blocks
        mov     r0, #1                    @ (0.21) can be probed
        str     r0, [r11, #MW_PRBOK]
        b       7f
5:      ldr     r0, [r11, #MW_SKIPA]
        add     r0, r0, #1
        str     r0, [r11, #MW_SKIPA]
        b       7f
4:      ldr     r0, [r11, #MW_SKIPT]
        add     r0, r0, #1
        str     r0, [r11, #MW_SKIPT]
7:      movs    r0, #0                    @ Z set: could block
        pop     {r0-r3, pc}
8:      movs    r0, #1                    @ Z clear
        pop     {r0-r3, pc}

@ (0.31) With *MWCProbe auto, see about once a second whether V3DRender
@ 0.59 or later is loaded (its help string's version), into MW_V3DOK.
v3d_check:
        push    {r0-r6, lr}
        ldr     r0, [r11, #MW_ANYPRB]
        cmp     r0, #2
        bne     9f
        ldr     r0, [r11, #MW_SMPTK]
        ldr     r1, [r11, #MW_V3DCHK]
        sub     r1, r0, r1
        cmp     r1, #50
        blo     9f
        str     r0, [r11, #MW_V3DCHK]
        mov     r6, #0                    @ not 0.59+
        mov     r0, #18
        adr     r1, v3d_name
        swi     XOS_Module                @ r3 = its base
        bvs     8f
        ldr     r1, [r3, #0x14]           @ the help string
        cmp     r1, #0
        beq     8f
        add     r1, r3, r1
        mov     r2, #64
0:      ldrb    r0, [r1], #1              @ past the name (its first tab)
        cmp     r0, #0
        beq     8f
        subs    r2, r2, #1
        beq     8f
        cmp     r0, #9
        bne     0b
1:      ldrb    r0, [r1], #1              @ to the version's first digit
        cmp     r0, #0
        beq     8f
        subs    r2, r2, #1
        beq     8f
        cmp     r0, #'0'
        blo     1b
        cmp     r0, #'9'
        bhi     1b
        sub     r4, r0, #'0'              @ major
2:      ldrb    r0, [r1], #1
        cmp     r0, #'.'
        beq     3f
        sub     r0, r0, #'0'
        cmp     r0, #9
        bhi     8f
        add     r4, r4, r4, lsl #2
        add     r4, r0, r4, lsl #1
        b       2b
3:      mov     r5, #0                    @ minor
4:      ldrb    r0, [r1], #1
        sub     r0, r0, #'0'
        cmp     r0, #9
        bhi     5f
        add     r5, r5, r5, lsl #2
        add     r5, r0, r5, lsl #1
        b       4b
5:      cmp     r4, #0
        movne   r6, #1
        cmp     r5, #59
        movhs   r6, #1
8:      str     r6, [r11, #MW_V3DOK]
        CLRV
9:      pop     {r0-r6, pc}
v3d_name: .asciz "V3DRender"
        .balign 4

@ (0.28) Z set if thread r4's forwarded SWI is a V3DRender WAIT_BO or
@ SYNCOBJ_WAIT whose structure (and handle array) lie wholly at or above
@ &20000000 (never the application slot: dynamic areas, PMPs, RMA) and can
@ be read and written now. Such a wait can be tried with timeout 0 whatever
@ task is paged in (V3DRender, 4 Dec: neither request looks at the task).
@ Keeps r0-r12.
@ (0.44, level 13) Can thread r4's forwarded SWI be served in another
@ task's turn? Only when it needs no Wimp context: a SWI that doesn't
@ depend on which task is paged in (a short list of RISC OS's own), and none
@ of the registers it takes inside application space (&8000 to 512 MB), so it can't
@ read or write the task's memory through them. A value that only looks
@ like an address makes it wait for its task's turn, as before. Z set: yes.
isfree: push    {r0-r3, lr}
        ldr     r0, [r4, #T_FLAGS]
        tst     r0, #1
        bne     8f
        ldr     r0, [r4, #T_SWI]
        cmn     r0, #1                    @ a translation fault: no
        beq     8f
        bic     r0, r0, #0x20000          @ (X)
        bic     r0, r0, #0xFF000000
        ldr     r1, [r4, #T_CTX]          @ r0 of the call
        mov     r2, #0                    @ r2 = how many registers it takes
        cmp     r0, #0x42                 @ OS_ReadMonotonicTime: none
        cmpne   r0, #0x6E                 @ (b124) nor OS_SynchroniseCodeAreas
        beq     7f                        @ (serve_body does it itself)
        cmp     r0, #0x6D                 @ (0.46) OS_PlatformFeatures 0, and
        bne     0f                        @ (0.46c) 34 (CPU features, r1 the
        cmp     r1, #0                    @ feature): table reads, r0-r1
        cmpne   r1, #34
        bne     8f
        mov     r2, #2
        b       5f
0:      cmp     r0, #0x0A                 @ (0.46) file SWIs on a handle that
        cmpne   r0, #0x0B                 @ serve_body found on a local disc
        cmpne   r0, #0x09                 @ this time (fh_check): OS_BGet,
        cmpne   r0, #0x0C                 @ OS_BPut r0-r1; OS_Args 0-3, 5, 6
        bne     0f                        @ r0-r1 (r2 is a value); OS_GBPB 1-4
        mov     r2, #2                    @ r0-r4
        cmp     r0, #0x09
        bne     .Lfh_not_bget
        cmp     r1, #6
        bhi     8f
        cmp     r1, #4
        beq     8f
        b       .Lfh_handle
.Lfh_not_bget:     cmp     r0, #0x0C
        bne     .Lfh_handle
        sub     r3, r1, #1
        cmp     r3, #3
        bhi     8f
        mov     r2, #5
.Lfh_handle:     mov     r3, #64                   @ (b82) the next 64 serves check
        str     r3, [r11, #MW_FHNEED]     @ handles
        ldr     r3, [r11, #MW_NOBLK]      @ not inside a GPU wait (another
        cmp     r3, #0                    @ SWI under way on core 0)
        bne     8f
        ldr     r3, [r4, #T_CTX+4]        @ the handle
        cmp     r3, #255
        bhi     8f
        cmp     r3, #0
        beq     8f
        push    {r2}
        and     r2, r3, #31
        mov     r1, #1
        lsl     r1, r1, r2                @ its bit
        lsr     r3, r3, #5
        add     r3, r11, r3, lsl #2
        ldr     r2, [r3, #MW_FHOK]
        tst     r2, r1
        ldreq   r2, [r3, #MW_FHREQ]       @ not checked: ask for it next time
        orreq   r2, r2, r1
        streq   r2, [r3, #MW_FHREQ]
        pop     {r2}
        beq     8f
        b       5f
0:
        cmp     r0, #0x51                 @ OS_ReadMemMapInfo: none
        beq     5f
        mov     r2, #2                    @ (0.45: no file SWIs: on a pipe, a
                                          @ device or a network filing system
                                          @ they can wait, or UpCall 6, in the
                                          @ wrong task's turn)
        cmp     r0, #0x07                 @ OS_Word 14 (read the clock) r0-r1
        bne     0f
        cmp     r1, #14
        beq     5f
        b       8f
0:
        cmp     r0, #0x2A                 @ OS_ChangeDynamicArea r0-r1, only
        bne     1f                        @ of a program's own areas (0.45:
        cmp     r1, #256                  @ not application space, the free
        blo     8f                        @ pool or the OS's: they change the
        cmp     r1, #0                    @ paged-in task's memory)
        blt     8f
        b       5f
1:      mov     r2, #3
        cmp     r0, #0x58                 @ OS_ReadSysInfo r0-r2
        beq     5f
        mov     r2, #5
        cmp     r0, #0x23                 @ OS_ReadVarVal r0-r4
        cmpne   r0, #0x24                 @ OS_SetVarVal r0-r4
        beq     5f
        cmp     r0, #0x66                 @ OS_DynamicArea: 21/22 r0-r3
        bne     2f                        @ (0.45: only those)
        cmp     r1, #21
        cmpne   r1, #22
        bne     8f
        mov     r2, #4
        b       5f
2:      mov     r2, #6
        cmp     r0, #0x29                 @ OS_FSControl 37 r0-r5
        bne     3f
        cmp     r1, #37
        beq     5f
        b       8f
3:      movw    r3, #0x3040               @ Territory_ (&43040-&4307F) r0-r4
        movt    r3, #0x0004
        sub     r3, r0, r3
        cmp     r3, #0x40
        bhs     8f
        mov     r2, #5
5:      sub     r2, r2, #1                @ none of its registers in
6:      cmp     r2, #0                    @ application space
        blt     7f
        add     r3, r4, #T_CTX
        ldr     r3, [r3, r2, lsl #2]
        sub     r2, r2, #1
        cmp     r3, #0x8000
        blo     6b
        cmp     r3, #0x20000000
        blo     8f
        b       6b
7:      movs    r0, #0                    @ Z set
        pop     {r0-r3, pc}
8:      movs    r0, #1
        pop     {r0-r3, pc}

isany:  push    {r0-r5, lr}
        ldr     r0, [r4, #T_FLAGS]
        tst     r0, #1
        bne     8f
        ldr     r0, [r4, #T_SWI]
        bic     r0, r0, #0x20000
        movw    r1, #0xAFC3
        movt    r1, #0x0005
        cmp     r0, r1
        bne     8f
        ldr     r0, [r4, #T_CTX+4]        @ the request
        movw    r1, #0xFFFF
        and     r2, r0, r1
        movw    r1, #0x6441               @ WAIT_BO
        cmp     r2, r1
        movw    r1, #0x64C3               @ SYNCOBJ_WAIT
        cmpne   r2, r1
        bne     8f
        mov     r5, r2
        ubfx    r3, r0, #16, #14          @ the structure's size
        cmp     r3, #16
        blo     8f
        cmp     r3, #64
        bhi     8f
        ldr     r1, [r4, #T_CTX+8]        @ the structure
        cmp     r1, #0x20000000
        blo     8f
        bl      okmem
        bne     8f
        add     r1, r1, r3
        sub     r1, r1, #16
        bl      okmem
        bne     8f
        sub     r1, r1, r3
        add     r1, r1, #16
        movw    r2, #0x64C3
        cmp     r5, r2
        bne     7f
        ldr     r2, [r1, #16]             @ SYNCOBJ_WAIT: count_handles
        ldr     r1, [r1]                  @ and the handle array
        cmp     r2, #0
        beq     7f
        cmp     r2, #256
        bhi     8f
        cmp     r1, #0x20000000
        blo     8f
        tst     r1, #3
        bne     8f
        cmp     r2, #4                    @ (okmem checks 16 bytes from r1)
        movlo   r2, #4
        bl      okmem
        bne     8f
        add     r1, r1, r2, lsl #2
        sub     r1, r1, #16
        bl      okmem
        bne     8f
7:      movs    r0, #0                    @ Z set
        pop     {r0-r5, pc}
8:      movs    r0, #1
        pop     {r0-r5, pc}

@ (0.23) Can user mode read and write the 16 bytes at r1 with the tables in
@ use now (the task paged in)? The MMU's own check (ATS1CUW, both ends), so
@ no SWI and no abort: fine with IRQs off and the image lock held. Z set if
@ so. Keeps r1-r12.
okmem:  push    {r1-r3, lr}
        tst     r1, #3
        bne     8f
        mrs     r3, cpsr
        cpsid   i                         @ (PAR is this core's, one at a time)
        mcr     p15, 0, r1, c7, c8, 3     @ ATS1CUW
        isb
        mrc     p15, 0, r2, c7, c4, 0     @ PAR: bit 0 = would fault
        add     r1, r1, #15
        mcr     p15, 0, r1, c7, c8, 3
        isb
        mrc     p15, 0, r0, c7, c4, 0
        msr     cpsr_c, r3
        orr     r0, r0, r2
        tst     r0, #1
        pop     {r1-r3, pc}
8:      movs    r0, #1                    @ (Z clear)
        pop     {r1-r3, pc}

@ (0.19) UpCallV. V3DRender (0.56+) makes OS_UpCall 6 (r1 = its poll word,
@ r2 = "V3DR") as a program's GPU wait is about to block in its SWI: a point
@ it has said is safe to re-enter. Serve the paged-in task's forwarded SWIs
@ there, sleeping (WFI) between doorbells, until the poll word is set or
@ 2 cs pass; then pass the UpCall on, unclaimed, so V3DRender's own wait
@ carries on as before. Not when nested in a serve, or in here already.
upc_h:  cmp     r0, #6
        movne   pc, lr
        push    {r3}
        movw    r3, #0x3356
        movt    r3, #0x5244
        cmp     r2, r3
        pop     {r3}
        movne   pc, lr
        push    {r0-r12, lr}
        mov     r11, r12
        mrs     r5, cpsr                  @ (put IRQs back as found)
        ldr     r0, [r11, #MW_UPCN]
        add     r0, r0, #1
        str     r0, [r11, #MW_UPCN]
        ldr     r0, [r11, #MW_SERVING]
        ldr     r2, [r11, #MW_INUPC]
        orrs    r0, r0, r2
        bne     9f
        tst     r1, #3
        bne     9f
        mov     r0, #1
        str     r0, [r11, #MW_INUPC]
        mov     r6, r1                    @ the poll word
        RDCNT    r7, r8       @ when we came in
        ldr     r9, [r11, #MW_TP2CS]      @ 2 cs of the counter
1:      ldr     r0, [r6]
        cmp     r0, #0
        bne     8f
        RDCNT    r0, r1
        sub     r0, r0, r7
        cmp     r0, r9
        bhs     8f
        ldr     r10, [r11, #MW_IRQS]      @ doorbells so far
        ldr     r4, [r11, #MW_SERVED]
        mov     r0, #1                    @ (0.20) not GPU waits that could
        str     r0, [r11, #MW_NOBLK]      @ block: they're left for the callback
        bl      serve
        mov     r0, #0
        str     r0, [r11, #MW_NOBLK]
        ldr     r0, [r11, #MW_SERVED]
        subs    r0, r0, r4
        beq     2f
        ldr     r1, [r11, #MW_UPCSRV]
        add     r1, r1, r0
        str     r1, [r11, #MW_UPCSRV]
        b       1b                        @ served some: look again
2:      cpsid   i                         @ nothing to do: sleep until the
        ldr     r0, [r6]                  @ next interrupt, unless the word
        cmp     r0, #0                    @ is set or a doorbell came since
        bne     3f                        @ serve looked
        ldr     r0, [r11, #MW_IRQS]
        cmp     r0, r10
        bne     3f
        dsb
        wfi
3:      cpsie   i                         @ (the interrupt is taken here)
        b       1b
8:      mov     r0, #0
        str     r0, [r11, #MW_INUPC]
        bl      addcb                     @ (0.21) anything left: the callback
        msr     cpsr_c, r5
9:      pop     {r0-r12, lr}
        mov     pc, lr

hub_cb: push    {r0-r12, lr}
        mov     r11, r12
        mov     r0, #0
        str     r0, [r11, #MW_CBPEND]
        ldr     r0, [r11, #MW_CBRUNS]
        add     r0, r0, #1
        str     r0, [r11, #MW_CBRUNS]
        bl      icb_check                 @ (b91)
        ldr     r0, [r11, #MW_INSRV]      @ (b92) inside a serve (a callback
        cmp     r0, #0                    @ run by a served SWI): serve only
        beq     1f                        @ notes it; the outer frame's copy
        bl      serve                     @ stays as it is
        pop     {r0-r12, pc}
1:      ldr     r0, [sp, #56+44]          @ (b118) the pc it interrupted: inside
        bl      usb_nest                  @ USBDriver's wait?
        add     r0, sp, #56               @ (b90) the frame guard: the kernel's
        add     r1, r11, #MW_CBF          @ frame above ours (process_callbacks'
        ldmia   r0!, {r2-r9}              @ r0-r6, r10, r11, r12, lr, then the
        stmia   r1!, {r2-r9}              @ program's pc, r10-r12) holds the
        ldmia   r0, {r2-r8}               @ interrupted program's r0-r6 and PSR
        stmia   r1, {r2-r8}               @ while we serve with IRQs on
        bl      serve
        add     r0, r11, #MW_CBF
        ldr     r0, [r0, #36]             @ (b127) a PSR that isn't user mode's:
        and     r1, r0, #0x1F             @ noted, never changed (UnixLib met one
        cmp     r1, #0x10                 @ once on an ARMX6: was it there before
        beq     2f                        @ us, or not?)
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_CBPV]
        ldr     r0, [sp, #56+36]
        str     r0, [r1, #EX_CBPA]
        ldr     r0, [sp, #56+44]
        str     r0, [r1, #EX_CBPC]
        ldr     r0, [r1, #EX_CBPN]
        add     r0, r0, #1
        str     r0, [r1, #EX_CBPN]
2:
        add     r0, r11, #MW_EXT          @ (b118)
        mov     r1, #0
        str     r1, [r0, #EX_USBN]
        bl      cbf_check
        pop     {r0-r12, pc}

@ (b118) USBDriver (the ROM's, 1.33) waits inside its own callback: when a
@ device comes or goes it resets ports and waits for transfers there, and
@ lets other callbacks run meanwhile, MWC's among them. A thread's file SWI
@ served then could need a USB disc, whose transfer needs USBDriver, which
@ can't go on until we return. So file SWIs stay on the list till it's done
@ (tick_h asks again); everything else is served as ever. The kernel's frame
@ gives the pc the callback interrupted: USBDriver's there and only there.
@ r0 = that pc -> EX_USBN. r11 = MW. Keeps every register.
usb_nest:
        push    {r0-r4, lr}
        add     r4, r11, #MW_EXT
        ldr     r1, [r11, #MW_SMPTK]      @ (a USBDriver loaded later: looked
        ldr     r2, [r4, #EX_USBT]        @ up again after 10 s)
        sub     r1, r1, r2
        cmp     r1, #500
        blhs    usb_find
        mov     r3, #0
        ldr     r1, [r4, #EX_USBLO]
        ldr     r2, [r4, #EX_USBHI]
        cmp     r1, #0
        beq     1f
        cmp     r0, r1
        blo     1f
        cmp     r0, r2
        movlo   r3, #1
1:      str     r3, [r4, #EX_USBN]
        pop     {r0-r4, pc}

@ Where USBDriver's code is (its size is in the word before it, as for any
@ module). r11 = MW. Keeps every register; no error.
usb_find:
        push    {r0-r6, lr}
        add     r6, r11, #MW_EXT
        ldr     r0, [r11, #MW_SMPTK]
        str     r0, [r6, #EX_USBT]
        mov     r0, #18
        adrl    r1, str_usbd
        swi     XOS_Module                @ -> r3 its code
        movvs   r3, #0
        str     r3, [r6, #EX_USBLO]
        cmp     r3, #0
        ldrne   r0, [r3, #-4]
        addne   r0, r0, r3
        moveq   r0, #0
        str     r0, [r6, #EX_USBHI]
        CLRV
        pop     {r0-r6, pc}

@ Is thread r4's forwarded SWI one of FileSwitch's (or one that runs a
@ command or loads a file)? Z set: yes. Corrupts r0.
isfile: ldr     r0, [r4, #T_SWI]
        cmn     r0, #1                    @ (a fault to refresh: no SWI)
        beq     1f
        bic     r0, r0, #0x20000
        cmp     r0, #0x05                 @ OS_CLI
        cmpne   r0, #0x1E                 @ OS_Module
        cmpne   r0, #0x29                 @ OS_FSControl
        bxeq    lr
        cmp     r0, #0x08                 @ OS_File, Args, BGet, BPut, GBPB, Find
        blo     1f
        cmp     r0, #0x0D
        bhi     1f
        cmp     r0, r0
        bx      lr
1:      cmp     lr, #0                    @ NE
        bx      lr

@ (b90) After serving: compare the 15 words above hub_cb's frame with the
@ copy taken before. A difference is a write into the kernel's frame by
@ something we served (or anything that ran meanwhile): count it, keep the
@ word, both values and the last SWI served, and put the word back.
@ r11 = MW; sp = hub_cb's frame (r0-r12, lr) less our lr. Keeps r0-r12.
@ (b91) If hub_irq took the program's registers at the interrupt this
@ callback returns from (same pc and PSR), compare them with what the
@ kernel now holds for it: r0-r6 and r10-r12 in its frame above ours, r7-r9
@ in our own push (the kernel and earlier callbacks keep them). Count, and
@ keep the last difference. r11 = MW, sp = hub_cb's frame less our lr.
@ Keeps r0-r12.
        .macro  ICBR n, src
        ldr     r0, [r3, #(\n * 4)]
        ldr     r1, \src
        cmp     r0, r1
        movne   r4, #\n
        blne    icb_bad
        .endm
icb_check:
        push    {r0-r6, lr}
        add     r3, r11, #MW_CBF
        add     r3, r3, #ICB
        ldr     r0, [r3, #ICB_OK-ICB]
        cmp     r0, #0
        ldreq   r0, [r3, #ICB_SEEN-ICB]
        addeq   r0, r0, #1
        streq   r0, [r3, #ICB_SEEN-ICB]
        beq     9f
        mov     r0, #0
        str     r0, [r3, #ICB_OK-ICB]
        add     r2, sp, #32+56            @ the kernel's frame
        add     r5, sp, #32               @ hub_cb's push (r0-r12)
        ldr     r0, [r2, #44]             @ its pc
        ldr     r1, [r3, #52]
        cmp     r0, r1
        bne     9f
        ldr     r0, [r2, #36]             @ its PSR
        ldr     r1, [r3, #56]
        cmp     r0, r1
        bne     9f
        ldr     r0, [r3, #ICB_N-ICB]
        add     r0, r0, #1
        str     r0, [r3, #ICB_N-ICB]
        ICBR    0, "[r2, #0]"
        ICBR    1, "[r2, #4]"
        ICBR    2, "[r2, #8]"
        ICBR    3, "[r2, #12]"
        ICBR    4, "[r2, #16]"
        ICBR    5, "[r2, #20]"
        ICBR    6, "[r2, #24]"
        ICBR    7, "[r5, #28]"
        ICBR    8, "[r5, #32]"
        ICBR    9, "[r5, #36]"
        ICBR    10, "[r2, #48]"
        ICBR    11, "[r2, #52]"
        ICBR    12, "[r2, #56]"
9:      pop     {r0-r6, pc}
@ r4 register, r0 value at the interrupt, r1 now, r3 the capture
icb_bad:
        str     r4, [r3, #ICB_REG-ICB]
        str     r0, [r3, #ICB_CAP-ICB]
        str     r1, [r3, #ICB_FND-ICB]
        add     r0, r3, #ICB_RN-ICB
        ldr     r1, [r0, r4, lsl #2]
        add     r1, r1, #1
        str     r1, [r0, r4, lsl #2]
        ldr     r0, [r3, #52]
        str     r0, [r3, #ICB_PC-ICB]
        ldr     r0, [r3, #ICB_BAD-ICB]
        add     r0, r0, #1
        str     r0, [r3, #ICB_BAD-ICB]
        bx      lr

@ (b92) Count a forwarded SWI that acts on the program core 0 runs rather
@ than on the thread that asked: OS_Control, OS_Exit, OS_SetEnv, OS_CallBack,
@ OS_SetCallBack, OS_ChangeEnvironment, OS_ExitAndDie, OS_LeaveOS. r12 =
@ T_SWI. Keeps every register and the flags.
riskchk:
        push    {r0-r2, lr}
        mrs     r2, apsr
        bic     r0, r12, #0x20000
        bic     r0, r0, #0xFF000000
        adr     r1, risk_tab
1:      ldrb    lr, [r1], #1
        cmp     lr, #0
        beq     9f
        cmp     lr, r0
        bne     1b
        ldr     r1, [r11, #MW_RISKN]
        add     r1, r1, #1
        str     r1, [r11, #MW_RISKN]
        str     r12, [r11, #MW_RISKS]
9:      msr     apsr_nzcvq, r2
        pop     {r0-r2, pc}
risk_tab: .byte 0x0F, 0x11, 0x12, 0x15, 0x1B, 0x40, 0x50, 0x7C, 0
        .balign 4

cbf_check:
        push    {r0-r6, lr}
        add     r0, sp, #32+56            @ (our 8 words, then hub_cb's 14)
        add     r1, r11, #MW_CBF
        ldr     r2, [r0, #36]
        str     r2, [r1, #CBF_PSR]
        ldr     r2, [r1, #CBF_N]
        add     r2, r2, #1
        str     r2, [r1, #CBF_N]
        mov     r2, #0
1:      ldr     r3, [r0, r2, lsl #2]
        ldr     r4, [r1, r2, lsl #2]
        cmp     r3, r4
        beq     2f
        str     r2, [r1, #CBF_W]
        str     r4, [r1, #CBF_OLD]
        str     r3, [r1, #CBF_NEW]
        ldr     r5, [r11, #MW_LSWI]
        str     r5, [r1, #CBF_SWI]
        ldr     r5, [r1, #CBF_BAD]
        add     r5, r5, #1
        str     r5, [r1, #CBF_BAD]
        str     r4, [r0, r2, lsl #2]      @ put it back
2:      add     r2, r2, #1
        cmp     r2, #15
        blo     1b
        pop     {r0-r6, pc}
