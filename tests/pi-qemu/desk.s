@ Copyright (c) 2026-2027 Andrew Youll. MIT licence.
@ A stand-in for the Desktop module, for tests in QEMU: files at &3E000000 to a RAM disc, then *Obey Go
        .syntax unified
        .arch armv7-a
        .text
b:      .word   start-b, 0, 0, 0, title-b, help-b, cmds-b, 0, 0, 0, 0, 0, flags-b
flags:  .word   1
title:  .asciz  "Desktop"
help:   .asciz  "Desktop\t0.01 (01 Jan 2027) test starter"
        .align
cmds:   .asciz  "Desktop"
        .align
        .word   desk-b, 0x00FF0000, 0, 0
        .word   0
desk:   push    {lr}
        mov     r0, #2
        adr     r1, title
        adr     r2, title
        swi     0x2001E
        pop     {pc}
start:  ldr     sp, =0x100000
        swi     0x13                      @ OS_IntOn
        mov     r0, #13                   @ the PL011
        ldr     r1, =0x3F201000
        mov     r2, #4096
        swi     0x20068
        mov     r2, r3                    @ (r12 for the handler)
        mov     r0, #3
        adr     r1, wrch
        swi     0x2001F                   @ OS_Claim WrchV
        adr     r0, hello
        swi     0x20002
        mov     r0, #5                    @ the RAM disc
        mov     r1, #0xC00000
        swi     0x2002A                   @ OS_ChangeDynamicArea
        bvs     err
        mov     r0, #13
        mov     r1, #0x3E000000
        mov     r2, #0x1000000
        swi     0x20068
        bvs     err
        mov     r7, r3                    @ entries: name (32), type, offset, size
        mov     r8, r3
        swi     0x16                      @ OS_EnterOS: I/O memory isn't for user mode
1:      ldrb    r0, [r8]
        cmp     r0, #0
        beq     2f
        ldr     r4, [r8, #36]
        ldr     r6, [r8, #40]
        ldr     r2, =0x200000             @ (from I/O memory: words, to RAM first)
        add     r4, r4, r7
        mov     r5, #0
3:      ldr     r0, [r4, r5]
        str     r0, [r2, r5]
        add     r5, r5, #4
        cmp     r5, r6
        blo     3b
        ldr     r0, =0x1FFF00             @ the name
        mov     r5, #0
4:      ldr     r1, [r8, r5]
        str     r1, [r0, r5]
        add     r5, r5, #4
        cmp     r5, #32
        blo     4b
        mov     r1, r0
        ldr     r2, [r8, #32]
        ldr     r4, =0x200000
        add     r5, r4, r6
        mov     r0, #10
        swi     0x20008
        bvs     err
        add     r8, r8, #44
        b       1b
2:      msr     cpsr_c, #0x10
        mov     r0, #6                    @ most of the memory to the free pool
        ldr     r1, =0x1B800000
        swi     0x2002A
        bvs     err
        adr     r0, go
        swi     0x20005
        bvs     err
        adr     r0, bye
        swi     0x20002
5:      b       5b
err:    add     r0, r0, #4
        swi     0x20002
        adr     r0, bye2
        swi     0x20002
6:      b       6b
wrch:   str     r0, [r12]
        mov     pc, lr
hello:  .asciz  "P3: starter running\r\n"
bye:    .asciz  "\r\nP3: done\r\n"
bye2:   .asciz  " P3: FAILED\r\n"
go:     .asciz  "Obey RAM::RamDisc0.$.Go"
        .align
        .ltorg
