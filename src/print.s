@ MWC, print.s: core 0: printing, and finding a task or thread.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ Shared helpers (core 0)

@ (0.16b) Print " in <module> +&offset" for address r0, or " (no module)".
@ Keeps every register.
pmod:   push    {r0-r7, lr}
        mov     r6, r0
        mov     r1, #0
        mov     r2, #0
1:      mov     r0, #12
        swi     XOS_Module
        bvs     8f
        ldr     r4, [r3, #-4]
        sub     r5, r6, r3
        cmp     r5, r4
        bhs     1b
        PS      " in "
        ldr     r0, [r3, #16]
        add     r0, r3, r0
        swi     XOS_Write0
        PS      " +&"
        mov     r0, r5
        bl      phex
        pop     {r0-r7, pc}
8:      PS      " (no module)"
        CLRV
        pop     {r0-r7, pc}

@ Print the string after the call. Keeps every register.
pinl:   push    {r0-r3}
        mov     r0, lr
        swi     XOS_Write0
        add     r0, r0, #3
        bic     r0, r0, #3
        mov     lr, r0
        pop     {r0-r3}
        bx      lr
phex:   push    {r0-r3, lr}
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertHex8
        swi     XOS_Write0
        pop     {r0-r3, pc}
pdec:   push    {r0-r3, lr}
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertCardinal4
        swi     XOS_Write0
        pop     {r0-r3, pc}
pnl:    push    {r0-r3, lr}
        swi     XOS_NewLine
        pop     {r0-r3, pc}

@ The task paged in now: the physical page at &8000, or 0. Corrupts r1.
cur_id: ldr     r1, [r11, #MW_L2PT]
        ldr     r0, [r1, #32]
        tst     r0, #3
        moveq   r0, #0
        lsrne   r0, r0, #12
        lslne   r0, r0, #12
        bx      lr

@ (b85) As cur_id, but if &8000 isn't mapped, map it first. With lazy task
@ swapping (on since b84) the OS maps a task's pages only when touched, so
@ after a task switch this entry is usually empty for a C program: b84 took
@ that as "no task" and stopped serving its threads' SWIs while its main
@ thread waited for them in MWC_Core0Wait (Reel locked the desktop). Only
@ for SWIs a program makes and MWC's callbacks, never service calls: there
@ the slot may be being replaced or freed, and a page mapped then outlives
@ it (the first try did that at Service_NewApplication; a Pi crashed).
cur_idt:
        ldr     r1, [r11, #MW_L2PT]
        ldr     r0, [r1, #32]
        tst     r0, #3
        bne     1f
        push    {r1-r3, lr}
        mvn     r0, #0
        swi     XOS_ReadDynamicArea       @ r1 = the slot's size above &8000
        movvs   r1, #0
        cmp     r1, #0
        movne   r0, #0x8000
        ldrbne  r0, [r0]                  @ (a lazy fix-up, as the kernel's own)
        ldr     r0, [r11, #MW_NOMAP]
        add     r0, r0, #1
        str     r0, [r11, #MW_NOMAP]
        pop     {r1-r3, lr}
        ldr     r0, [r1, #32]
        tst     r0, #3
        moveq   r0, #0
        bxeq    lr
1:      lsr     r0, r0, #12
        lsl     r0, r0, #12
        bx      lr

@ r0 = id -> r0 = task record or 0. Corrupts r1.
find_task:
        ldr     r1, [r11, #MW_TASKS]
1:      cmp     r1, #0
        beq     2f
        push    {r2}
        ldr     r2, [r1, #TK_ID]
        cmp     r2, r0
        pop     {r2}
        beq     2f
        ldr     r1, [r1, #TK_NEXT]
        b       1b
2:      mov     r0, r1
        bx      lr

@ r0 = handle -> r0 = TCB or 0. Corrupts r1.
find_tcb:
        ldr     r1, [r11, #MW_THREADS]
1:      cmp     r1, #0
        beq     2f
        cmp     r1, r0
        beq     2f
        ldr     r1, [r1, #T_LINK]
        b       1b
2:      mov     r0, r1
        bx      lr

@ The end of the current application space -> r0.
app_limit:
        push    {r1-r3, lr}
        swi     XOS_GetEnv
        mov     r3, r1
        mvn     r0, #0
        swi     XOS_ReadDynamicArea
        bvs     1f
        add     r0, r0, r1
        cmp     r0, r3
        movhi   r3, r0
1:      mov     r0, r3
        CLRV
        pop     {r1-r3, pc}
