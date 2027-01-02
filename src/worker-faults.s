@ MWC, worker-faults.s: the worker cores: aborts, interrupts and the slice, and cleaning caches.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ (0.15) A translation fault in application space may only mean the task's
@ slot grew (on core 0, or by a SWI this thread forwarded) after its private
@ table was captured. The first time at an address, send the thread to core 0
@ as if for a SWI (T_SWI = -1): in the task's turn core 0 refreshes the table
@ if the slot changed, and the thread retries the instruction. A second fault
@ at the same address with no SWI in between is a real one. r0 kind, r1 FSR,
@ r2 FAR, frame on this mode's stack (as tfault).
tfchk:  and     r3, r1, #0x400
        and     r12, r1, #0xF
        orr     r3, r12, r3, lsr #6       @ FS[4:0]
        cmp     r3, #5                    @ translation fault: section
        cmpne   r3, #7                    @ or page
        bne     tfault
        cmp     r2, #0x20000000           @ application space (TTBR0) only
        bhs     tfault
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r3, [r12, #D2_CUR]
        ldr     r12, [r3, #T_RTRY]
        cmp     r12, r2
        beq     tfault                    @ the second time: a real fault
        ldr     r12, [r3, #T_TASK]
        cmp     r12, #0
        beq     tfault
        str     r2, [r3, #T_RTRY]
        mvn     r0, #0
        str     r0, [r3, #T_SWI]          @ -1: refresh only, then retry
        mrc     p15, 0, r12, c13, c0, 4
        mov     r0, #0
        TMRCTL     r0    @ timer off
        bl      savectx                   @ (pc = the faulting instruction)
        cps     #0x13
        ldr     sp, [r12, #D2_STK_SVC]
        b       fwdq

@ A thread fault: r0 kind, r1 FSR, r2 FAR; the frame (r0-r12, faulting pc)
@ is on this mode's stack. The thread stops; the core carries on.
tfault: mrc     p15, 0, r12, c13, c0, 4
        ldr     r3, [r12, #D2_CUR]
        str     r0, [r3, #T_FKIND]
        str     r1, [r3, #T_FSR]
        str     r2, [r3, #T_FAR]
        ldr     r0, [sp, #52]
        str     r0, [r3, #T_FPC]
        bl      savectx
        cps     #0x13
        ldr     sp, [r12, #D2_STK_SVC]
        ldr     r3, [r12, #D2_CUR]
        ldr     r0, [r3, #T_FKIND]        @ (b121) a late abort: noted apart
        cmp     r0, #4
        bne     1f
        ldr     r0, [r3, #T_FSR]
        movw    r1, #0x40F
        and     r0, r0, r1
        movw    r1, #0x406                @ asynchronous external abort, or
        cmp     r0, r1
        movwne  r1, #0x408                @ parity error
        cmpne   r0, r1
        bleq    late_thr
1:                                        @ (0.45) a fault entry: the thread
        ldr     r2, [r3, #T_TASK]         @ handles it itself
        cmp     r2, #0
        ldrne   r8, [r2, #TK_FENTRY]
        cmpne   r8, #0
        beq     fd_bad
        ldr     r0, [r3, #T_FKIND]
        cmp     r0, #6                    @ (not a SWI from Thumb)
        beq     fd_bad
        ldr     r0, [r3, #T_FLAGS]        @ (nor a thread being killed)
        tst     r0, #1
        bne     fd_bad
        ldr     r4, [r3, #T_CTX+52]       @ the thread's sp
        sub     r4, r4, #FB_SIZE
        bic     r4, r4, #7
        mov     r9, r4
        add     r6, r3, #T_FKIND          @ kind, FSR, FAR, pc
        mov     r7, #4
        bl      fd_copy
        add     r6, r3, #T_CTX            @ r0-r15, CPSR, FPSCR
        mov     r7, #18
        bl      fd_copy
        add     r6, r3, #T_CTX+80         @ D0-D31
        mov     r7, #64
        bl      fd_copy
        add     r1, r3, #T_CTX            @ written: the thread goes on at the
        str     r9, [r1, #0]              @ entry, r0 = the block,
        str     r3, [r1, #4]              @ r1 = its handle,
        str     r9, [r1, #52]             @ sp = the block,
        mov     r0, #0
        str     r0, [r1, #56]             @ lr = 0
        mov     r0, #0x10                 @ USR, ARM (Thumb if bit 0)
        tst     r8, #1
        orrne   r0, r0, #0x20
        bicne   r8, r8, #1
        str     r8, [r1, #60]
        str     r0, [r1, #64]
        ldr     r0, [r3, #T_FKIND]        @ (0.45) an abort: known real now:
        cmp     r0, #3                    @ a fault at it again goes straight
        ldrhs   r0, [r3, #T_FAR]          @ to the thread (no refresh round
        strhs   r0, [r3, #T_RTRY]         @ trip)
        mov     r0, #0
        TMRCTL     r0    @ timer off
        ldr     r0, [r12, #D2_FDELIV]
        add     r0, r0, #1
        str     r0, [r12, #D2_FDELIV]
        clrex
        ldr     r10, [r12, #D2_SCHED]
        b       requeue

@ Copy r7 words from r6 (RMA) to r4 in the thread's memory, as the thread
@ (an abort there comes back at fd_bad, which ends the thread as before).
@ Moves r4 and r6; corrupts r5, r7.
fd_copy:
1:      ldr     r5, [r6], #4
fd_st:  strt    r5, [r4], #4
        subs    r7, r7, #1
        bne     1b
        bx      lr

fd_bad: mov     r0, #0
        TMRCTL     r0
        ldr     r0, [r12, #D2_TFAULTS]
        add     r0, r0, #1
        str     r0, [r12, #D2_TFAULTS]
        ldr     r10, [r12, #D2_SCHED]
        bl      sc_lock
        ldr     r3, [r12, #D2_CUR]        @ log it (0.10): kept after the task
        ldr     r0, [r10, #SC_FLOGI]      @ and its TCB have gone
        add     r1, r0, #1
        cmp     r1, #3
        movhs   r1, #0
        str     r1, [r10, #SC_FLOGI]
        mov     r1, #40
        mul     r0, r0, r1
        add     r0, r0, r10
        add     r0, r0, #SC_FLOG
        str     r3, [r0, #0]
        ldr     r1, [r3, #T_TASK]
        cmp     r1, #0
        ldrne   r1, [r1, #TK_WIMP]
        str     r1, [r0, #4]
        ldr     r1, [r3, #T_FKIND]
        str     r1, [r0, #8]
        ldr     r1, [r3, #T_FSR]
        str     r1, [r0, #12]
        ldr     r1, [r3, #T_FAR]
        str     r1, [r0, #16]
        ldr     r1, [r3, #T_FPC]
        str     r1, [r0, #20]
        ldr     r1, [r3, #T_CTX+56]
        str     r1, [r0, #24]
        ldr     r1, [r3, #T_CTX+52]
        str     r1, [r0, #28]
        RDCNT    r1, r2
        str     r1, [r0, #32]
        str     r2, [r0, #36]
        add     r0, r10, #SC_FREGS        @ (b86) every register, as saved
        add     r1, r3, #T_CTX            @ at the fault (r0-r12, sp, lr, pc,
        mov     r2, #17                   @ cpsr)
.Lfr1:  ldr     r4, [r1], #4
        str     r4, [r0], #4
        subs    r2, r2, #1
        bne     .Lfr1
        str     r3, [r10, #SC_FREGT]
        ldr     r1, [r10, #SC_FLOGN]
        add     r1, r1, #1
        str     r1, [r10, #SC_FLOGN]
        ldr     r3, [r12, #D2_CUR]        @ (b121, from UnixLib) its state first,
        mov     r0, #5                    @ then the word: core 0, told of a fault,
        str     r0, [r3, #T_STATE]        @ could look before the state said so.
        dmb                               @ (Freeing it waits for the lock.)
        ldr     r2, [r3, #T_TASK]         @ Tell the task: its fault word gets
        ldr     r2, [r2, #TK_FAULTW]      @ this thread's handle (written as the
        cmp     r2, #0                    @ thread, through its own table)
ff_st:  strtne  r3, [r2]
ff_done:
        bl      set_fwdw
        ldr     r0, [r12, #D2_CUR]
        mov     r1, #5
        bl      sc_reap
        b       rel_idle

v_und:  cpsid   af                        @ (0.45, as v_svc)
        .ifdef  PLAT_A9
        @ (b69) A thread reading the generic timer's counter (MRRC p15, 1,
        @ Rt, Rt2, c14: CNTVCT, as UnixLib does) on a Cortex-A9, which has
        @ none: answered here with MWC's counter, and the thread goes on.
        push    {r0-r12, lr}
        mrs     r0, spsr                  @ USR, ARM or Thumb, not in an IT block
        and     r1, r0, #0x1F
        cmp     r1, #0x10
        bne     .Lwu_no
        movw    r1, #0xFC00
        movt    r1, #0x0600
        tst     r0, r1
        bne     .Lwu_no
        tst     r0, #0x20
        bne     .Lwu_t
        ldr     r2, [lr, #-4]             @ ARM: MRRC p15, 1, Rt, Rt2, c14
        movw    r3, #0x0FFF
        movt    r3, #0x0FF0
        and     r3, r2, r3
        movw    r1, #0x0F1E
        movt    r1, #0x0C50
        cmp     r3, r1
        bne     .Lwu_no
        lsr     r7, r2, #28               @ (b80) its condition: AL, or
        cmp     r7, #0xE                  @ tested against the caller's flags
        beq     .Lwuc_go                 @ (a conditional MRRC that fails
        cmp     r7, #0xF                  @ may still trap: then it does
        beq     .Lwu_no                  @ nothing). &F: not this instruction
        mov     r9, #0
        msr     cpsr_f, r0
        adr     r8, .Lwuc_tab
        add     pc, r8, r7, lsl #3
.Lwuc_tab:
        moveq   r9, #1
        b       .Lwuc_chk
        movne   r9, #1
        b       .Lwuc_chk
        movhs   r9, #1
        b       .Lwuc_chk
        movlo   r9, #1
        b       .Lwuc_chk
        movmi   r9, #1
        b       .Lwuc_chk
        movpl   r9, #1
        b       .Lwuc_chk
        movvs   r9, #1
        b       .Lwuc_chk
        movvc   r9, #1
        b       .Lwuc_chk
        movhi   r9, #1
        b       .Lwuc_chk
        movls   r9, #1
        b       .Lwuc_chk
        movge   r9, #1
        b       .Lwuc_chk
        movlt   r9, #1
        b       .Lwuc_chk
        movgt   r9, #1
        b       .Lwuc_chk
        movle   r9, #1
        b       .Lwuc_chk
.Lwuc_chk:
        cmp     r9, #0
        ldmfdeq sp!, {r0-r12, pc}^      @ condition failed: on to the next
.Lwuc_go:
        ubfx    r4, r2, #12, #4
        ubfx    r5, r2, #16, #4
        mov     r6, #0
        b       .Lwu_go
.Lwu_t:    ldrh    r2, [lr, #-2]             @ Thumb-2: EC5x xF1E
        ldrh    r3, [lr]
        bic     r1, r2, #0xF
        movw    r7, #0xEC50
        cmp     r1, r7
        bne     .Lwu_no
        movw    r1, #0x0FFF
        and     r1, r3, r1
        movw    r7, #0x0F1E
        cmp     r1, r7
        bne     .Lwu_no
        and     r5, r2, #0xF
        ubfx    r4, r3, #12, #4
        mov     r6, #2
.Lwu_go:   cmp     r4, #13                   @ r0-r12 only, two different ones
        bhs     .Lwu_no
        cmp     r5, #13
        bhs     .Lwu_no
        cmp     r4, r5
        beq     .Lwu_no
        bl      a9_rdcnt
        str     r0, [sp, r4, lsl #2]
        str     r1, [sp, r5, lsl #2]
        ldr     lr, [sp, #52]
        add     lr, lr, r6
        str     lr, [sp, #52]
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r0, [r12, #D2_CNTEMU]
        add     r0, r0, #1
        str     r0, [r12, #D2_CNTEMU]
        ldmfd   sp!, {r0-r12, pc}^
.Lwu_no:
        pop     {r0-r12, lr}
        .endif
        push    {r0-r3}
        mrs     r0, spsr
        and     r1, r0, #0x1f
        cmp     r1, #0x10
        bne     1f
        tst     r0, #0x20
        subne   lr, lr, #2
        subeq   lr, lr, #4
        pop     {r0-r3}
        push    {r0-r12, lr}
        mov     r0, #1
        mov     r1, #0
        ldr     r2, [sp, #52]
        b       tfault
1:      pop     {r0-r3}
        mov     r0, #2
        b       fault
v_pabt: cpsid   f                         @ (0.45)
        push    {r0-r3}
        mrs     r0, spsr
        and     r1, r0, #0x1f
        cmp     r1, #0x10
        bne     1f
        pop     {r0-r3}
        sub     lr, lr, #4
        push    {r0-r12, lr}
        mov     r0, #3
        mrc     p15, 0, r1, c5, c0, 1     @ IFSR
        mrc     p15, 0, r2, c6, c0, 2     @ IFAR
        b       tfchk
1:      pop     {r0-r3}
        mov     r0, #4
        b       fault
v_dabt: cpsid   f                         @ (0.45)
        push    {r0-r3}
        mrs     r0, spsr
        and     r1, r0, #0x1f
        cmp     r1, #0x10
        beq     6f
        sub     r2, lr, #8                @ (b121) one late_take let in?
        adrl    r3, late_from
        sub     r3, r2, r3
        cmp     r3, #(late_to - late_from)
        bhi     7f
        mrc     p15, 0, r1, c5, c0, 0     @ DFSR
        mrc     p15, 0, r3, c13, c0, 4
        str     r1, [r3, #D2_LAGOT]
        orr     r0, r0, #0x100            @ back there with them masked
        msr     spsr_cxsf, r0
        pop     {r0-r3}
        sub     lr, lr, #8
        movs    pc, lr
@ (b121, review) Another late abort in our own code? They're masked there,
@ but for the first instructions of v_svc and v_und, which the processor
@ enters with them as the thread had them. Note it (that thread's, most
@ likely) and go back with them masked, instead of stopping the core.
7:      mrc     p15, 0, r2, c5, c0, 0     @ DFSR
        movw    r3, #0x40F
        and     r3, r2, r3
        cmp     r3, #0x400
        blo     6f
        and     r3, r3, #0xF
        cmp     r3, #6                    @ external abort, or
        cmpne   r3, #8                    @ parity error
        bne     6f
        orr     r0, r0, #0x100
        msr     spsr_cxsf, r0
        pop     {r0-r3}
        sub     lr, lr, #8
        push    {r0-r6, r12, lr}
        mrc     p15, 0, r1, c5, c0, 0
        mrc     p15, 0, r12, c13, c0, 4
        mov     r3, #D2_LLN
        bl      late_note
        pop     {r0-r6, r12, lr}
        movs    pc, lr
6:      cmp     r1, #0x13
        bne     2f
        sub     r2, lr, #8                @ the futex word read?
        adrl    r3, fw_ld
        cmp     r2, r3
        bne     3f
        pop     {r0-r3}
        adrl    lr, fw_bad
        movs    pc, lr                    @ back to SVC mode at fw_bad
3:      adrl    r3, ff_st                @ the fault word write?
        cmp     r2, r3
        bne     4f
        pop     {r0-r3}
        adr     lr, ff_done
        movs    pc, lr
4:      adrl    r3, fd_st                 @ (0.45) a fault block written?
        cmp     r2, r3
        bne     5f
        pop     {r0-r3}
        adrl    lr, fd_bad
        movs    pc, lr
5:      adrl    r3, co_first              @ (b124) a cache operation by address?
        sub     r1, r2, r3
        cmp     r1, #(co_last - co_first)
        bhs     51f
        pop     {r0-r3}
        adrl    lr, co_bad
        movs    pc, lr
51:     adrl    r3, fr_ld                 @ (0.45) a context block read?
        cmp     r2, r3
        bne     1f
        pop     {r0-r3}
        adrl    lr, fr_bad
        movs    pc, lr
2:      cmp     r1, #0x10
        bne     1f
        pop     {r0-r3}
        sub     lr, lr, #8
        push    {r0-r12, lr}
        mov     r0, #4
        mrc     p15, 0, r1, c5, c0, 0     @ DFSR
        mrc     p15, 0, r2, c6, c0, 0     @ DFAR
        b       tfchk
1:      pop     {r0-r3}
        mov     r0, #5
        b       fault

@ IRQ (only taken in user mode): the timer preempts.
v_irq:  cpsid   f                         @ (0.45)
        sub     lr, lr, #4
        push    {r0-r12, lr}
        mrc     p15, 0, r12, c13, c0, 4
        .ifdef PLAT_TI
        bl      ti_worker_irq
        .else
        ldr     r9, [r12, #D2_HALSB]
        ldr     r3, [r12, #D2_IRQSRC]
        blx     r3
        .endif
        mrc     p15, 0, r12, c13, c0, 4
        cmn     r0, #1
        beq     8f
        ldr     r1, [r12, #D2_TIMERDEV]
        cmp     r0, r1
        beq     tick
        ldr     r1, [r12, #D2_DBDEV]      @ (b65) the doorbell: new work.
        cmp     r1, #0                    @ EOI it; the idle loop sees
        ble     .Lnotdb                   @ D2_DBW move and looks again
        cmp     r0, r1                    @ (b109: the Pi's too)
        bne     .Lnotdb
        ldr     r1, [r12, #D2_DBW]
        add     r1, r1, #1
        str     r1, [r12, #D2_DBW]
        .ifdef PLAT_TI
        bl      ti_worker_eoi
        .else
        .ifndef PLAT_A9
        push    {r0, r1}                  @ (b109) the device's own clear
        ldr     r0, [r12, #D2_DBELL]      @ first, as core 0's hub_irq (the
        ldr     r2, [r0, #56]             @ BCM2836 kind is a mailbox, level:
        blx     r2                        @ this core's, HALDevice_ClearIRQ)
        dsb                               @ (b136) as hub_irq
        mrc     p15, 0, r12, c13, c0, 4
        pop     {r0, r1}                  @ (8 bytes: the stack stays aligned)
        .endif
        ldr     r9, [r12, #D2_HALSB]
        ldr     r2, [r12, #D2_IRQCLR]
        blx     r2
        mrc     p15, 0, r12, c13, c0, 4
        .endif
        .ifdef  PLAT_A9
        ldr     r1, [r12, #D2_SCHED]      @ (b72) the restart's doorbell?
        ldr     r1, [r1, #SC_RSTPARK]
        cmp     r1, #0
        bne     a9_resetpark
        .else
        .ifdef  PLAT_TI
        ldr     r1, [r12, #D2_SCHED]
        ldr     r1, [r1, #SC_RSTPARK]
        cmp     r1, #0
        bne     ti_reset_park
        .endif
        .endif
        bl      l1_answer                 @ (b120) core 0 wants our L1 cleaned?
        ldr     r3, [r12, #D2_CUR]        @ (b109) a hold (pages moving, a
        cmp     r3, #0                    @ park, a table drop or a new table)
        beq     .Ldb9                     @ wants this thread off now: as its
        ldr     r10, [r12, #D2_SCHED]     @ tick would, without waiting for
        ldr     r0, [r10, #SC_HOLD]       @ it. Other doorbells (new work)
        ldr     r1, [r3, #T_TASK]         @ leave it running, as before
        ldr     r1, [r1, #TK_HOLD]
        orr     r0, r0, r1
        ldr     r1, [r12, #D2_TTBDROP]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_FLAGS]        @ (review) killed, suspended
        orr     r0, r0, r1
        ldr     r1, [r3, #T_SUSP]
        orr     r0, r0, r1
        ldr     r1, [r10, #SC_GEN]
        ldr     r2, [r12, #D2_GEN]
        eor     r1, r1, r2
        orr     r0, r0, r1
        ldr     r2, [r12, #D2_CORE]       @ (b118) a higher thread waits
        add     r2, r10, r2
        ldrb    r1, [r2, #SC_PREB]
        orrs    r0, r0, r1
        beq     .Ldb9
        mov     r1, #0
        TMRCTL  r1                        @ its slice timer off, as a tick's
        isb
        b       .Ltick_pre
.Ldb9:  pop     {r0-r12, lr}
        movs    pc, lr
.Lnotdb:
        str     r0, [r12, #D2_OTHERDEV]   @ not ours: just EOI it
        ldr     r1, [r12, #D2_OTHER]
        add     r1, r1, #1
        str     r1, [r12, #D2_OTHER]
        .ifdef PLAT_TI
        bl      ti_worker_eoi
        .else
        ldr     r9, [r12, #D2_HALSB]
        ldr     r2, [r12, #D2_IRQCLR]
        blx     r2
        .endif
        pop     {r0-r12, lr}
        movs    pc, lr
8:      ldr     r1, [r12, #D2_SPUR]
        add     r1, r1, #1
        str     r1, [r12, #D2_SPUR]
        pop     {r0-r12, lr}
        movs    pc, lr
tick:   mov     r1, #0
        TMRCTL     r1    @ timer off (level-triggered)
        isb
        .ifdef PLAT_TI
        bl      ti_worker_eoi
        .else
        ldr     r9, [r12, #D2_HALSB]
        ldr     r2, [r12, #D2_IRQCLR]
        blx     r2                        @ EOI
        .endif
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r1, [r12, #D2_TICKS]
        add     r1, r1, #1
        str     r1, [r12, #D2_TICKS]
        bl      wd_check                  @ (0.25)
        .ifdef  PLAT_A9
        ldr     r3, [r12, #D2_SCHED]      @ (b72) restarting: stop here
        ldr     r3, [r3, #SC_RSTPARK]
        cmp     r3, #0
        bne     a9_resetpark
        .else
        .ifdef  PLAT_TI
        ldr     r3, [r12, #D2_SCHED]
        ldr     r3, [r3, #SC_RSTPARK]
        cmp     r3, #0
        bne     ti_reset_park
        .endif
        .endif
        ldr     r3, [r12, #D2_CUR]
        cmp     r3, #0
        bne     1f
        .ifdef  DOORBELL_WFI              @ (b61) idle (the A9's 1 ms wake):
        sev                               @ the WFE wakes whenever this came
        .endif
        pop     {r0-r12, lr}
        movs    pc, lr
1:      ldr     r10, [r12, #D2_SCHED]     @ (0.47b) nothing else could run here
        ldr     r0, [r10, #SC_HEAD]       @ (empty queue, no hold, no deadline,
        ldr     r1, [r10, #SC_TAIL]       @ no reload, no table change, the
        cmp     r0, r1                    @ thread not killed, suspended or
        bne     2f                        @ held): let it run on, without the
        ldr     r0, [r10, #SC_HOLD]       @ save, the queue and the lock. A
        ldr     r1, [r10, #SC_NDLLO]      @ requeue let an idle core take it,
        ldr     r2, [r10, #SC_NDLHI]      @ moving it every tick, cold caches
        orrs    r4, r1, r2                @ and all (GearDox's JIT: 1.4x
        beq     .Ltk_nd                   @ slower than core 0). (b118) A
        RDCNT   r4, r5                    @ deadline only when it has passed:
        subs    r4, r4, r1                @ one pending, however far off, used
        sbcs    r5, r5, r2                @ to make every tick the long way
        orrhs   r0, r0, #1
.Ltk_nd:
        ldr     r1, [r10, #SC_MOVETO]
        orr     r0, r0, r1
        ldr     r1, [r12, #D2_TTBDROP]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_FLAGS]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_SUSP]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_TASK]
        ldr     r1, [r1, #TK_HOLD]
        orr     r0, r0, r1
        ldr     r1, [r10, #SC_GEN]
        ldr     r2, [r12, #D2_GEN]
        eor     r1, r1, r2
        orrs    r0, r0, r1
        bne     2f
        bl      acct                      @ its time so far, then a new slice
        RDCNT    r1, r2
        str     r1, [r12, #D2_RUNSTLO]
        str     r2, [r12, #D2_RUNSTHI]
        ldr     r1, [r12, #D2_FASTT]
        add     r1, r1, #1
        str     r1, [r12, #D2_FASTT]
        ldr     r1, [r12, #D2_SLICE]
        TMRVAL     r1    @ CNTP_TVAL = slice
        mov     r1, #1
        TMRCTL     r1    @ timer on
        isb
        pop     {r0-r12, lr}
        movs    pc, lr
2:
.Ltick_pre:                               @ (b109) a hold's doorbell too
        bl      savectx                   @ from the IRQ stack
        cpsid   if, #0x13                 @ (0.45: FIQ too)
        ldr     sp, [r12, #D2_STK_SVC]
        ldr     r10, [r12, #D2_SCHED]
        b       requeue

v_reset: mov    r0, #1
        b       fault
v_resv: mov     r0, #6
        b       fault
v_fiq:  mov     r0, #8
@ An exception in our own code: record it and stop this core.
fault:  mrc     p15, 0, r12, c13, c0, 4
        str     lr, [r12, #D2_F_LR]
        mrs     r1, spsr
        str     r1, [r12, #D2_F_SPSR]
        mrc     p15, 0, r1, c5, c0, 0
        str     r1, [r12, #D2_DFSR]
        mrc     p15, 0, r1, c6, c0, 0
        str     r1, [r12, #D2_DFAR]
        mrc     p15, 0, r1, c5, c0, 1
        str     r1, [r12, #D2_IFSR]
        mrc     p15, 0, r1, c6, c0, 2
        str     r1, [r12, #D2_IFAR]
        dsb
        str     r0, [r12, #D2_FAULT]      @ (0.45: the scheduler lock is kept
        dsb                               @ if held: its lists may be half
                                          @ changed. The lock word names this
                                          @ core, and the other workers draw
                                          @ the watchdog record while they
                                          @ wait for it)
        sev
2:      wfe
        .ifdef  PLAT_A9                   @ (b118) a restart: this core too
        ldr     r0, [r12, #D2_SCHED]
        ldr     r0, [r0, #SC_RSTPARK]
        cmp     r0, #0
        bne     a9_resetpark
        .endif
        .ifdef  PLAT_TI
        ldr     r0, [r12, #D2_SCHED]
        ldr     r0, [r0, #SC_RSTPARK]
        cmp     r0, #0
        bne     ti_reset_park
        .endif
        b       2b

@ (b120) A worker (r12 = D2): core 0 wants every L1 data cache cleaned
@ (MWC_CacheOp 4)? Do ours, say so, and wait until every core has: no line
@ may move to one that's done. From its doorbell's interrupt, or the idle
@ loop. IRQs are off. Corrupts r0-r6, r8, r9.
l1_answer:
        ldr     r9, [r12, #D2_SCHED]
        .ifdef  PLAT_TI
        ldr     r8, [r9, #SC_A15REQ]      @ erratum 798181: core 0 has dropped
        ldr     r0, [r9, #SC_A15ACK]      @ translations. What this core did with
        cmp     r8, r0                    @ the old ones is finished first, and
        beq     1f                        @ no exclusive access straddles it
        dmb
        clrex
        mrc     p15, 0, r0, c1, c0, 1
        str     r0, [r9, #SC_A15ACR]
        RDCNT   r0, r1
        str     r0, [r9, #SC_A15CNT]
        dmb
        str     r8, [r9, #SC_A15ACK]
        dsb
1:
        .endif
        ldr     r8, [r9, #SC_L1REQ]
        cmp     r8, #0
        bxeq    lr
        push    {r7, lr}
        bl      l1_clean
        ldr     r0, [r12, #D2_CORE]
        add     r0, r9, r0, lsl #2
        str     r8, [r0, #SC_L1ACK]
        dsb
1:      ldr     r0, [r9, #SC_L1REQ]
        cmp     r0, r8
        beq     1b
        dmb
        pop     {r7, pc}

@ (b120) This core's L1 data cache cleaned and invalidated, by set and way.
@ IRQs are off. On a worker and on core 0. Corrupts r0-r6.
l1_clean:
        push    {r7}
        mrc     p15, 2, r7, c0, c0, 0     @ (b121, review) CSSELR, put back: this
        mov     r0, #0                    @ may interrupt whoever set it
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4                @ log2 of the line's bytes
        ubfx    r2, r0, #3, #10           @ ways - 1
        ubfx    r3, r0, #13, #15          @ sets - 1
        clz     r4, r2
        dsb
1:      mov     r5, r3
2:      lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c14, 2    @ DCCISW
        subs    r5, r5, #1
        bge     2b
        subs    r2, r2, #1
        bge     1b
        dsb
        mcr     p15, 2, r7, c0, c0, 0
        isb
        pop     {r7}
        bx      lr
