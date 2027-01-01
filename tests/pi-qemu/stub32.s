// Copyright (c) 2026-2027 Andrew Youll. MIT licence.
// What a Pi 3's firmware does before RISC OS: every core from AArch64 EL3 into AArch32 Hyp mode.
// Core 0 goes to the kernel at &8000, the others wait for an address in their mailbox 3.
        .text
_start: mrs     x0, CurrentEL
        cmp     x0, #12
        b.ne    bad
        ldr     x0, =19200000
        msr     cntfrq_el0, x0
        mov     x0, #0x31                 // NS, RES1; RW = 0: EL2 is AArch32
        orr     x0, x0, #(1 << 8)         // HCE
        orr     x0, x0, #(1 << 7)         // SMD: no SMC
        msr     scr_el3, x0
        msr     cptr_el3, xzr
        mov     x0, #0x73                 // CPUACTLR, CPUECTLR, L2 registers from lower levels
        msr     actlr_el3, x0
        msr     actlr_el2, x0
        mrs     x0, s3_1_c15_c2_1         // CPUECTLR.SMPEN
        orr     x0, x0, #0x40
        msr     s3_1_c15_c2_1, x0
        ldr     x0, =0x30c50830           // SCTLR (Hyp): MMU and caches off
        msr     sctlr_el2, x0
        msr     hcr_el2, xzr
        mov     x0, #0x3ff
        msr     cptr_el2, xzr
        msr     cntvoff_el2, xzr
        mov     x0, #0x1da                // AArch32 Hyp, A I F masked
        msr     spsr_el3, x0
        mrs     x3, mpidr_el1
        and     x3, x3, #3
        mov     w0, #0
        mov     w1, #0xc44
        mov     w2, #0x100
        mov     x4, #0x8000
        cbz     x3, 1f
        adr     x4, park
1:      msr     elr_el3, x4
        isb
        eret
bad:    wfe
        b       bad
        .ltorg
        .balign 16
// AArch32: mrc p15,0,r0,c0,c0,5; and r0,#3; r5 = &400000CC + 16 r0
park:   .word   0xee100fb0, 0xe2000003, 0xe59f5014, 0xe0855200
        .word   0xe5954000                // 1: ldr r4, [r5]
        .word   0xe3540000                // cmp r4, #0
        .word   0x0afffffc                // beq 1b
        .word   0xe5854000, 0xe12fff14    // str r4, [r5] (clears it); bx r4
        .word   0x400000CC
