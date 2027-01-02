@ MWC, serve.s: core 0: running SWIs for the worker cores.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ (0.35) serve's state is in MW, so it must not run inside itself (a
@ callback while a served SWI drops to user mode, say): note it and ask
@ again when the outer one ends.
serve:  push    {r0, lr}
        ldr     r0, [r11, #MW_INSRV]      @ (0.36) the outer serve's sp: nested
        cmp     r0, #0                    @ only if we're deeper on the same
        beq     1f                        @ stack. A served SWI that never came
        cmp     sp, r0                    @ back (the task ended inside it)
        bhs     2f                        @ leaves a stale mark: ignore it
        mov     r0, #1
        str     r0, [r11, #MW_CBAGAIN]
        b       9f
1:      ldr     r0, [r11, #MW_TASKNEW]    @ (b130)
        cmp     r0, #0
        blne    free_dead
        str     sp, [r11, #MW_INSRV]
        bl      serve_body
        mov     r0, #0
        str     r0, [r11, #MW_INSRV]
        ldr     r0, [r11, #MW_CBAGAIN]
        cmp     r0, #0
        movne   r0, #0
        strne   r0, [r11, #MW_CBAGAIN]
        blne    addcb
9:      pop     {r0, pc}
2:      bl      orphans                   @ (b130) and its thread may be waiting
        b       1b

@ (b130) The serve that was running seems never to have come back (its mark is
@ stale), and none is running now. A plain program's thread in state 7 (core 0
@ running its SWI) would then wait for ever: it counted as live, so MWC
@ couldn't be replaced and the clock cap stayed on. End it, and note its task
@ (TK_DEAD). Plain programs only: TaskWindow puts the SVC stack away in the
@ middle of a SWI and brings it back later, so for a program in one the SWI
@ may only be waiting. (A Wimp task that ends is seen by s_closedown.)
@ SVC mode. Keeps every register.
orphans:
        push    {r0-r10, r12, lr}
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     9f
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r9, [r11, #MW_THREADS]
1:      cmp     r9, #0
        beq     3f
        ldr     r0, [r9, #T_STATE]
        cmp     r0, #7
        bne     2f
        ldr     r1, [r9, #T_TASK]
        ldr     r0, [r1, #TK_PLAIN]
        cmp     r0, #0
        beq     2f
        ldr     r0, [r1, #TK_WIMP]
        cmp     r0, #0
        bne     2f
        mov     r0, #1
        str     r0, [r1, #TK_DEAD]
        str     r0, [r11, #MW_ANYDEAD]
        ldr     r0, [r11, #MW_SERVING]    @ its marks go too (not a GPU wait's
        cmp     r0, r9                    @ that's beginning: upc_h's)
        moveq   r0, #0
        streq   r0, [r11, #MW_SERVING]
        streq   r0, [r11, #MW_PRBON]
        streq   r0, [r11, #MW_PRBANY]
        mov     r0, r9
        mov     r1, #4
        WCALL   IMG_REAP
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_ORPHN]
        add     r0, r0, #1
        str     r0, [r1, #EX_ORPHN]
2:      ldr     r9, [r9, #T_LINK]
        b       1b
3:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
9:      pop     {r0-r10, r12, pc}

@ (b130) In a callback, before a new program runs (MW_TASKNEW): free the
@ records of plain programs that ended inside a
@ served SWI (TK_DEAD), whose exit handler has gone, and a program has started
@ since (TK_NEW). Their other threads would go on in memory that's the next
@ program's now. Keeps every register.
free_dead:
        push    {r0-r4, r12, lr}
        mov     r0, #0
        str     r0, [r11, #MW_TASKNEW]
1:      bl      env_task
        mov     r3, r0
        mov     r2, #0                    @ (any left?)
        ldr     r4, [r11, #MW_TASKS]
2:      cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #TK_DEAD]
        orr     r2, r2, r0
        cmp     r3, #0
        bne     3f
        cmp     r0, #1
        bne     3f
        ldr     r1, [r4, #TK_NEW]
        cmp     r1, #1
        bne     3f
        ldr     r1, [r4, #TK_WIMP]
        cmp     r1, #0
        bne     3f
        mov     r0, #2                    @ (once: if a core doesn't let go it
        str     r0, [r4, #TK_DEAD]        @ stays, till get_task looks)
        mov     r0, r4
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        b       1b
3:      ldr     r4, [r4, #TK_NEXT]
        b       2b
9:      str     r2, [r11, #MW_ANYDEAD]
        CLRV
        pop     {r0-r4, r12, pc}

@ (0.46) Which file handles that forwarded SWIs asked about are on a local
@ disc filing system now: MW_FHOK for this serve (isfree serves OS_GBPB,
@ OS_BGet/BPut and OS_Args on them in any task's turn). FileSwitch says
@ each time (OS_Args 254), so a handle closed and reused for a pipe, a
@ device or a network file is seen; a handle not open any more is
@ forgotten. Filing systems by name (OS_FSControl 33), kept in MW_FSOK.
fh_check:
        push    {r4-r9, lr}
        bl      fh_forget
        mov     r4, #1                    @ handle
1:      cmp     r4, #256
        bhs     9f
        lsr     r5, r4, #5
        add     r5, r11, r5, lsl #2
        ldr     r6, [r5, #MW_FHREQ]
        and     r0, r4, #31
        lsrs    r7, r6, r0                @ (0.47) none asked for in the rest
        addeq   r4, r4, #32               @ of this word: on to the next
        biceq   r4, r4, #31
        beq     1b
        mov     r7, #1
        lsl     r7, r7, r0
        tst     r6, r7
        beq     8f
        mov     r0, #254
        mov     r1, r4
        swi     0x20009                   @ XOS_Args 254: the stream's info
        bvs     6f
        tst     r0, #0x800                @ unallocated
        bne     6f
        and     r8, r2, #0xFF             @ its filing system
        cmp     r8, #0
        beq     6f
        add     r9, r11, r8
        add     r9, r9, #MW_FSOK
        ldrb    r0, [r9]
        cmp     r0, #0
        bne     3f
        mov     r0, r8
        bl      fs_local                  @ -> r0 1 or 2
        strb    r0, [r9]
3:      cmp     r0, #1
        bne     8f
        ldr     r0, [r5, #MW_FHOK]        @ a local disc: served in any turn
        orr     r0, r0, r7
        str     r0, [r5, #MW_FHOK]
        b       8f
6:      bic     r6, r6, r7                @ not open: forget it
        str     r6, [r5, #MW_FHREQ]
8:      add     r4, r4, #1
        b       1b
9:      pop     {r4-r9, pc}

@ (0.46) No handle known to be on a local disc (an OS_Find was served).
fh_forget:
        push    {r0-r1, lr}
        add     r0, r11, #MW_FHOK
        mov     r1, #0
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0]
        pop     {r0-r1, pc}

@ (0.46) Filing system r0 a local disc? -> r0 1 yes, 2 no. By name.
fs_local:
        push    {r1-r6, lr}
        sub     sp, sp, #32
        mov     r1, r0
        mov     r0, #33
        mov     r2, sp
        mov     r3, #32
        mov     r4, #0
        strb    r4, [sp]
        swi     0x20029                   @ XOS_FSControl 33: number to name
        movvs   r0, #2
        bvs     9f
        adr     r4, fs_names
1:      ldrb    r0, [r4]
        cmp     r0, #0
        moveq   r0, #2                    @ end of the list: no
        beq     9f
        mov     r5, sp
        mov     r6, r4
2:      ldrb    r0, [r5], #1
        ldrb    r1, [r6], #1
        sub     r2, r0, #'A'              @ (0.47) letters in either case
        cmp     r2, #25
        orrls   r0, r0, #0x20
        sub     r2, r1, #'A'
        cmp     r2, #25
        orrls   r1, r1, #0x20
        cmp     r0, r1
        bne     3f
        cmp     r0, #0
        bne     2b
        mov     r0, #1                    @ the same: yes
        b       9f
3:      ldrb    r0, [r4], #1              @ the next name
        cmp     r0, #0
        bne     3b
        b       1b
9:      add     sp, sp, #32
        pop     {r1-r6, pc}
fs_names:
        .asciz  "SDFS"
        .asciz  "ADFS"
        .asciz  "SCSI"
        .asciz  "SCSIFS"
        .asciz  "RAM"
        .asciz  "RAMFS"
        .asciz  "IXFS"
        .asciz  "HostFS"
        .asciz  "FAT32"
        .asciz  "FAT32FS"
        .asciz  "DOSFS"
        .byte   0
        .balign 4

@ Run the SWIs of every thread of the task paged in now, one at a time.
serve_body:
        push    {r4-r10, lr}
        ldr     r0, [r11, #MW_MOVEDP]     @ (b85) a slot change seen in a
        cmp     r0, #0                    @ service call while &8000 wasn't
        beq     .Lmv1                     @ mapped: check it here, where
        mov     r0, #0                    @ mapping it is safe
        str     r0, [r11, #MW_MOVEDP]
        bl      cur_idt
        bl      refresh_if_changed
.Lmv1:
        ldr     r0, [r11, #MW_FHNEED]     @ (b82) handles checked (OS_Args
        cmp     r0, #0                    @ 254 each) only for 64 serves after
        subne   r0, r0, #1                @ another task's file SWI asked; else
        strne   r0, [r11, #MW_FHNEED]     @ just none known (0.46)
        bleq    fh_forget
        blne    fh_check
        bl      v3d_check                 @ (0.31)
        ldr     r5, [r11, #MW_SRVGEN]     @ (0.21)
        add     r5, r5, #1
        str     r5, [r11, #MW_SRVGEN]
        mov     r5, #0                    @ anything served?
        RDCNT    r0, r1       @ (level 8) this callback starts now;
        str     r0, [r11, #MW_SRVST]      @ a new 10 ms window?
        ldr     r2, [r11, #MW_C0WT]       @ (b77) straight from MWC_Core0Wait:
        sub     r2, r0, r2                @ core 0's task is only waiting for
        ldr     r3, [r11, #MW_TPCS]       @ its threads, so no 40% limit:
        cmp     r2, r3                    @ pausing would only slow it down.
        movhs   r2, #0                    @ (b81: within 10 ms, not 1, of the
        bhs     .Lsf1                     @ wait, and the task paged in now is
        push    {r0, r1}                  @ the one that waited)
        bl      cur_idt
        ldr     r2, [r11, #MW_C0WID]
        cmp     r0, r2
        pop     {r0, r1}
        moveq   r2, #1
        movne   r2, #0
.Lsf1:  str     r2, [r11, #MW_SRVFREE]
        cmp     r2, #0
        ldrne   r3, [r11, #MW_FREEN]
        addne   r3, r3, #1
        strne   r3, [r11, #MW_FREEN]
        ldr     r1, [r11, #MW_WINST]
        sub     r2, r0, r1
        ldr     r3, [r11, #MW_TPCS]
        cmp     r2, r3
        strhs   r0, [r11, #MW_WINST]
        movhs   r1, #0
        strhs   r1, [r11, #MW_WINUSE]
        bl      fill_wimp                 @ (0.22)
        bl      overbudget                @ already used up: pause at once
        bhs     8f
1:      ldr     r10, [r11, #MW_SC]
        bl      cur_idt
        mov     r7, r0
        cmp     r7, #0
        beq     9f
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r4, [r10, #SC_FWDHEAD]
2:      cmp     r4, #0
        beq     5f
        add     r1, r11, #MW_EXT          @ (b118) inside USBDriver's wait: no
        ldr     r0, [r1, #EX_USBN]        @ file SWIs, they wait for a tick
        cmp     r0, #0
        beq     37f
        bl      isfile
        bne     37f
        mov     r0, #1
        str     r0, [r1, #EX_USBHELD]
        ldr     r0, [r1, #EX_USBHC]
        add     r0, r0, #1
        str     r0, [r1, #EX_USBHC]
        b       34f
37:     ldr     r0, [r4, #T_TASK]
        ldr     r0, [r0, #TK_ID]
        cmp     r0, r7
        beq     3f
        bl      isfree                    @ (0.44) another task's thread whose
        bne     36f                       @ SWI needs no Wimp context: now
        ldr     r0, [r11, #MW_ANYT]
        add     r0, r0, #1
        str     r0, [r11, #MW_ANYT]
        b       31f
36:     ldr     r0, [r11, #MW_ANYPRB]     @ (0.28) another task's thread: a GPU
        cmp     r0, #0                    @ wait whose memory is all outside
        beq     34f                       @ the application slot can be tried
        cmp     r0, #2                    @ (0.31) auto: only with V3DRender 0.59+
        ldreq   r0, [r11, #MW_V3DOK]
        cmpeq   r0, #0
        beq     34f
        bl      isany                     @ with timeout 0 now, once a tick
        bne     34f
        ldr     r0, [r4, #T_ANYG]
        ldr     r1, [r11, #MW_SMPTK]
        cmp     r0, r1
        beq     34f
        str     r1, [r4, #T_ANYG]
        mov     r0, #1
        str     r0, [r11, #MW_PRBON]
        str     r0, [r11, #MW_PRBANY]
        b       31f
34:     ldr     r4, [r4, #T_NEXT]
        b       2b
3:      ldr     r0, [r11, #MW_NOBLK]      @ (0.20) inside a GPU wait: not a
        cmp     r0, #0                    @ forwarded GPU wait that could block
        beq     31f
        bl      isblk
        bne     31f
        ldr     r0, [r11, #MW_PRBOK]      @ (0.21) a WAIT_BO or SYNCOBJ_WAIT:
        cmp     r0, #0                    @ try it with timeout 0 first, once
        beq     32f                       @ in this serve
        ldr     r0, [r4, #T_PRBG]
        ldr     r1, [r11, #MW_SRVGEN]
        cmp     r0, r1
        beq     32f
        mov     r0, #1
        str     r0, [r11, #MW_PRBON]
        b       31f
32:     ldr     r0, [r11, #MW_UPCSKIP]
        add     r0, r0, #1
        str     r0, [r11, #MW_UPCSKIP]
        ldr     r4, [r4, #T_NEXT]
        b       2b
31:     ldr     r0, [r11, #MW_NOBLK]      @ (0.24) log what's served inside
        cmp     r0, #0                    @ a GPU wait: SWI and r1
        beq     33f
        ldr     r0, [r11, #MW_INLOGN]
        and     r1, r0, #7
        add     r0, r0, #1
        str     r0, [r11, #MW_INLOGN]
        add     r1, r11, r1, lsl #3
        add     r1, r1, #MW_INLOG-1024
        add     r1, r1, #1024
        ldr     r0, [r4, #T_SWI]
        str     r0, [r1]
        ldr     r0, [r4, #T_CTX+4]
        str     r0, [r1, #4]
33:     mov     r0, r4
        WCALL   IMG_UFWD
        mov     r0, #7
        str     r0, [r4, #T_STATE]
5:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        cmp     r4, #0
        beq     9f
        RDCNT    r0, r1       @ (0.16) how long it waited for core 0
        str     r0, [r11, #MW_SVT0]
        ldr     r1, [r4, #T_FWDT]
        sub     r0, r0, r1
        bl      ticks_us
        bl      latrec
        str     r4, [r11, #MW_SERVING]
        ldr     r12, [r4, #T_SWI]
        str     r12, [r11, #MW_LSWI]      @ (b90) for the frame guard
        bl      riskchk                   @ (b92)
        cmn     r12, #1                   @ (0.15) a translation fault: refresh only
        beq     20f
        mov     r0, #0
        str     r0, [r4, #T_RTRY]
        bic     r0, r12, #0x20000         @ (b124) the whole form of
        cmp     r0, #0x6E                 @ OS_SynchroniseCodeAreas: every core's
        beq     23f                       @ L1 cleaned, then the instruction side
        ldr     r0, [r11, #MW_PRBON]      @ (0.21) a probe: keep the thread's
        cmp     r0, #0                    @ registers and the timeout, and ask
        beq     40f                       @ with timeout 0
        add     r0, r4, #T_CTX
        movw    r1, #MW_PRBR
        add     r1, r11, r1
        mov     r2, #10
42:     ldr     r3, [r0], #4
        str     r3, [r1], #4
        subs    r2, r2, #1
        bne     42b
        ldr     r3, [r4, #T_CTX+64]
        str     r3, [r1]
        ldr     r0, [r4, #T_CTX+8]
        ldr     r1, [r0, #8]
        str     r1, [r11, #MW_PRBT]
        ldr     r1, [r0, #12]
        str     r1, [r11, #MW_PRBT+4]
        mov     r1, #0
        str     r1, [r0, #8]
        str     r1, [r0, #12]
40:     push    {r4, r11}
        add     r10, r4, #T_CTX
        ldr     r0, [r10, #64]            @ (b118) the thread's own flags in (V
        bic     r0, r0, #0x10000000       @ clear), so a SWI that leaves C alone
        msr     cpsr_f, r0                @ gives back the thread's
        ldm     r10, {r0-r9}
        swi     XOS_CallASWIR12
        ldr     r10, [sp]
        add     r10, r10, #T_CTX
        blvs    err_own                   @ (b129) before another error goes in its place
        stm     r10, {r0-r9}
        ldr     r1, [r10, #64]
        bic     r1, r1, #0x30000000
        orrvs   r1, r1, #0x10000000       @ V, as the SWI returned
        orrcs   r1, r1, #0x20000000       @ (b118) and C: OS_BGet's end of file,
                                          @ OS_ReadC's Escape, OS_Byte's results
        str     r1, [r10, #64]
        pop     {r4, r11}
        ldr     r0, [r11, #MW_PRBON]      @ (0.21) after a probe: the timeout
        cmp     r0, #0                    @ back; if it wasn't done (-ETIME),
        beq     49f                       @ the thread back as it was, on the
        mov     r0, #0                    @ queue for the callback
        str     r0, [r11, #MW_PRBON]
        ldr     r0, [r11, #MW_PRBR+8]
        ldr     r1, [r11, #MW_PRBT]
        str     r1, [r0, #8]
        ldr     r1, [r11, #MW_PRBT+4]
        str     r1, [r0, #12]
        ldr     r0, [r4, #T_CTX]
        cmn     r0, #62
        bne     48f
        ldr     r1, [r4, #T_FLAGS]
        tst     r1, #1
        bne     48f
        movw    r0, #MW_PRBR
        add     r0, r11, r0
        add     r1, r4, #T_CTX
        mov     r2, #10
43:     ldr     r3, [r0], #4
        str     r3, [r1], #4
        subs    r2, r2, #1
        bne     43b
        ldr     r3, [r0]
        str     r3, [r4, #T_CTX+64]
        ldr     r0, [r11, #MW_SRVGEN]
        str     r0, [r4, #T_PRBG]
        ldr     r0, [r11, #MW_PRBD]
        add     r0, r0, #1
        str     r0, [r11, #MW_PRBD]
        mov     r0, #0
        str     r0, [r11, #MW_SERVING]
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        mov     r0, #6
        str     r0, [r4, #T_STATE]
        mov     r0, #0
        str     r0, [r4, #T_NEXT]
        ldr     r2, [r10, #SC_FWDTAIL]
        cmp     r2, #0
        streq   r4, [r10, #SC_FWDHEAD]
        strne   r4, [r2, #T_NEXT]
        str     r4, [r10, #SC_FWDTAIL]
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        ldr     r0, [r11, #MW_PRBANY]     @ (0.28) another task's: it waits for
        cmp     r0, #0                    @ its own task's turn (or the next tick)
        mov     r0, #0
        str     r0, [r11, #MW_PRBANY]
        ldrne   r0, [r11, #MW_ANYN]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_ANYN]
        bne     1b
        bl      addcb                     @ (served when core 0 is back in user mode)
        b       1b
48:     ldr     r0, [r11, #MW_PRBN]
        add     r0, r0, #1
        str     r0, [r11, #MW_PRBN]
49:     RDCNT    r0, r1       @ (0.16) how long core 0 ran it
        ldr     r1, [r11, #MW_SVT0]
        sub     r0, r0, r1
        bl      ticks_us
        ldr     r1, [r11, #MW_SRVSUM]
        add     r1, r1, r0
        str     r1, [r11, #MW_SRVSUM]
        ldr     r1, [r11, #MW_SRVMAX]
        cmp     r0, r1
        strhi   r0, [r11, #MW_SRVMAX]
        ldrhi   r1, [r4, #T_SWI]
        strhi   r1, [r11, #MW_SRVMAXN]
        bl      swirec                    @ (0.40) r0 = core-0 µs
        ldr     r0, [r4, #T_SWI]          @ (0.46) OS_Find (opens or closes
        bic     r0, r0, #0x20000          @ handles): the handles checked
        cmp     r0, #0x0D                 @ this time aren't known now
        bleq    fh_forget
        ldr     r0, [r4, #T_SWI]          @ (0.15) a SWI that can change the slot?
        bic     r0, r0, #0x20000          @ Then refresh the task's table now,
        movw    r1, #0x00EC               @ before the thread runs again (it
        movt    r1, #0x0004               @ was done only after the whole
        cmp     r0, r1                    @ callback, by when the thread
        cmpne   r0, #0x40                 @ could have used the new memory)
        cmpne   r0, #0x2A
        beq     22f
        cmp     r0, #0x66                 @ (0.45) OS_DynamicArea (PMP pages
        bne     21f                       @ mapped or unmapped): no worker may
        dsb     ish                       @ keep a stale translation (the OS's
        mov     r0, #0                    @ own maintenance may be core 0's only)
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        dsb     ish
        isb
        A15TLB
        b       21f
22:     dsb     ish                       @ (0.45, as for 0x66)
        mov     r0, #0
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        dsb     ish
        isb
        A15TLB
        ldr     r6, [r11, #MW_CAPTURES]
        bl      refresh_if_changed
        ldr     r0, [r11, #MW_CAPTURES]
        cmp     r0, r6
        ldrne   r0, [r11, #MW_SLOTSV]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_SLOTSV]
        b       21f
23:     mov     r6, #3                    @ (b124) (a core slow to answer: again)
24:     bl      l1_all
        bvc     25f
        subs    r6, r6, #1
        bne     24b
25:     mov     r0, #0
        dsb     ish
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb     ish
        isb
        ldr     r0, [r4, #T_CTX+64]
        bic     r0, r0, #0x10000000       @ V clear, registers kept
        str     r0, [r4, #T_CTX+64]
        b       21f
20:     ldr     r0, [r11, #MW_RFLT]
        add     r0, r0, #1
        str     r0, [r11, #MW_RFLT]
        ldr     r6, [r11, #MW_CAPTURES]
        bl      refresh_if_changed
        ldr     r0, [r11, #MW_CAPTURES]
        cmp     r0, r6
        ldrne   r0, [r11, #MW_RFLTN]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_RFLTN]
21:     ldr     r0, [r11, #MW_PRBANY]     @ (0.28)
        cmp     r0, #0
        mov     r0, #0
        str     r0, [r11, #MW_PRBANY]
        ldrne   r0, [r11, #MW_ANYOK]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_ANYOK]
        mov     r0, #0
        str     r0, [r11, #MW_SERVING]
        ldr     r0, [r11, #MW_SERVED]
        add     r0, r0, #1
        str     r0, [r11, #MW_SERVED]
        mov     r5, #1
        ldr     r10, [r11, #MW_SC]        @ back on the run queue (or reaped)
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r0, [r4, #T_FLAGS]
        tst     r0, #1
        beq     6f
        mov     r0, r4
        mov     r1, #4
        push    {r5}                      @ (0.35) sc_reap/sc_wake corrupt r4-r6:
        WCALL   IMG_REAP                  @ keep "served something"
        pop     {r5}
        b       7f
6:      mov     r0, #0
        str     r0, [r4, #T_STATE]
        mov     r0, r4
        WCALL   IMG_PUSH
7:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
        bl      overbudget                @ (level 8) over budget? Let core 0's
        blo     1b                        @ own code run until the next tick
8:      bl      defer                     @ (b119) even with nothing waiting now:
@ the thread just served asks again within microseconds, and after a SWI of
@ over 10 ms the window has passed, so its next was served at once and core 0's
@ own code never ran (256 KB reads on a worker: the desktop stopped).
9:      RDCNT    r0, r1       @ (level 8) charge this callback to
        ldr     r1, [r11, #MW_SRVST]      @ the window
        sub     r0, r0, r1
        ldr     r1, [r11, #MW_TOVH]
        add     r0, r0, r1
        ldr     r1, [r11, #MW_WINUSE]
        add     r1, r1, r0
        str     r1, [r11, #MW_WINUSE]
        cmp     r5, #0
        blne    refresh_if_changed
        pop     {r4-r10, pc}
        .ltorg

@ (b129, from Strada) A forwarded SWI failed: r0 = its error, r10 = the thread's
@ T_CTX, still with the registers it called with. A module (or the kernel) has
@ one error block, or a few, and core 0 can put another error there before the
@ thread has read this one. So it's copied, now, to a block of the thread's own,
@ and r0 changed to that. Left as they are: a block the program passed in
@ (OS_GenerateError and MessageTrans_ErrorLookup give it back), application
@ memory, one of the thread's own already, and an address that can't be read.
@ The thread's last four errors stay good, until it's freed. IRQs off for the
@ copy (at most 256 bytes). Keeps r1-r12 and the flags.
err_own:
        push    {r1-r9, lr}
        mrs     r9, apsr
        cmp     r0, #0x20000000
        blo     9f
        mov     r2, #0
1:      ldr     r3, [r10, r2, lsl #2]
        cmp     r3, r0
        beq     9f
        add     r2, r2, #1
        cmp     r2, #10
        blo     1b
        add     r4, r10, #T_EBUF-T_CTX
        sub     r3, r0, r4
        cmp     r3, #T_EN*T_ESIZE
        blo     9f
        ldr     r2, [r10, #T_ENEXT-T_CTX]
        add     r4, r4, r2, lsl #8        @ (T_ESIZE)
        mov     r1, #0                    @ bytes done
        mov     r5, r0
        mrs     r8, cpsr
        cpsid   i
        b       3f
2:      tst     r5, #0xFF                 @ a new page?
        bne     4f
        tst     r5, #0xF00
        bne     4f
3:      mcr     p15, 0, r5, c7, c8, 0     @ ATS1CPR
        isb
        mrc     p15, 0, r3, c7, c4, 0     @ PAR
        tst     r3, #1
        bne     5f
4:      ldrb    r3, [r5], #1
        strb    r3, [r4, r1]
        add     r1, r1, #1
        cmp     r1, #4                    @ the number, then the text
        bls     2b
        cmp     r3, #0
        beq     6f
        cmp     r1, #T_ESIZE-1
        blo     2b
5:      cmp     r1, #4                    @ not even the number there: as it was
        blo     7f
        mov     r3, #0
        strb    r3, [r4, r1]
6:      mov     r0, r4
        add     r2, r2, #1
        and     r2, r2, #T_EN-1
        str     r2, [r10, #T_ENEXT-T_CTX]
7:      msr     cpsr_c, r8
9:      msr     apsr_nzcvq, r9
        pop     {r1-r9, pc}

@ (level 8) Flags HS if this window's serving (so far, plus this callback's
@ time) has reached SERVE_PCT % of 10 ms (freq / (10000 / PCT) ticks).
@ Corrupts r0-r3.
overbudget:
        ldr     r0, [r11, #MW_SRVFREE]    @ (b77) no limit (LO)
        cmp     r0, #0
        cmpne   r0, #2
        bxne    lr
        RDCNT    r0, r1
        ldr     r1, [r11, #MW_SRVST]
        sub     r0, r0, r1
        ldr     r1, [r11, #MW_WINUSE]
        add     r0, r0, r1
        ldr     r1, [r11, #MW_TBUD]
        cmp     r0, r1
        bx      lr

@ (0.16) r0 counter ticks -> r0 µs. Keeps r1-r12.
ticks_us:
        push    {r1, r2}
        T2US    r0, r0, r1, r11
        cmp     r1, #0                    @ (b65) flags as before b61: Z, N, V
        pop     {r1, r2}                  @ clear, C set (a caller after a
        bx      lr                        @ failed X SWI relied on V clear)

@ (0.40) Add a served SWI to the table: r0 its core-0 µs, MW_LASTW its
@ wait, r4 the thread. 32 entries, found by SWI number (X bit ignored); a
@ full table adds to MW_STABO. Keeps all.
swirec: push    {r0-r6, lr}
        mov     r5, r0
        ldr     r6, [r11, #MW_LASTW]
        ldr     r0, [r4, #T_SWI]
        bic     r0, r0, #0x20000
        add     r1, r11, #MW_STAB
        mov     r2, #32
1:      ldr     r3, [r1, #4]
        cmp     r3, #0
        beq     3f
        ldr     r3, [r1]
        cmp     r3, r0
        beq     4f
        add     r1, r1, #16
        subs    r2, r2, #1
        bne     1b
        add     r1, r11, #MW_STABO
        b       4f
3:      str     r0, [r1]
4:      ldr     r3, [r1, #4]
        add     r3, r3, #1
        str     r3, [r1, #4]
        ldr     r3, [r1, #8]
        add     r3, r3, r6
        str     r3, [r1, #8]
        ldr     r3, [r1, #12]
        add     r3, r3, r5
        str     r3, [r1, #12]
        add     r2, r11, #MW_STAB         @ (0.46b) this SWI's longest wait,
        subs    r2, r1, r2                @ and who called it (not for the
        bmi     9f                        @ table-full line)
        lsr     r2, r2, #4
        add     r2, r2, r2, lsl #1        @ x3 words
        add     r2, r11, r2, lsl #2
        add     r2, r2, #MW_SLONG
        ldr     r3, [r2]
        cmp     r6, r3
        bls     9f
        str     r6, [r2]
        ldr     r3, [r4, #T_CTX+60]
        str     r3, [r2, #4]
        ldr     r3, [r4, #T_CTX+56]
        str     r3, [r2, #8]
9:      pop     {r0-r6, pc}

@ (0.40) *MWCInfo: the SWI table, largest wait + core-0 time first (12 at
@ most), with names. Keeps r4-r12.
info_swis:
        push    {r4-r9, lr}
        PS      "  SWIs sent to core 0, most costly first (since load or *MWCInfo reset):"
        bl      pnl
        mov     r9, #0                    @ entries printed (bit mask)
        mov     r8, #12
1:      add     r4, r11, #MW_STAB
        mov     r5, #0                    @ index
        mov     r6, #0                    @ best total
        mvn     r7, #0                    @ best index
2:      ldr     r0, [r4, #4]
        cmp     r0, #0
        beq     3f
        mov     r1, #1
        tst     r9, r1, lsl r5
        bne     3f
        ldr     r0, [r4, #8]
        ldr     r1, [r4, #12]
        add     r0, r0, r1
        cmp     r0, r6
        movhs   r6, r0
        movhs   r7, r5
3:      add     r4, r4, #16
        add     r5, r5, #1
        cmp     r5, #32
        blo     2b
        cmn     r7, #1
        beq     8f
        mov     r1, #1
        orr     r9, r9, r1, lsl r7
        add     r4, r11, #MW_STAB
        add     r4, r4, r7, lsl #4
        PS      "    &"
        ldr     r0, [r4]
        bl      phex
        PS      " "
        ldr     r0, [r4]
        add     r1, r11, #MW_BUF
        mov     r2, #64
        swi     XOS_SWINumberToString
        addvc   r0, r11, #MW_BUF
        swivc   XOS_Write0
        CLRV
        PS      ": "
        ldr     r0, [r4, #4]
        bl      pdec
        PS      " calls, waited "
        ldr     r0, [r4, #8]
        bl      pdec
        PS      " us, core 0 ran them "
        ldr     r0, [r4, #12]
        bl      pdec
        PS      " us; longest "           @ (0.46b)
        add     r4, r7, r7, lsl #1
        add     r4, r11, r4, lsl #2
        add     r4, r4, #MW_SLONG
        ldr     r0, [r4]
        bl      pdec
        PS      " us, from pc &"
        ldr     r0, [r4, #4]
        bl      phex
        PS      " lr &"
        ldr     r0, [r4, #8]
        bl      phex
        bl      pnl
        subs    r8, r8, #1
        bne     1b
8:      add     r4, r11, #MW_STABO
        ldr     r0, [r4, #4]
        cmp     r0, #0
        beq     9f
        PS      "    (table full) others: "
        bl      pdec
        PS      " calls, waited "
        ldr     r0, [r4, #8]
        bl      pdec
        PS      " us, core 0 ran them "
        ldr     r0, [r4, #12]
        bl      pdec
        PS      " us"
        bl      pnl
9:      pop     {r4-r9, pc}

@ (0.16) Record a forwarded SWI's wait: r0 µs, r4 the thread. Keeps all.
latrec: push    {r0, r1, lr}
        str     r0, [r11, #MW_LASTW]      @ (0.40) for swirec
        ldr     r1, [r11, #MW_LATN]
        add     r1, r1, #1
        str     r1, [r11, #MW_LATN]
        ldr     r1, [r11, #MW_LATSUM]
        add     r1, r1, r0
        str     r1, [r11, #MW_LATSUM]
        ldr     r1, [r11, #MW_LATMAX]
        cmp     r0, r1
        strhi   r0, [r11, #MW_LATMAX]
        ldrhi   r1, [r4, #T_SWI]
        strhi   r1, [r11, #MW_LATMAXN]
        ldrhi   r1, [r4, #T_CTX+60]       @ (0.46a) who called it
        strhi   r1, [r11, #MW_LATMAXPC]
        ldrhi   r1, [r4, #T_CTX+56]
        strhi   r1, [r11, #MW_LATMAXLR]
        cmp     r0, #10
        ldrlo   r1, [r11, #MW_LATB0]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB0]
        blo     9f
        cmp     r0, #100
        ldrlo   r1, [r11, #MW_LATB1]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB1]
        blo     9f
        cmp     r0, #1000
        ldrlo   r1, [r11, #MW_LATB2]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB2]
        blo     9f
        movw    r1, #10000
        cmp     r0, r1
        ldrlo   r1, [r11, #MW_LATB3]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB3]
        blo     9f
        ldr     r1, [r11, #MW_LATB4]
        add     r1, r1, #1
        str     r1, [r11, #MW_LATB4]
9:      pop     {r0, r1, pc}
