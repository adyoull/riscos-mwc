@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
        .syntax unified
        .arch armv7-a
        .fpu neon
        .arm
        .equ PLAT_A9, 1
        .equ MW_RUS, 0
        .equ MW_TPUS, 0
        .equ D1_ACTLR, 0
@ ---- (b61) the platform layer. Each keeps every register but its outputs,
@ and the flags. The A9 forms call routines in the worker image (a9_*), which
@ both core 0 and the workers run (pc-relative, so in either copy).
        .macro  RDCNT lo, hi              @ the 64-bit counter
        .ifdef  PLAT_A9
        sub     sp, sp, #8
        push    {r0-r3, r12, lr}
        bl      a9_rdcnt
        str     r0, [sp, #24]
        str     r1, [sp, #28]
        pop     {r0-r3, r12, lr}
        ldr     \lo, [sp], #4
        ldr     \hi, [sp], #4
        .else
        mrrc    p15, 1, \lo, \hi, c14
        .endif
        .endm
        .macro  DIVU rd, rn, rm           @ rd = rn / rm (0 if rm is 0)
        .ifdef  PLAT_A9
        sub     sp, sp, #4
        push    {r0-r3, r12, lr}
        str     \rm, [sp, #-4]!
        str     \rn, [sp, #-4]!
        ldr     r0, [sp], #4
        ldr     r1, [sp], #4
        bl      a9_udiv
        str     r0, [sp, #24]
        pop     {r0-r3, r12, lr}
        ldr     \rd, [sp], #4
        .else
        udiv    \rd, \rn, \rm
        .endif
        .endm
        .macro  DIVUNE rd, rn, rm
        .ifdef  PLAT_A9
        beq     .Lud\@
        DIVU    \rd, \rn, \rm
.Lud\@:
        .else
        udivne  \rd, \rn, \rm
        .endif
        .endm
        .macro  T2US rd, rs, rt, mw       @ rd = rs counter ticks in µs (rt corrupted)
        .ifdef  PLAT_A9
        ldr     \rt, [\mw, #MW_RUS]       @ 2^32 / (ticks a µs): a multiply,
        umull   \rt, \rd, \rs, \rt          @ not a software divide
        .else
        ldr     \rt, [\mw, #MW_TPUS]
        udiv    \rd, \rs, \rt
        .endif
        .endm
        .macro  TMRCTL r                  @ this core's slice timer: r = 1 on, 0 off
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptctl
        pop     {r0-r3, r12, lr}
        .else
        mcr     p15, 0, \r, c14, c2, 1
        .endif
        .endm
        .macro  TMRVAL r                  @ ... r ticks from now
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptval
        pop     {r0-r3, r12, lr}
        .else
        mcr     p15, 0, \r, c14, c2, 0
        .endif
        .endm
        .macro  SPIRQ rd                  @ rd = the IRQ mode's sp
        .ifdef  PLAT_A9
        sub     sp, sp, #4
        push    {r0, r1}
        mrs     r0, cpsr
        orr     r1, r0, #0xC0             @ (I and F masked while in IRQ mode)
        bic     r1, r1, #0x1F
        orr     r1, r1, #0x12
        msr     cpsr_c, r1
        mov     r1, sp
        msr     cpsr_c, r0
        str     r1, [sp, #8]
        pop     {r0, r1}
        ldr     \rd, [sp], #4
        .else
        mrs     \rd, sp_irq
        .endif
        .endm

        .equ BUILD,      61                @ test build number (worker image)
        .equ VERSION,    47               @ 0.47 (keep str_vval in step)
        .equ SWIBASE,    0x5E700          @ NOT ALLOCATED: placeholder chunk
        .equ ERRBASE,    0x81A500         @ NOT ALLOCATED: placeholder errors
        .equ MAXLIVE,    255              @ (0.33; 63 before) live threads in all, all tasks


        .text
        .global _start
_start: ldr sp, =0x10800000
        cps #0x12
        ldr sp, =0x10700000
        cps #0x13
        ldr r0, =0x00A00200
        ldr r1, =a9_gtva
        str r0, [r1]
        mov r1, #1
        str r1, [r0, #8]
        mov r11, #0            @ failure count
        ldr r0, =268435456
        ldr r1, =268439825
        ldr r2, =268444194
        ldr r3, =268448563
        ldr r4, =268452932
        ldr r5, =268457301
        ldr r12, =268461670
        ldr lr, =268466039
        ldr r4, =100
        ldr r3, =7
        msr cpsr_f, #0xA0000000
        DIVU r0, r4, r3
        b .Lpk0
        .ltorg
.Lpk0:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100000
        push {r11}
        ldr r11, =14
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =0
        push {r11}
        ldr r11, =268439825
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =0
        push {r11}
        ldr r11, =268444194
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =0
        push {r11}
        ldr r11, =268457301
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =0
        push {r11}
        ldr r11, =268461670
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =0
        push {r11}
        ldr r11, =268466039
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =0
        ldr r0, =268435457
        ldr r1, =268439826
        ldr r2, =268444195
        ldr r3, =268448564
        ldr r4, =268452933
        ldr r5, =268457302
        ldr r12, =268461671
        ldr lr, =268466040
        ldr r12, =54000000
        ldr r2, =1000
        msr cpsr_f, #0xA0000000
        DIVU lr, r12, r2
        b .Lpk1
        .ltorg
.Lpk1:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100001
        push {r11}
        ldr r11, =54000
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =1
        push {r11}
        ldr r11, =268435457
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =1
        push {r11}
        ldr r11, =268439826
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =1
        push {r11}
        ldr r11, =268448564
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =1
        push {r11}
        ldr r11, =268452933
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =1
        push {r11}
        ldr r11, =268457302
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =1
        ldr r0, =268435458
        ldr r1, =268439827
        ldr r2, =268444196
        ldr r3, =268448565
        ldr r4, =268452934
        ldr r5, =268457303
        ldr r12, =268461672
        ldr lr, =268466041
        ldr r4, =4294967295
        ldr r5, =54
        msr cpsr_f, #0xA0000000
        DIVU r3, r4, r5
        b .Lpk2
        .ltorg
.Lpk2:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100002
        push {r11}
        ldr r11, =79536431
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =2
        push {r11}
        ldr r11, =268435458
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =2
        push {r11}
        ldr r11, =268439827
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =2
        push {r11}
        ldr r11, =268444196
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =2
        push {r11}
        ldr r11, =268461672
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =2
        push {r11}
        ldr r11, =268466041
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =2
        ldr r0, =268435459
        ldr r1, =268439828
        ldr r2, =268444197
        ldr r3, =268448566
        ldr r4, =268452935
        ldr r5, =268457304
        ldr r12, =268461673
        ldr lr, =268466042
        ldr r3, =396000000
        ldr r2, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r0, r3, r2
        b .Lpk3
        .ltorg
.Lpk3:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100003
        push {r11}
        ldr r11, =396
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =3
        push {r11}
        ldr r11, =268439828
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =3
        push {r11}
        ldr r11, =268452935
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =3
        push {r11}
        ldr r11, =268457304
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =3
        push {r11}
        ldr r11, =268461673
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =3
        push {r11}
        ldr r11, =268466042
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =3
        ldr r0, =268435460
        ldr r1, =268439829
        ldr r2, =268444198
        ldr r3, =268448567
        ldr r4, =268452936
        ldr r5, =268457305
        ldr r12, =268461674
        ldr lr, =268466043
        ldr r2, =5
        ldr r0, =0
        msr cpsr_f, #0xA0000000
        DIVU r12, r2, r0
        b .Lpk4
        .ltorg
.Lpk4:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100004
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =4
        push {r11}
        ldr r11, =268439829
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =4
        push {r11}
        ldr r11, =268448567
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =4
        push {r11}
        ldr r11, =268452936
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =4
        push {r11}
        ldr r11, =268457305
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =4
        push {r11}
        ldr r11, =268466043
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =4
        ldr r0, =268435461
        ldr r1, =268439830
        ldr r2, =268444199
        ldr r3, =268448568
        ldr r4, =268452937
        ldr r5, =268457306
        ldr r12, =268461675
        ldr lr, =268466044
        ldr r4, =2147483648
        ldr r12, =3
        msr cpsr_f, #0xA0000000
        DIVU r1, r4, r12
        b .Lpk5
        .ltorg
.Lpk5:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100005
        push {r11}
        ldr r11, =715827882
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =5
        push {r11}
        ldr r11, =268435461
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =5
        push {r11}
        ldr r11, =268444199
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =5
        push {r11}
        ldr r11, =268448568
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =5
        push {r11}
        ldr r11, =268457306
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =5
        push {r11}
        ldr r11, =268466044
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =5
        ldr r0, =268435462
        ldr r1, =268439831
        ldr r2, =268444200
        ldr r3, =268448569
        ldr r4, =268452938
        ldr r5, =268457307
        ldr r12, =268461676
        ldr lr, =268466045
        ldr lr, =7
        ldr r5, =9
        msr cpsr_f, #0xA0000000
        DIVU r5, lr, r5
        b .Lpk6
        .ltorg
.Lpk6:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100006
        push {r11}
        ldr r11, =0
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        push {r11}
        ldr r11, =268435462
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        push {r11}
        ldr r11, =268439831
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        push {r11}
        ldr r11, =268444200
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        push {r11}
        ldr r11, =268448569
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        push {r11}
        ldr r11, =268452938
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        push {r11}
        ldr r11, =268461676
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =6
        ldr r0, =268435463
        ldr r1, =268439832
        ldr r2, =268444201
        ldr r3, =268448570
        ldr r4, =268452939
        ldr r5, =268457308
        ldr r12, =268461677
        ldr lr, =268466046
        ldr r0, =4294967295
        ldr r4, =1
        msr cpsr_f, #0xA0000000
        DIVU r0, r0, r4
        b .Lpk7
        .ltorg
.Lpk7:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100007
        push {r11}
        ldr r11, =4294967295
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        push {r11}
        ldr r11, =268439832
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        push {r11}
        ldr r11, =268444201
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        push {r11}
        ldr r11, =268448570
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        push {r11}
        ldr r11, =268457308
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        push {r11}
        ldr r11, =268461677
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        push {r11}
        ldr r11, =268466046
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =7
        ldr r0, =268435464
        ldr r1, =268439833
        ldr r2, =268444202
        ldr r3, =268448571
        ldr r4, =268452940
        ldr r5, =268457309
        ldr r12, =268461678
        ldr lr, =268466047
        ldr r5, =4294967295
        ldr r2, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r4, r5, r2
        b .Lpk8
        .ltorg
.Lpk8:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100008
        push {r11}
        ldr r11, =1
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =8
        push {r11}
        ldr r11, =268435464
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =8
        push {r11}
        ldr r11, =268439833
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =8
        push {r11}
        ldr r11, =268448571
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =8
        push {r11}
        ldr r11, =268461678
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =8
        push {r11}
        ldr r11, =268466047
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =8
        ldr r0, =268435465
        ldr r1, =268439834
        ldr r2, =268444203
        ldr r3, =268448572
        ldr r4, =268452941
        ldr r5, =268457310
        ldr r12, =268461679
        ldr lr, =268466048
        ldr r0, =123456789
        ldr lr, =65536
        msr cpsr_f, #0xA0000000
        DIVU r12, r0, lr
        b .Lpk9
        .ltorg
.Lpk9:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100009
        push {r11}
        ldr r11, =1883
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =9
        push {r11}
        ldr r11, =268439834
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =9
        push {r11}
        ldr r11, =268444203
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =9
        push {r11}
        ldr r11, =268448572
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =9
        push {r11}
        ldr r11, =268452941
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =9
        push {r11}
        ldr r11, =268457310
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =9
        ldr r0, =268435466
        ldr r1, =268439835
        ldr r2, =268444204
        ldr r3, =268448573
        ldr r4, =268452942
        ldr r5, =268457311
        ldr r12, =268461680
        ldr lr, =268466049
        ldr r3, =100
        ldr r12, =7
        msr cpsr_f, #0xA0000000
        DIVU r5, r3, r12
        b .Lpk10
        .ltorg
.Lpk10:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100010
        push {r11}
        ldr r11, =14
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =10
        push {r11}
        ldr r11, =268435466
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =10
        push {r11}
        ldr r11, =268439835
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =10
        push {r11}
        ldr r11, =268444204
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =10
        push {r11}
        ldr r11, =268452942
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =10
        push {r11}
        ldr r11, =268466049
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =10
        ldr r0, =268435467
        ldr r1, =268439836
        ldr r2, =268444205
        ldr r3, =268448574
        ldr r4, =268452943
        ldr r5, =268457312
        ldr r12, =268461681
        ldr lr, =268466050
        ldr r5, =54000000
        ldr r12, =1000
        msr cpsr_f, #0xA0000000
        DIVU r3, r5, r12
        b .Lpk11
        .ltorg
.Lpk11:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100011
        push {r11}
        ldr r11, =54000
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =11
        push {r11}
        ldr r11, =268435467
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =11
        push {r11}
        ldr r11, =268439836
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =11
        push {r11}
        ldr r11, =268444205
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =11
        push {r11}
        ldr r11, =268452943
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =11
        push {r11}
        ldr r11, =268466050
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =11
        ldr r0, =268435468
        ldr r1, =268439837
        ldr r2, =268444206
        ldr r3, =268448575
        ldr r4, =268452944
        ldr r5, =268457313
        ldr r12, =268461682
        ldr lr, =268466051
        ldr r1, =4294967295
        ldr r5, =54
        msr cpsr_f, #0xA0000000
        DIVU r12, r1, r5
        b .Lpk12
        .ltorg
.Lpk12:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100012
        push {r11}
        ldr r11, =79536431
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =12
        push {r11}
        ldr r11, =268435468
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =12
        push {r11}
        ldr r11, =268444206
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =12
        push {r11}
        ldr r11, =268448575
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =12
        push {r11}
        ldr r11, =268452944
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =12
        push {r11}
        ldr r11, =268466051
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =12
        ldr r0, =268435469
        ldr r1, =268439838
        ldr r2, =268444207
        ldr r3, =268448576
        ldr r4, =268452945
        ldr r5, =268457314
        ldr r12, =268461683
        ldr lr, =268466052
        ldr r3, =396000000
        ldr r0, =1000000
        msr cpsr_f, #0xA0000000
        DIVU lr, r3, r0
        b .Lpk13
        .ltorg
.Lpk13:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100013
        push {r11}
        ldr r11, =396
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =13
        push {r11}
        ldr r11, =268439838
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =13
        push {r11}
        ldr r11, =268444207
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =13
        push {r11}
        ldr r11, =268452945
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =13
        push {r11}
        ldr r11, =268457314
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =13
        push {r11}
        ldr r11, =268461683
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =13
        ldr r0, =268435470
        ldr r1, =268439839
        ldr r2, =268444208
        ldr r3, =268448577
        ldr r4, =268452946
        ldr r5, =268457315
        ldr r12, =268461684
        ldr lr, =268466053
        ldr r5, =5
        ldr lr, =0
        msr cpsr_f, #0xA0000000
        DIVU r12, r5, lr
        b .Lpk14
        .ltorg
.Lpk14:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100014
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =14
        push {r11}
        ldr r11, =268435470
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =14
        push {r11}
        ldr r11, =268439839
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =14
        push {r11}
        ldr r11, =268444208
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =14
        push {r11}
        ldr r11, =268448577
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =14
        push {r11}
        ldr r11, =268452946
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =14
        ldr r0, =268435471
        ldr r1, =268439840
        ldr r2, =268444209
        ldr r3, =268448578
        ldr r4, =268452947
        ldr r5, =268457316
        ldr r12, =268461685
        ldr lr, =268466054
        ldr r4, =2147483648
        ldr lr, =3
        msr cpsr_f, #0xA0000000
        DIVU r3, r4, lr
        b .Lpk15
        .ltorg
.Lpk15:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100015
        push {r11}
        ldr r11, =715827882
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =15
        push {r11}
        ldr r11, =268435471
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =15
        push {r11}
        ldr r11, =268439840
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =15
        push {r11}
        ldr r11, =268444209
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =15
        push {r11}
        ldr r11, =268457316
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =15
        push {r11}
        ldr r11, =268461685
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =15
        ldr r0, =268435472
        ldr r1, =268439841
        ldr r2, =268444210
        ldr r3, =268448579
        ldr r4, =268452948
        ldr r5, =268457317
        ldr r12, =268461686
        ldr lr, =268466055
        ldr r1, =7
        ldr lr, =9
        msr cpsr_f, #0xA0000000
        DIVU r12, r1, lr
        b .Lpk16
        .ltorg
.Lpk16:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100016
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =16
        push {r11}
        ldr r11, =268435472
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =16
        push {r11}
        ldr r11, =268444210
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =16
        push {r11}
        ldr r11, =268448579
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =16
        push {r11}
        ldr r11, =268452948
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =16
        push {r11}
        ldr r11, =268457317
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =16
        ldr r0, =268435473
        ldr r1, =268439842
        ldr r2, =268444211
        ldr r3, =268448580
        ldr r4, =268452949
        ldr r5, =268457318
        ldr r12, =268461687
        ldr lr, =268466056
        ldr r12, =4294967295
        ldr r3, =1
        msr cpsr_f, #0xA0000000
        DIVU r4, r12, r3
        b .Lpk17
        .ltorg
.Lpk17:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100017
        push {r11}
        ldr r11, =4294967295
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =17
        push {r11}
        ldr r11, =268435473
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =17
        push {r11}
        ldr r11, =268439842
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =17
        push {r11}
        ldr r11, =268444211
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =17
        push {r11}
        ldr r11, =268457318
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =17
        push {r11}
        ldr r11, =268466056
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =17
        ldr r0, =268435474
        ldr r1, =268439843
        ldr r2, =268444212
        ldr r3, =268448581
        ldr r4, =268452950
        ldr r5, =268457319
        ldr r12, =268461688
        ldr lr, =268466057
        ldr r1, =4294967295
        ldr r5, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r1, r1, r5
        b .Lpk18
        .ltorg
.Lpk18:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100018
        push {r11}
        ldr r11, =1
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        push {r11}
        ldr r11, =268435474
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        push {r11}
        ldr r11, =268444212
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        push {r11}
        ldr r11, =268448581
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        push {r11}
        ldr r11, =268452950
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        push {r11}
        ldr r11, =268461688
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        push {r11}
        ldr r11, =268466057
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =18
        ldr r0, =268435475
        ldr r1, =268439844
        ldr r2, =268444213
        ldr r3, =268448582
        ldr r4, =268452951
        ldr r5, =268457320
        ldr r12, =268461689
        ldr lr, =268466058
        ldr r12, =123456789
        ldr r5, =65536
        msr cpsr_f, #0xA0000000
        DIVU r3, r12, r5
        b .Lpk19
        .ltorg
.Lpk19:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100019
        push {r11}
        ldr r11, =1883
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =19
        push {r11}
        ldr r11, =268435475
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =19
        push {r11}
        ldr r11, =268439844
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =19
        push {r11}
        ldr r11, =268444213
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =19
        push {r11}
        ldr r11, =268452951
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =19
        push {r11}
        ldr r11, =268466058
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =19
        ldr r0, =268435476
        ldr r1, =268439845
        ldr r2, =268444214
        ldr r3, =268448583
        ldr r4, =268452952
        ldr r5, =268457321
        ldr r12, =268461690
        ldr lr, =268466059
        ldr r12, =100
        ldr r3, =7
        msr cpsr_f, #0xA0000000
        DIVU r12, r12, r3
        b .Lpk20
        .ltorg
.Lpk20:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100020
        push {r11}
        ldr r11, =14
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        push {r11}
        ldr r11, =268435476
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        push {r11}
        ldr r11, =268439845
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        push {r11}
        ldr r11, =268444214
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        push {r11}
        ldr r11, =268452952
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        push {r11}
        ldr r11, =268457321
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        push {r11}
        ldr r11, =268466059
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =20
        ldr r0, =268435477
        ldr r1, =268439846
        ldr r2, =268444215
        ldr r3, =268448584
        ldr r4, =268452953
        ldr r5, =268457322
        ldr r12, =268461691
        ldr lr, =268466060
        ldr r2, =54000000
        ldr r3, =1000
        msr cpsr_f, #0xA0000000
        DIVU lr, r2, r3
        b .Lpk21
        .ltorg
.Lpk21:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100021
        push {r11}
        ldr r11, =54000
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =21
        push {r11}
        ldr r11, =268435477
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =21
        push {r11}
        ldr r11, =268439846
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =21
        push {r11}
        ldr r11, =268452953
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =21
        push {r11}
        ldr r11, =268457322
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =21
        push {r11}
        ldr r11, =268461691
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =21
        ldr r0, =268435478
        ldr r1, =268439847
        ldr r2, =268444216
        ldr r3, =268448585
        ldr r4, =268452954
        ldr r5, =268457323
        ldr r12, =268461692
        ldr lr, =268466061
        ldr r2, =4294967295
        ldr r0, =54
        msr cpsr_f, #0xA0000000
        DIVU lr, r2, r0
        b .Lpk22
        .ltorg
.Lpk22:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100022
        push {r11}
        ldr r11, =79536431
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =22
        push {r11}
        ldr r11, =268439847
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =22
        push {r11}
        ldr r11, =268448585
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =22
        push {r11}
        ldr r11, =268452954
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =22
        push {r11}
        ldr r11, =268457323
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =22
        push {r11}
        ldr r11, =268461692
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =22
        ldr r0, =268435479
        ldr r1, =268439848
        ldr r2, =268444217
        ldr r3, =268448586
        ldr r4, =268452955
        ldr r5, =268457324
        ldr r12, =268461693
        ldr lr, =268466062
        ldr r2, =396000000
        ldr r4, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r5, r2, r4
        b .Lpk23
        .ltorg
.Lpk23:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100023
        push {r11}
        ldr r11, =396
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =23
        push {r11}
        ldr r11, =268435479
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =23
        push {r11}
        ldr r11, =268439848
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =23
        push {r11}
        ldr r11, =268448586
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =23
        push {r11}
        ldr r11, =268461693
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =23
        push {r11}
        ldr r11, =268466062
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =23
        ldr r0, =268435480
        ldr r1, =268439849
        ldr r2, =268444218
        ldr r3, =268448587
        ldr r4, =268452956
        ldr r5, =268457325
        ldr r12, =268461694
        ldr lr, =268466063
        ldr r12, =5
        ldr r0, =0
        msr cpsr_f, #0xA0000000
        DIVU r3, r12, r0
        b .Lpk24
        .ltorg
.Lpk24:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100024
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =24
        push {r11}
        ldr r11, =268439849
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =24
        push {r11}
        ldr r11, =268444218
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =24
        push {r11}
        ldr r11, =268452956
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =24
        push {r11}
        ldr r11, =268457325
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =24
        push {r11}
        ldr r11, =268466063
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =24
        ldr r0, =268435481
        ldr r1, =268439850
        ldr r2, =268444219
        ldr r3, =268448588
        ldr r4, =268452957
        ldr r5, =268457326
        ldr r12, =268461695
        ldr lr, =268466064
        ldr r0, =2147483648
        ldr r3, =3
        msr cpsr_f, #0xA0000000
        DIVU r12, r0, r3
        b .Lpk25
        .ltorg
.Lpk25:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100025
        push {r11}
        ldr r11, =715827882
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =25
        push {r11}
        ldr r11, =268439850
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =25
        push {r11}
        ldr r11, =268444219
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =25
        push {r11}
        ldr r11, =268452957
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =25
        push {r11}
        ldr r11, =268457326
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =25
        push {r11}
        ldr r11, =268466064
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =25
        ldr r0, =268435482
        ldr r1, =268439851
        ldr r2, =268444220
        ldr r3, =268448589
        ldr r4, =268452958
        ldr r5, =268457327
        ldr r12, =268461696
        ldr lr, =268466065
        ldr r3, =7
        ldr r4, =9
        msr cpsr_f, #0xA0000000
        DIVU r12, r3, r4
        b .Lpk26
        .ltorg
.Lpk26:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100026
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =26
        push {r11}
        ldr r11, =268435482
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =26
        push {r11}
        ldr r11, =268439851
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =26
        push {r11}
        ldr r11, =268444220
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =26
        push {r11}
        ldr r11, =268457327
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =26
        push {r11}
        ldr r11, =268466065
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =26
        ldr r0, =268435483
        ldr r1, =268439852
        ldr r2, =268444221
        ldr r3, =268448590
        ldr r4, =268452959
        ldr r5, =268457328
        ldr r12, =268461697
        ldr lr, =268466066
        ldr r0, =4294967295
        ldr r2, =1
        msr cpsr_f, #0xA0000000
        DIVU r4, r0, r2
        b .Lpk27
        .ltorg
.Lpk27:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100027
        push {r11}
        ldr r11, =4294967295
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =27
        push {r11}
        ldr r11, =268439852
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =27
        push {r11}
        ldr r11, =268448590
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =27
        push {r11}
        ldr r11, =268457328
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =27
        push {r11}
        ldr r11, =268461697
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =27
        push {r11}
        ldr r11, =268466066
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =27
        ldr r0, =268435484
        ldr r1, =268439853
        ldr r2, =268444222
        ldr r3, =268448591
        ldr r4, =268452960
        ldr r5, =268457329
        ldr r12, =268461698
        ldr lr, =268466067
        ldr r4, =4294967295
        ldr r1, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r3, r4, r1
        b .Lpk28
        .ltorg
.Lpk28:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100028
        push {r11}
        ldr r11, =1
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =28
        push {r11}
        ldr r11, =268435484
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =28
        push {r11}
        ldr r11, =268444222
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =28
        push {r11}
        ldr r11, =268457329
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =28
        push {r11}
        ldr r11, =268461698
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =28
        push {r11}
        ldr r11, =268466067
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =28
        ldr r0, =268435485
        ldr r1, =268439854
        ldr r2, =268444223
        ldr r3, =268448592
        ldr r4, =268452961
        ldr r5, =268457330
        ldr r12, =268461699
        ldr lr, =268466068
        ldr r3, =123456789
        ldr r4, =65536
        msr cpsr_f, #0xA0000000
        DIVU r1, r3, r4
        b .Lpk29
        .ltorg
.Lpk29:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100029
        push {r11}
        ldr r11, =1883
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =29
        push {r11}
        ldr r11, =268435485
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =29
        push {r11}
        ldr r11, =268444223
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =29
        push {r11}
        ldr r11, =268457330
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =29
        push {r11}
        ldr r11, =268461699
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =29
        push {r11}
        ldr r11, =268466068
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =29
        ldr r0, =268435486
        ldr r1, =268439855
        ldr r2, =268444224
        ldr r3, =268448593
        ldr r4, =268452962
        ldr r5, =268457331
        ldr r12, =268461700
        ldr lr, =268466069
        ldr lr, =100
        ldr r1, =7
        msr cpsr_f, #0xA0000000
        DIVU r0, lr, r1
        b .Lpk30
        .ltorg
.Lpk30:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100030
        push {r11}
        ldr r11, =14
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =30
        push {r11}
        ldr r11, =268444224
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =30
        push {r11}
        ldr r11, =268448593
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =30
        push {r11}
        ldr r11, =268452962
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =30
        push {r11}
        ldr r11, =268457331
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =30
        push {r11}
        ldr r11, =268461700
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =30
        ldr r0, =268435487
        ldr r1, =268439856
        ldr r2, =268444225
        ldr r3, =268448594
        ldr r4, =268452963
        ldr r5, =268457332
        ldr r12, =268461701
        ldr lr, =268466070
        ldr lr, =54000000
        ldr r2, =1000
        msr cpsr_f, #0xA0000000
        DIVU r3, lr, r2
        b .Lpk31
        .ltorg
.Lpk31:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100031
        push {r11}
        ldr r11, =54000
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =31
        push {r11}
        ldr r11, =268435487
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =31
        push {r11}
        ldr r11, =268439856
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =31
        push {r11}
        ldr r11, =268452963
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =31
        push {r11}
        ldr r11, =268457332
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =31
        push {r11}
        ldr r11, =268461701
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =31
        ldr r0, =268435488
        ldr r1, =268439857
        ldr r2, =268444226
        ldr r3, =268448595
        ldr r4, =268452964
        ldr r5, =268457333
        ldr r12, =268461702
        ldr lr, =268466071
        ldr r12, =4294967295
        ldr r4, =54
        msr cpsr_f, #0xA0000000
        DIVU r3, r12, r4
        b .Lpk32
        .ltorg
.Lpk32:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100032
        push {r11}
        ldr r11, =79536431
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =32
        push {r11}
        ldr r11, =268435488
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =32
        push {r11}
        ldr r11, =268439857
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =32
        push {r11}
        ldr r11, =268444226
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =32
        push {r11}
        ldr r11, =268457333
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =32
        push {r11}
        ldr r11, =268466071
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =32
        ldr r0, =268435489
        ldr r1, =268439858
        ldr r2, =268444227
        ldr r3, =268448596
        ldr r4, =268452965
        ldr r5, =268457334
        ldr r12, =268461703
        ldr lr, =268466072
        ldr r4, =396000000
        ldr r1, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r0, r4, r1
        b .Lpk33
        .ltorg
.Lpk33:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100033
        push {r11}
        ldr r11, =396
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =33
        push {r11}
        ldr r11, =268444227
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =33
        push {r11}
        ldr r11, =268448596
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =33
        push {r11}
        ldr r11, =268457334
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =33
        push {r11}
        ldr r11, =268461703
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =33
        push {r11}
        ldr r11, =268466072
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =33
        ldr r0, =268435490
        ldr r1, =268439859
        ldr r2, =268444228
        ldr r3, =268448597
        ldr r4, =268452966
        ldr r5, =268457335
        ldr r12, =268461704
        ldr lr, =268466073
        ldr r3, =5
        ldr r0, =0
        msr cpsr_f, #0xA0000000
        DIVU r2, r3, r0
        b .Lpk34
        .ltorg
.Lpk34:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100034
        push {r11}
        ldr r11, =0
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =34
        push {r11}
        ldr r11, =268439859
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =34
        push {r11}
        ldr r11, =268452966
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =34
        push {r11}
        ldr r11, =268457335
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =34
        push {r11}
        ldr r11, =268461704
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =34
        push {r11}
        ldr r11, =268466073
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =34
        ldr r0, =268435491
        ldr r1, =268439860
        ldr r2, =268444229
        ldr r3, =268448598
        ldr r4, =268452967
        ldr r5, =268457336
        ldr r12, =268461705
        ldr lr, =268466074
        ldr lr, =2147483648
        ldr r12, =3
        msr cpsr_f, #0xA0000000
        DIVU r4, lr, r12
        b .Lpk35
        .ltorg
.Lpk35:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100035
        push {r11}
        ldr r11, =715827882
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =35
        push {r11}
        ldr r11, =268435491
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =35
        push {r11}
        ldr r11, =268439860
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =35
        push {r11}
        ldr r11, =268444229
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =35
        push {r11}
        ldr r11, =268448598
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =35
        push {r11}
        ldr r11, =268457336
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =35
        ldr r0, =268435492
        ldr r1, =268439861
        ldr r2, =268444230
        ldr r3, =268448599
        ldr r4, =268452968
        ldr r5, =268457337
        ldr r12, =268461706
        ldr lr, =268466075
        ldr r1, =7
        ldr r5, =9
        msr cpsr_f, #0xA0000000
        DIVU r3, r1, r5
        b .Lpk36
        .ltorg
.Lpk36:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100036
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =36
        push {r11}
        ldr r11, =268435492
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =36
        push {r11}
        ldr r11, =268444230
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =36
        push {r11}
        ldr r11, =268452968
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =36
        push {r11}
        ldr r11, =268461706
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =36
        push {r11}
        ldr r11, =268466075
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =36
        ldr r0, =268435493
        ldr r1, =268439862
        ldr r2, =268444231
        ldr r3, =268448600
        ldr r4, =268452969
        ldr r5, =268457338
        ldr r12, =268461707
        ldr lr, =268466076
        ldr r5, =4294967295
        ldr r4, =1
        msr cpsr_f, #0xA0000000
        DIVU r0, r5, r4
        b .Lpk37
        .ltorg
.Lpk37:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100037
        push {r11}
        ldr r11, =4294967295
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =37
        push {r11}
        ldr r11, =268439862
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =37
        push {r11}
        ldr r11, =268444231
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =37
        push {r11}
        ldr r11, =268448600
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =37
        push {r11}
        ldr r11, =268461707
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =37
        push {r11}
        ldr r11, =268466076
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =37
        ldr r0, =268435494
        ldr r1, =268439863
        ldr r2, =268444232
        ldr r3, =268448601
        ldr r4, =268452970
        ldr r5, =268457339
        ldr r12, =268461708
        ldr lr, =268466077
        ldr r2, =4294967295
        ldr r1, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r3, r2, r1
        b .Lpk38
        .ltorg
.Lpk38:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100038
        push {r11}
        ldr r11, =1
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =38
        push {r11}
        ldr r11, =268435494
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =38
        push {r11}
        ldr r11, =268452970
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =38
        push {r11}
        ldr r11, =268457339
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =38
        push {r11}
        ldr r11, =268461708
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =38
        push {r11}
        ldr r11, =268466077
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =38
        ldr r0, =268435495
        ldr r1, =268439864
        ldr r2, =268444233
        ldr r3, =268448602
        ldr r4, =268452971
        ldr r5, =268457340
        ldr r12, =268461709
        ldr lr, =268466078
        ldr r0, =123456789
        ldr r4, =65536
        msr cpsr_f, #0xA0000000
        DIVU r4, r0, r4
        b .Lpk39
        .ltorg
.Lpk39:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100039
        push {r11}
        ldr r11, =1883
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        push {r11}
        ldr r11, =268439864
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        push {r11}
        ldr r11, =268444233
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        push {r11}
        ldr r11, =268448602
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        push {r11}
        ldr r11, =268457340
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        push {r11}
        ldr r11, =268461709
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        push {r11}
        ldr r11, =268466078
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =39
        ldr r0, =268435496
        ldr r1, =268439865
        ldr r2, =268444234
        ldr r3, =268448603
        ldr r4, =268452972
        ldr r5, =268457341
        ldr r12, =268461710
        ldr lr, =268466079
        ldr r5, =100
        ldr r2, =7
        msr cpsr_f, #0xA0000000
        DIVU r1, r5, r2
        b .Lpk40
        .ltorg
.Lpk40:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100040
        push {r11}
        ldr r11, =14
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =40
        push {r11}
        ldr r11, =268435496
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =40
        push {r11}
        ldr r11, =268448603
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =40
        push {r11}
        ldr r11, =268452972
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =40
        push {r11}
        ldr r11, =268461710
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =40
        push {r11}
        ldr r11, =268466079
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =40
        ldr r0, =268435497
        ldr r1, =268439866
        ldr r2, =268444235
        ldr r3, =268448604
        ldr r4, =268452973
        ldr r5, =268457342
        ldr r12, =268461711
        ldr lr, =268466080
        ldr r12, =54000000
        ldr r5, =1000
        msr cpsr_f, #0xA0000000
        DIVU r0, r12, r5
        b .Lpk41
        .ltorg
.Lpk41:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100041
        push {r11}
        ldr r11, =54000
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =41
        push {r11}
        ldr r11, =268439866
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =41
        push {r11}
        ldr r11, =268444235
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =41
        push {r11}
        ldr r11, =268448604
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =41
        push {r11}
        ldr r11, =268452973
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =41
        push {r11}
        ldr r11, =268466080
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =41
        ldr r0, =268435498
        ldr r1, =268439867
        ldr r2, =268444236
        ldr r3, =268448605
        ldr r4, =268452974
        ldr r5, =268457343
        ldr r12, =268461712
        ldr lr, =268466081
        ldr r5, =4294967295
        ldr r3, =54
        msr cpsr_f, #0xA0000000
        DIVU r0, r5, r3
        b .Lpk42
        .ltorg
.Lpk42:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100042
        push {r11}
        ldr r11, =79536431
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =42
        push {r11}
        ldr r11, =268439867
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =42
        push {r11}
        ldr r11, =268444236
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =42
        push {r11}
        ldr r11, =268452974
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =42
        push {r11}
        ldr r11, =268461712
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =42
        push {r11}
        ldr r11, =268466081
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =42
        ldr r0, =268435499
        ldr r1, =268439868
        ldr r2, =268444237
        ldr r3, =268448606
        ldr r4, =268452975
        ldr r5, =268457344
        ldr r12, =268461713
        ldr lr, =268466082
        ldr lr, =396000000
        ldr r12, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r3, lr, r12
        b .Lpk43
        .ltorg
.Lpk43:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100043
        push {r11}
        ldr r11, =396
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =43
        push {r11}
        ldr r11, =268435499
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =43
        push {r11}
        ldr r11, =268439868
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =43
        push {r11}
        ldr r11, =268444237
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =43
        push {r11}
        ldr r11, =268452975
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =43
        push {r11}
        ldr r11, =268457344
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =43
        ldr r0, =268435500
        ldr r1, =268439869
        ldr r2, =268444238
        ldr r3, =268448607
        ldr r4, =268452976
        ldr r5, =268457345
        ldr r12, =268461714
        ldr lr, =268466083
        ldr r1, =5
        ldr lr, =0
        msr cpsr_f, #0xA0000000
        DIVU r5, r1, lr
        b .Lpk44
        .ltorg
.Lpk44:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100044
        push {r11}
        ldr r11, =0
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =44
        push {r11}
        ldr r11, =268435500
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =44
        push {r11}
        ldr r11, =268444238
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =44
        push {r11}
        ldr r11, =268448607
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =44
        push {r11}
        ldr r11, =268452976
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =44
        push {r11}
        ldr r11, =268461714
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =44
        ldr r0, =268435501
        ldr r1, =268439870
        ldr r2, =268444239
        ldr r3, =268448608
        ldr r4, =268452977
        ldr r5, =268457346
        ldr r12, =268461715
        ldr lr, =268466084
        ldr r0, =2147483648
        ldr r3, =3
        msr cpsr_f, #0xA0000000
        DIVU lr, r0, r3
        b .Lpk45
        .ltorg
.Lpk45:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100045
        push {r11}
        ldr r11, =715827882
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =45
        push {r11}
        ldr r11, =268439870
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =45
        push {r11}
        ldr r11, =268444239
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =45
        push {r11}
        ldr r11, =268452977
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =45
        push {r11}
        ldr r11, =268457346
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =45
        push {r11}
        ldr r11, =268461715
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =45
        ldr r0, =268435502
        ldr r1, =268439871
        ldr r2, =268444240
        ldr r3, =268448609
        ldr r4, =268452978
        ldr r5, =268457347
        ldr r12, =268461716
        ldr lr, =268466085
        ldr r4, =7
        ldr lr, =9
        msr cpsr_f, #0xA0000000
        DIVU lr, r4, lr
        b .Lpk46
        .ltorg
.Lpk46:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100046
        push {r11}
        ldr r11, =0
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        push {r11}
        ldr r11, =268435502
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        push {r11}
        ldr r11, =268439871
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        push {r11}
        ldr r11, =268444240
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        push {r11}
        ldr r11, =268448609
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        push {r11}
        ldr r11, =268457347
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        push {r11}
        ldr r11, =268461716
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =46
        ldr r0, =268435503
        ldr r1, =268439872
        ldr r2, =268444241
        ldr r3, =268448610
        ldr r4, =268452979
        ldr r5, =268457348
        ldr r12, =268461717
        ldr lr, =268466086
        ldr r0, =4294967295
        ldr r4, =1
        msr cpsr_f, #0xA0000000
        DIVU r1, r0, r4
        b .Lpk47
        .ltorg
.Lpk47:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100047
        push {r11}
        ldr r11, =4294967295
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =47
        push {r11}
        ldr r11, =268444241
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =47
        push {r11}
        ldr r11, =268448610
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =47
        push {r11}
        ldr r11, =268457348
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =47
        push {r11}
        ldr r11, =268461717
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =47
        push {r11}
        ldr r11, =268466086
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =47
        ldr r0, =268435504
        ldr r1, =268439873
        ldr r2, =268444242
        ldr r3, =268448611
        ldr r4, =268452980
        ldr r5, =268457349
        ldr r12, =268461718
        ldr lr, =268466087
        ldr r5, =4294967295
        ldr r2, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r2, r5, r2
        b .Lpk48
        .ltorg
.Lpk48:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100048
        push {r11}
        ldr r11, =1
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        push {r11}
        ldr r11, =268435504
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        push {r11}
        ldr r11, =268439873
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        push {r11}
        ldr r11, =268448611
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        push {r11}
        ldr r11, =268452980
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        push {r11}
        ldr r11, =268461718
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        push {r11}
        ldr r11, =268466087
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =48
        ldr r0, =268435505
        ldr r1, =268439874
        ldr r2, =268444243
        ldr r3, =268448612
        ldr r4, =268452981
        ldr r5, =268457350
        ldr r12, =268461719
        ldr lr, =268466088
        ldr r1, =123456789
        ldr r0, =65536
        msr cpsr_f, #0xA0000000
        DIVU r1, r1, r0
        b .Lpk49
        .ltorg
.Lpk49:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100049
        push {r11}
        ldr r11, =1883
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        push {r11}
        ldr r11, =268444243
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        push {r11}
        ldr r11, =268448612
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        push {r11}
        ldr r11, =268452981
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        push {r11}
        ldr r11, =268457350
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        push {r11}
        ldr r11, =268461719
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        push {r11}
        ldr r11, =268466088
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =49
        ldr r0, =268435506
        ldr r1, =268439875
        ldr r2, =268444244
        ldr r3, =268448613
        ldr r4, =268452982
        ldr r5, =268457351
        ldr r12, =268461720
        ldr lr, =268466089
        ldr r12, =100
        ldr r5, =7
        msr cpsr_f, #0xA0000000
        DIVU r5, r12, r5
        b .Lpk50
        .ltorg
.Lpk50:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100050
        push {r11}
        ldr r11, =14
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        push {r11}
        ldr r11, =268435506
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        push {r11}
        ldr r11, =268439875
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        push {r11}
        ldr r11, =268444244
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        push {r11}
        ldr r11, =268448613
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        push {r11}
        ldr r11, =268452982
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        push {r11}
        ldr r11, =268466089
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =50
        ldr r0, =268435507
        ldr r1, =268439876
        ldr r2, =268444245
        ldr r3, =268448614
        ldr r4, =268452983
        ldr r5, =268457352
        ldr r12, =268461721
        ldr lr, =268466090
        ldr r12, =54000000
        ldr r0, =1000
        msr cpsr_f, #0xA0000000
        DIVU lr, r12, r0
        b .Lpk51
        .ltorg
.Lpk51:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100051
        push {r11}
        ldr r11, =54000
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =51
        push {r11}
        ldr r11, =268439876
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =51
        push {r11}
        ldr r11, =268444245
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =51
        push {r11}
        ldr r11, =268448614
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =51
        push {r11}
        ldr r11, =268452983
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =51
        push {r11}
        ldr r11, =268457352
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =51
        ldr r0, =268435508
        ldr r1, =268439877
        ldr r2, =268444246
        ldr r3, =268448615
        ldr r4, =268452984
        ldr r5, =268457353
        ldr r12, =268461722
        ldr lr, =268466091
        ldr r2, =4294967295
        ldr r3, =54
        msr cpsr_f, #0xA0000000
        DIVU r2, r2, r3
        b .Lpk52
        .ltorg
.Lpk52:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100052
        push {r11}
        ldr r11, =79536431
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        push {r11}
        ldr r11, =268435508
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        push {r11}
        ldr r11, =268439877
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        push {r11}
        ldr r11, =268452984
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        push {r11}
        ldr r11, =268457353
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        push {r11}
        ldr r11, =268461722
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        push {r11}
        ldr r11, =268466091
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =52
        ldr r0, =268435509
        ldr r1, =268439878
        ldr r2, =268444247
        ldr r3, =268448616
        ldr r4, =268452985
        ldr r5, =268457354
        ldr r12, =268461723
        ldr lr, =268466092
        ldr r12, =396000000
        ldr r3, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r0, r12, r3
        b .Lpk53
        .ltorg
.Lpk53:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100053
        push {r11}
        ldr r11, =396
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =53
        push {r11}
        ldr r11, =268439878
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =53
        push {r11}
        ldr r11, =268444247
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =53
        push {r11}
        ldr r11, =268452985
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =53
        push {r11}
        ldr r11, =268457354
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =53
        push {r11}
        ldr r11, =268466092
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =53
        ldr r0, =268435510
        ldr r1, =268439879
        ldr r2, =268444248
        ldr r3, =268448617
        ldr r4, =268452986
        ldr r5, =268457355
        ldr r12, =268461724
        ldr lr, =268466093
        ldr r12, =5
        ldr r4, =0
        msr cpsr_f, #0xA0000000
        DIVU r2, r12, r4
        b .Lpk54
        .ltorg
.Lpk54:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100054
        push {r11}
        ldr r11, =0
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =54
        push {r11}
        ldr r11, =268435510
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =54
        push {r11}
        ldr r11, =268439879
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =54
        push {r11}
        ldr r11, =268448617
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =54
        push {r11}
        ldr r11, =268457355
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =54
        push {r11}
        ldr r11, =268466093
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =54
        ldr r0, =268435511
        ldr r1, =268439880
        ldr r2, =268444249
        ldr r3, =268448618
        ldr r4, =268452987
        ldr r5, =268457356
        ldr r12, =268461725
        ldr lr, =268466094
        ldr r5, =2147483648
        ldr lr, =3
        msr cpsr_f, #0xA0000000
        DIVU r2, r5, lr
        b .Lpk55
        .ltorg
.Lpk55:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100055
        push {r11}
        ldr r11, =715827882
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =55
        push {r11}
        ldr r11, =268435511
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =55
        push {r11}
        ldr r11, =268439880
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =55
        push {r11}
        ldr r11, =268448618
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =55
        push {r11}
        ldr r11, =268452987
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =55
        push {r11}
        ldr r11, =268461725
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =55
        ldr r0, =268435512
        ldr r1, =268439881
        ldr r2, =268444250
        ldr r3, =268448619
        ldr r4, =268452988
        ldr r5, =268457357
        ldr r12, =268461726
        ldr lr, =268466095
        ldr r12, =7
        ldr r5, =9
        msr cpsr_f, #0xA0000000
        DIVU r1, r12, r5
        b .Lpk56
        .ltorg
.Lpk56:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100056
        push {r11}
        ldr r11, =0
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =56
        push {r11}
        ldr r11, =268435512
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =56
        push {r11}
        ldr r11, =268444250
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =56
        push {r11}
        ldr r11, =268448619
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =56
        push {r11}
        ldr r11, =268452988
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =56
        push {r11}
        ldr r11, =268466095
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =56
        ldr r0, =268435513
        ldr r1, =268439882
        ldr r2, =268444251
        ldr r3, =268448620
        ldr r4, =268452989
        ldr r5, =268457358
        ldr r12, =268461727
        ldr lr, =268466096
        ldr r1, =4294967295
        ldr r3, =1
        msr cpsr_f, #0xA0000000
        DIVU r2, r1, r3
        b .Lpk57
        .ltorg
.Lpk57:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100057
        push {r11}
        ldr r11, =4294967295
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =57
        push {r11}
        ldr r11, =268435513
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =57
        push {r11}
        ldr r11, =268452989
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =57
        push {r11}
        ldr r11, =268457358
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =57
        push {r11}
        ldr r11, =268461727
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =57
        push {r11}
        ldr r11, =268466096
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =57
        ldr r0, =268435514
        ldr r1, =268439883
        ldr r2, =268444252
        ldr r3, =268448621
        ldr r4, =268452990
        ldr r5, =268457359
        ldr r12, =268461728
        ldr lr, =268466097
        ldr r0, =4294967295
        ldr lr, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r5, r0, lr
        b .Lpk58
        .ltorg
.Lpk58:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100058
        push {r11}
        ldr r11, =1
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =58
        push {r11}
        ldr r11, =268439883
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =58
        push {r11}
        ldr r11, =268444252
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =58
        push {r11}
        ldr r11, =268448621
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =58
        push {r11}
        ldr r11, =268452990
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =58
        push {r11}
        ldr r11, =268461728
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =58
        ldr r0, =268435515
        ldr r1, =268439884
        ldr r2, =268444253
        ldr r3, =268448622
        ldr r4, =268452991
        ldr r5, =268457360
        ldr r12, =268461729
        ldr lr, =268466098
        ldr r12, =123456789
        ldr r0, =65536
        msr cpsr_f, #0xA0000000
        DIVU r2, r12, r0
        b .Lpk59
        .ltorg
.Lpk59:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100059
        push {r11}
        ldr r11, =1883
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =59
        push {r11}
        ldr r11, =268439884
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =59
        push {r11}
        ldr r11, =268448622
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =59
        push {r11}
        ldr r11, =268452991
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =59
        push {r11}
        ldr r11, =268457360
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =59
        push {r11}
        ldr r11, =268466098
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =59
        ldr r0, =268435516
        ldr r1, =268439885
        ldr r2, =268444254
        ldr r3, =268448623
        ldr r4, =268452992
        ldr r5, =268457361
        ldr r12, =268461730
        ldr lr, =268466099
        ldr r4, =100
        ldr r0, =7
        msr cpsr_f, #0xA0000000
        DIVU r4, r4, r0
        b .Lpk60
        .ltorg
.Lpk60:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100060
        push {r11}
        ldr r11, =14
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        push {r11}
        ldr r11, =268439885
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        push {r11}
        ldr r11, =268444254
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        push {r11}
        ldr r11, =268448623
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        push {r11}
        ldr r11, =268457361
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        push {r11}
        ldr r11, =268461730
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        push {r11}
        ldr r11, =268466099
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =60
        ldr r0, =268435517
        ldr r1, =268439886
        ldr r2, =268444255
        ldr r3, =268448624
        ldr r4, =268452993
        ldr r5, =268457362
        ldr r12, =268461731
        ldr lr, =268466100
        ldr r4, =54000000
        ldr r0, =1000
        msr cpsr_f, #0xA0000000
        DIVU r1, r4, r0
        b .Lpk61
        .ltorg
.Lpk61:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100061
        push {r11}
        ldr r11, =54000
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =61
        push {r11}
        ldr r11, =268444255
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =61
        push {r11}
        ldr r11, =268448624
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =61
        push {r11}
        ldr r11, =268457362
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =61
        push {r11}
        ldr r11, =268461731
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =61
        push {r11}
        ldr r11, =268466100
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =61
        ldr r0, =268435518
        ldr r1, =268439887
        ldr r2, =268444256
        ldr r3, =268448625
        ldr r4, =268452994
        ldr r5, =268457363
        ldr r12, =268461732
        ldr lr, =268466101
        ldr r3, =4294967295
        ldr r2, =54
        msr cpsr_f, #0xA0000000
        DIVU r4, r3, r2
        b .Lpk62
        .ltorg
.Lpk62:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100062
        push {r11}
        ldr r11, =79536431
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =62
        push {r11}
        ldr r11, =268435518
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =62
        push {r11}
        ldr r11, =268439887
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =62
        push {r11}
        ldr r11, =268457363
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =62
        push {r11}
        ldr r11, =268461732
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =62
        push {r11}
        ldr r11, =268466101
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =62
        ldr r0, =268435519
        ldr r1, =268439888
        ldr r2, =268444257
        ldr r3, =268448626
        ldr r4, =268452995
        ldr r5, =268457364
        ldr r12, =268461733
        ldr lr, =268466102
        ldr r2, =396000000
        ldr r1, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r4, r2, r1
        b .Lpk63
        .ltorg
.Lpk63:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100063
        push {r11}
        ldr r11, =396
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =63
        push {r11}
        ldr r11, =268435519
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =63
        push {r11}
        ldr r11, =268448626
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =63
        push {r11}
        ldr r11, =268457364
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =63
        push {r11}
        ldr r11, =268461733
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =63
        push {r11}
        ldr r11, =268466102
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =63
        ldr r0, =268435520
        ldr r1, =268439889
        ldr r2, =268444258
        ldr r3, =268448627
        ldr r4, =268452996
        ldr r5, =268457365
        ldr r12, =268461734
        ldr lr, =268466103
        ldr r1, =5
        ldr lr, =0
        msr cpsr_f, #0xA0000000
        DIVU r1, r1, lr
        b .Lpk64
        .ltorg
.Lpk64:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100064
        push {r11}
        ldr r11, =0
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        push {r11}
        ldr r11, =268435520
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        push {r11}
        ldr r11, =268444258
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        push {r11}
        ldr r11, =268448627
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        push {r11}
        ldr r11, =268452996
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        push {r11}
        ldr r11, =268457365
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        push {r11}
        ldr r11, =268461734
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =64
        ldr r0, =268435521
        ldr r1, =268439890
        ldr r2, =268444259
        ldr r3, =268448628
        ldr r4, =268452997
        ldr r5, =268457366
        ldr r12, =268461735
        ldr lr, =268466104
        ldr r2, =2147483648
        ldr r1, =3
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, r1
        b .Lpk65
        .ltorg
.Lpk65:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100065
        push {r11}
        ldr r11, =715827882
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        push {r11}
        ldr r11, =268435521
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        push {r11}
        ldr r11, =268448628
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        push {r11}
        ldr r11, =268452997
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        push {r11}
        ldr r11, =268457366
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        push {r11}
        ldr r11, =268461735
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        push {r11}
        ldr r11, =268466104
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =65
        ldr r0, =268435522
        ldr r1, =268439891
        ldr r2, =268444260
        ldr r3, =268448629
        ldr r4, =268452998
        ldr r5, =268457367
        ldr r12, =268461736
        ldr lr, =268466105
        ldr r5, =7
        ldr r12, =9
        msr cpsr_f, #0xA0000000
        DIVU r2, r5, r12
        b .Lpk66
        .ltorg
.Lpk66:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100066
        push {r11}
        ldr r11, =0
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =66
        push {r11}
        ldr r11, =268435522
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =66
        push {r11}
        ldr r11, =268439891
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =66
        push {r11}
        ldr r11, =268448629
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =66
        push {r11}
        ldr r11, =268452998
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =66
        push {r11}
        ldr r11, =268466105
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =66
        ldr r0, =268435523
        ldr r1, =268439892
        ldr r2, =268444261
        ldr r3, =268448630
        ldr r4, =268452999
        ldr r5, =268457368
        ldr r12, =268461737
        ldr lr, =268466106
        ldr lr, =4294967295
        ldr r0, =1
        msr cpsr_f, #0xA0000000
        DIVU r3, lr, r0
        b .Lpk67
        .ltorg
.Lpk67:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100067
        push {r11}
        ldr r11, =4294967295
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =67
        push {r11}
        ldr r11, =268439892
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =67
        push {r11}
        ldr r11, =268444261
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =67
        push {r11}
        ldr r11, =268452999
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =67
        push {r11}
        ldr r11, =268457368
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =67
        push {r11}
        ldr r11, =268461737
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =67
        ldr r0, =268435524
        ldr r1, =268439893
        ldr r2, =268444262
        ldr r3, =268448631
        ldr r4, =268453000
        ldr r5, =268457369
        ldr r12, =268461738
        ldr lr, =268466107
        ldr r12, =4294967295
        ldr r5, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r12, r12, r5
        b .Lpk68
        .ltorg
.Lpk68:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100068
        push {r11}
        ldr r11, =1
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        push {r11}
        ldr r11, =268435524
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        push {r11}
        ldr r11, =268439893
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        push {r11}
        ldr r11, =268444262
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        push {r11}
        ldr r11, =268448631
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        push {r11}
        ldr r11, =268453000
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        push {r11}
        ldr r11, =268466107
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =68
        ldr r0, =268435525
        ldr r1, =268439894
        ldr r2, =268444263
        ldr r3, =268448632
        ldr r4, =268453001
        ldr r5, =268457370
        ldr r12, =268461739
        ldr lr, =268466108
        ldr r2, =123456789
        ldr lr, =65536
        msr cpsr_f, #0xA0000000
        DIVU r0, r2, lr
        b .Lpk69
        .ltorg
.Lpk69:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100069
        push {r11}
        ldr r11, =1883
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =69
        push {r11}
        ldr r11, =268439894
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =69
        push {r11}
        ldr r11, =268448632
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =69
        push {r11}
        ldr r11, =268453001
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =69
        push {r11}
        ldr r11, =268457370
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =69
        push {r11}
        ldr r11, =268461739
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =69
        ldr r0, =268435526
        ldr r1, =268439895
        ldr r2, =268444264
        ldr r3, =268448633
        ldr r4, =268453002
        ldr r5, =268457371
        ldr r12, =268461740
        ldr lr, =268466109
        ldr lr, =100
        ldr r0, =7
        msr cpsr_f, #0xA0000000
        DIVU r5, lr, r0
        b .Lpk70
        .ltorg
.Lpk70:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100070
        push {r11}
        ldr r11, =14
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =70
        push {r11}
        ldr r11, =268439895
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =70
        push {r11}
        ldr r11, =268444264
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =70
        push {r11}
        ldr r11, =268448633
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =70
        push {r11}
        ldr r11, =268453002
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =70
        push {r11}
        ldr r11, =268461740
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =70
        ldr r0, =268435527
        ldr r1, =268439896
        ldr r2, =268444265
        ldr r3, =268448634
        ldr r4, =268453003
        ldr r5, =268457372
        ldr r12, =268461741
        ldr lr, =268466110
        ldr r1, =54000000
        ldr r4, =1000
        msr cpsr_f, #0xA0000000
        DIVU r2, r1, r4
        b .Lpk71
        .ltorg
.Lpk71:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100071
        push {r11}
        ldr r11, =54000
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =71
        push {r11}
        ldr r11, =268435527
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =71
        push {r11}
        ldr r11, =268448634
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =71
        push {r11}
        ldr r11, =268457372
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =71
        push {r11}
        ldr r11, =268461741
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =71
        push {r11}
        ldr r11, =268466110
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =71
        ldr r0, =268435528
        ldr r1, =268439897
        ldr r2, =268444266
        ldr r3, =268448635
        ldr r4, =268453004
        ldr r5, =268457373
        ldr r12, =268461742
        ldr lr, =268466111
        ldr r0, =4294967295
        ldr r4, =54
        msr cpsr_f, #0xA0000000
        DIVU r3, r0, r4
        b .Lpk72
        .ltorg
.Lpk72:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100072
        push {r11}
        ldr r11, =79536431
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =72
        push {r11}
        ldr r11, =268439897
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =72
        push {r11}
        ldr r11, =268444266
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =72
        push {r11}
        ldr r11, =268457373
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =72
        push {r11}
        ldr r11, =268461742
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =72
        push {r11}
        ldr r11, =268466111
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =72
        ldr r0, =268435529
        ldr r1, =268439898
        ldr r2, =268444267
        ldr r3, =268448636
        ldr r4, =268453005
        ldr r5, =268457374
        ldr r12, =268461743
        ldr lr, =268466112
        ldr r4, =396000000
        ldr r1, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r5, r4, r1
        b .Lpk73
        .ltorg
.Lpk73:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100073
        push {r11}
        ldr r11, =396
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =73
        push {r11}
        ldr r11, =268435529
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =73
        push {r11}
        ldr r11, =268444267
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =73
        push {r11}
        ldr r11, =268448636
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =73
        push {r11}
        ldr r11, =268461743
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =73
        push {r11}
        ldr r11, =268466112
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =73
        ldr r0, =268435530
        ldr r1, =268439899
        ldr r2, =268444268
        ldr r3, =268448637
        ldr r4, =268453006
        ldr r5, =268457375
        ldr r12, =268461744
        ldr lr, =268466113
        ldr r1, =5
        ldr r4, =0
        msr cpsr_f, #0xA0000000
        DIVU r3, r1, r4
        b .Lpk74
        .ltorg
.Lpk74:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100074
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =74
        push {r11}
        ldr r11, =268435530
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =74
        push {r11}
        ldr r11, =268444268
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =74
        push {r11}
        ldr r11, =268457375
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =74
        push {r11}
        ldr r11, =268461744
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =74
        push {r11}
        ldr r11, =268466113
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =74
        ldr r0, =268435531
        ldr r1, =268439900
        ldr r2, =268444269
        ldr r3, =268448638
        ldr r4, =268453007
        ldr r5, =268457376
        ldr r12, =268461745
        ldr lr, =268466114
        ldr r3, =2147483648
        ldr lr, =3
        msr cpsr_f, #0xA0000000
        DIVU r4, r3, lr
        b .Lpk75
        .ltorg
.Lpk75:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100075
        push {r11}
        ldr r11, =715827882
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =75
        push {r11}
        ldr r11, =268435531
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =75
        push {r11}
        ldr r11, =268439900
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =75
        push {r11}
        ldr r11, =268444269
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =75
        push {r11}
        ldr r11, =268457376
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =75
        push {r11}
        ldr r11, =268461745
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =75
        ldr r0, =268435532
        ldr r1, =268439901
        ldr r2, =268444270
        ldr r3, =268448639
        ldr r4, =268453008
        ldr r5, =268457377
        ldr r12, =268461746
        ldr lr, =268466115
        ldr lr, =7
        ldr r1, =9
        msr cpsr_f, #0xA0000000
        DIVU r12, lr, r1
        b .Lpk76
        .ltorg
.Lpk76:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100076
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =76
        push {r11}
        ldr r11, =268435532
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =76
        push {r11}
        ldr r11, =268444270
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =76
        push {r11}
        ldr r11, =268448639
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =76
        push {r11}
        ldr r11, =268453008
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =76
        push {r11}
        ldr r11, =268457377
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =76
        ldr r0, =268435533
        ldr r1, =268439902
        ldr r2, =268444271
        ldr r3, =268448640
        ldr r4, =268453009
        ldr r5, =268457378
        ldr r12, =268461747
        ldr lr, =268466116
        ldr r4, =4294967295
        ldr r5, =1
        msr cpsr_f, #0xA0000000
        DIVU r5, r4, r5
        b .Lpk77
        .ltorg
.Lpk77:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100077
        push {r11}
        ldr r11, =4294967295
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        push {r11}
        ldr r11, =268435533
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        push {r11}
        ldr r11, =268439902
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        push {r11}
        ldr r11, =268444271
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        push {r11}
        ldr r11, =268448640
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        push {r11}
        ldr r11, =268461747
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        push {r11}
        ldr r11, =268466116
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =77
        ldr r0, =268435534
        ldr r1, =268439903
        ldr r2, =268444272
        ldr r3, =268448641
        ldr r4, =268453010
        ldr r5, =268457379
        ldr r12, =268461748
        ldr lr, =268466117
        ldr r12, =4294967295
        ldr r1, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r5, r12, r1
        b .Lpk78
        .ltorg
.Lpk78:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100078
        push {r11}
        ldr r11, =1
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =78
        push {r11}
        ldr r11, =268435534
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =78
        push {r11}
        ldr r11, =268444272
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =78
        push {r11}
        ldr r11, =268448641
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =78
        push {r11}
        ldr r11, =268453010
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =78
        push {r11}
        ldr r11, =268466117
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =78
        ldr r0, =268435535
        ldr r1, =268439904
        ldr r2, =268444273
        ldr r3, =268448642
        ldr r4, =268453011
        ldr r5, =268457380
        ldr r12, =268461749
        ldr lr, =268466118
        ldr r4, =123456789
        ldr r2, =65536
        msr cpsr_f, #0xA0000000
        DIVU lr, r4, r2
        b .Lpk79
        .ltorg
.Lpk79:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100079
        push {r11}
        ldr r11, =1883
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =79
        push {r11}
        ldr r11, =268435535
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =79
        push {r11}
        ldr r11, =268439904
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =79
        push {r11}
        ldr r11, =268448642
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =79
        push {r11}
        ldr r11, =268457380
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =79
        push {r11}
        ldr r11, =268461749
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =79
        ldr r0, =268435536
        ldr r1, =268439905
        ldr r2, =268444274
        ldr r3, =268448643
        ldr r4, =268453012
        ldr r5, =268457381
        ldr r12, =268461750
        ldr lr, =268466119
        ldr r2, =100
        ldr r5, =7
        msr cpsr_f, #0xA0000000
        DIVU r12, r2, r5
        b .Lpk80
        .ltorg
.Lpk80:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100080
        push {r11}
        ldr r11, =14
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =80
        push {r11}
        ldr r11, =268435536
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =80
        push {r11}
        ldr r11, =268439905
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =80
        push {r11}
        ldr r11, =268448643
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =80
        push {r11}
        ldr r11, =268453012
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =80
        push {r11}
        ldr r11, =268466119
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =80
        ldr r0, =268435537
        ldr r1, =268439906
        ldr r2, =268444275
        ldr r3, =268448644
        ldr r4, =268453013
        ldr r5, =268457382
        ldr r12, =268461751
        ldr lr, =268466120
        ldr lr, =54000000
        ldr r3, =1000
        msr cpsr_f, #0xA0000000
        DIVU r1, lr, r3
        b .Lpk81
        .ltorg
.Lpk81:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100081
        push {r11}
        ldr r11, =54000
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =81
        push {r11}
        ldr r11, =268435537
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =81
        push {r11}
        ldr r11, =268444275
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =81
        push {r11}
        ldr r11, =268453013
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =81
        push {r11}
        ldr r11, =268457382
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =81
        push {r11}
        ldr r11, =268461751
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =81
        ldr r0, =268435538
        ldr r1, =268439907
        ldr r2, =268444276
        ldr r3, =268448645
        ldr r4, =268453014
        ldr r5, =268457383
        ldr r12, =268461752
        ldr lr, =268466121
        ldr r5, =4294967295
        ldr r12, =54
        msr cpsr_f, #0xA0000000
        DIVU r12, r5, r12
        b .Lpk82
        .ltorg
.Lpk82:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100082
        push {r11}
        ldr r11, =79536431
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        push {r11}
        ldr r11, =268435538
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        push {r11}
        ldr r11, =268439907
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        push {r11}
        ldr r11, =268444276
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        push {r11}
        ldr r11, =268448645
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        push {r11}
        ldr r11, =268453014
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        push {r11}
        ldr r11, =268466121
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =82
        ldr r0, =268435539
        ldr r1, =268439908
        ldr r2, =268444277
        ldr r3, =268448646
        ldr r4, =268453015
        ldr r5, =268457384
        ldr r12, =268461753
        ldr lr, =268466122
        ldr r12, =396000000
        ldr r1, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r4, r12, r1
        b .Lpk83
        .ltorg
.Lpk83:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100083
        push {r11}
        ldr r11, =396
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =83
        push {r11}
        ldr r11, =268435539
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =83
        push {r11}
        ldr r11, =268444277
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =83
        push {r11}
        ldr r11, =268448646
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =83
        push {r11}
        ldr r11, =268457384
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =83
        push {r11}
        ldr r11, =268466122
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =83
        ldr r0, =268435540
        ldr r1, =268439909
        ldr r2, =268444278
        ldr r3, =268448647
        ldr r4, =268453016
        ldr r5, =268457385
        ldr r12, =268461754
        ldr lr, =268466123
        ldr r5, =5
        ldr r2, =0
        msr cpsr_f, #0xA0000000
        DIVU r12, r5, r2
        b .Lpk84
        .ltorg
.Lpk84:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100084
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =84
        push {r11}
        ldr r11, =268435540
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =84
        push {r11}
        ldr r11, =268439909
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =84
        push {r11}
        ldr r11, =268448647
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =84
        push {r11}
        ldr r11, =268453016
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =84
        push {r11}
        ldr r11, =268466123
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =84
        ldr r0, =268435541
        ldr r1, =268439910
        ldr r2, =268444279
        ldr r3, =268448648
        ldr r4, =268453017
        ldr r5, =268457386
        ldr r12, =268461755
        ldr lr, =268466124
        ldr r12, =2147483648
        ldr lr, =3
        msr cpsr_f, #0xA0000000
        DIVU r1, r12, lr
        b .Lpk85
        .ltorg
.Lpk85:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100085
        push {r11}
        ldr r11, =715827882
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =85
        push {r11}
        ldr r11, =268435541
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =85
        push {r11}
        ldr r11, =268444279
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =85
        push {r11}
        ldr r11, =268448648
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =85
        push {r11}
        ldr r11, =268453017
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =85
        push {r11}
        ldr r11, =268457386
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =85
        ldr r0, =268435542
        ldr r1, =268439911
        ldr r2, =268444280
        ldr r3, =268448649
        ldr r4, =268453018
        ldr r5, =268457387
        ldr r12, =268461756
        ldr lr, =268466125
        ldr r2, =7
        ldr r12, =9
        msr cpsr_f, #0xA0000000
        DIVU r2, r2, r12
        b .Lpk86
        .ltorg
.Lpk86:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100086
        push {r11}
        ldr r11, =0
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        push {r11}
        ldr r11, =268435542
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        push {r11}
        ldr r11, =268439911
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        push {r11}
        ldr r11, =268448649
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        push {r11}
        ldr r11, =268453018
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        push {r11}
        ldr r11, =268457387
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        push {r11}
        ldr r11, =268466125
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =86
        ldr r0, =268435543
        ldr r1, =268439912
        ldr r2, =268444281
        ldr r3, =268448650
        ldr r4, =268453019
        ldr r5, =268457388
        ldr r12, =268461757
        ldr lr, =268466126
        ldr r12, =4294967295
        ldr lr, =1
        msr cpsr_f, #0xA0000000
        DIVU r12, r12, lr
        b .Lpk87
        .ltorg
.Lpk87:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100087
        push {r11}
        ldr r11, =4294967295
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        push {r11}
        ldr r11, =268435543
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        push {r11}
        ldr r11, =268439912
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        push {r11}
        ldr r11, =268444281
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        push {r11}
        ldr r11, =268448650
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        push {r11}
        ldr r11, =268453019
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        push {r11}
        ldr r11, =268457388
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =87
        ldr r0, =268435544
        ldr r1, =268439913
        ldr r2, =268444282
        ldr r3, =268448651
        ldr r4, =268453020
        ldr r5, =268457389
        ldr r12, =268461758
        ldr lr, =268466127
        ldr r1, =4294967295
        ldr r5, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r2, r1, r5
        b .Lpk88
        .ltorg
.Lpk88:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100088
        push {r11}
        ldr r11, =1
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =88
        push {r11}
        ldr r11, =268435544
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =88
        push {r11}
        ldr r11, =268448651
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =88
        push {r11}
        ldr r11, =268453020
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =88
        push {r11}
        ldr r11, =268461758
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =88
        push {r11}
        ldr r11, =268466127
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =88
        ldr r0, =268435545
        ldr r1, =268439914
        ldr r2, =268444283
        ldr r3, =268448652
        ldr r4, =268453021
        ldr r5, =268457390
        ldr r12, =268461759
        ldr lr, =268466128
        ldr r3, =123456789
        ldr r12, =65536
        msr cpsr_f, #0xA0000000
        DIVU r12, r3, r12
        b .Lpk89
        .ltorg
.Lpk89:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100089
        push {r11}
        ldr r11, =1883
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        push {r11}
        ldr r11, =268435545
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        push {r11}
        ldr r11, =268439914
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        push {r11}
        ldr r11, =268444283
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        push {r11}
        ldr r11, =268453021
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        push {r11}
        ldr r11, =268457390
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        push {r11}
        ldr r11, =268466128
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =89
        ldr r0, =268435546
        ldr r1, =268439915
        ldr r2, =268444284
        ldr r3, =268448653
        ldr r4, =268453022
        ldr r5, =268457391
        ldr r12, =268461760
        ldr lr, =268466129
        ldr r3, =100
        ldr r2, =7
        msr cpsr_f, #0xA0000000
        DIVU r2, r3, r2
        b .Lpk90
        .ltorg
.Lpk90:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100090
        push {r11}
        ldr r11, =14
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        push {r11}
        ldr r11, =268435546
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        push {r11}
        ldr r11, =268439915
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        push {r11}
        ldr r11, =268453022
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        push {r11}
        ldr r11, =268457391
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        push {r11}
        ldr r11, =268461760
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        push {r11}
        ldr r11, =268466129
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =90
        ldr r0, =268435547
        ldr r1, =268439916
        ldr r2, =268444285
        ldr r3, =268448654
        ldr r4, =268453023
        ldr r5, =268457392
        ldr r12, =268461761
        ldr lr, =268466130
        ldr r12, =54000000
        ldr lr, =1000
        msr cpsr_f, #0xA0000000
        DIVU r4, r12, lr
        b .Lpk91
        .ltorg
.Lpk91:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100091
        push {r11}
        ldr r11, =54000
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =91
        push {r11}
        ldr r11, =268435547
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =91
        push {r11}
        ldr r11, =268439916
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =91
        push {r11}
        ldr r11, =268444285
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =91
        push {r11}
        ldr r11, =268448654
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =91
        push {r11}
        ldr r11, =268457392
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =91
        ldr r0, =268435548
        ldr r1, =268439917
        ldr r2, =268444286
        ldr r3, =268448655
        ldr r4, =268453024
        ldr r5, =268457393
        ldr r12, =268461762
        ldr lr, =268466131
        ldr r0, =4294967295
        ldr r2, =54
        msr cpsr_f, #0xA0000000
        DIVU r12, r0, r2
        b .Lpk92
        .ltorg
.Lpk92:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100092
        push {r11}
        ldr r11, =79536431
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =92
        push {r11}
        ldr r11, =268439917
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =92
        push {r11}
        ldr r11, =268448655
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =92
        push {r11}
        ldr r11, =268453024
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =92
        push {r11}
        ldr r11, =268457393
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =92
        push {r11}
        ldr r11, =268466131
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =92
        ldr r0, =268435549
        ldr r1, =268439918
        ldr r2, =268444287
        ldr r3, =268448656
        ldr r4, =268453025
        ldr r5, =268457394
        ldr r12, =268461763
        ldr lr, =268466132
        ldr r3, =396000000
        ldr r5, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r5, r3, r5
        b .Lpk93
        .ltorg
.Lpk93:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100093
        push {r11}
        ldr r11, =396
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        push {r11}
        ldr r11, =268435549
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        push {r11}
        ldr r11, =268439918
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        push {r11}
        ldr r11, =268444287
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        push {r11}
        ldr r11, =268453025
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        push {r11}
        ldr r11, =268461763
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        push {r11}
        ldr r11, =268466132
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =93
        ldr r0, =268435550
        ldr r1, =268439919
        ldr r2, =268444288
        ldr r3, =268448657
        ldr r4, =268453026
        ldr r5, =268457395
        ldr r12, =268461764
        ldr lr, =268466133
        ldr r4, =5
        ldr r5, =0
        msr cpsr_f, #0xA0000000
        DIVU lr, r4, r5
        b .Lpk94
        .ltorg
.Lpk94:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100094
        push {r11}
        ldr r11, =0
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =94
        push {r11}
        ldr r11, =268435550
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =94
        push {r11}
        ldr r11, =268439919
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =94
        push {r11}
        ldr r11, =268444288
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =94
        push {r11}
        ldr r11, =268448657
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =94
        push {r11}
        ldr r11, =268461764
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =94
        ldr r0, =268435551
        ldr r1, =268439920
        ldr r2, =268444289
        ldr r3, =268448658
        ldr r4, =268453027
        ldr r5, =268457396
        ldr r12, =268461765
        ldr lr, =268466134
        ldr r2, =2147483648
        ldr r4, =3
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, r4
        b .Lpk95
        .ltorg
.Lpk95:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100095
        push {r11}
        ldr r11, =715827882
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =95
        push {r11}
        ldr r11, =268435551
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =95
        push {r11}
        ldr r11, =268448658
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =95
        push {r11}
        ldr r11, =268457396
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =95
        push {r11}
        ldr r11, =268461765
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =95
        push {r11}
        ldr r11, =268466134
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =95
        ldr r0, =268435552
        ldr r1, =268439921
        ldr r2, =268444290
        ldr r3, =268448659
        ldr r4, =268453028
        ldr r5, =268457397
        ldr r12, =268461766
        ldr lr, =268466135
        ldr r3, =7
        ldr r4, =9
        msr cpsr_f, #0xA0000000
        DIVU r3, r3, r4
        b .Lpk96
        .ltorg
.Lpk96:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100096
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        push {r11}
        ldr r11, =268435552
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        push {r11}
        ldr r11, =268439921
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        push {r11}
        ldr r11, =268444290
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        push {r11}
        ldr r11, =268457397
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        push {r11}
        ldr r11, =268461766
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        push {r11}
        ldr r11, =268466135
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =96
        ldr r0, =268435553
        ldr r1, =268439922
        ldr r2, =268444291
        ldr r3, =268448660
        ldr r4, =268453029
        ldr r5, =268457398
        ldr r12, =268461767
        ldr lr, =268466136
        ldr r3, =4294967295
        ldr lr, =1
        msr cpsr_f, #0xA0000000
        DIVU r5, r3, lr
        b .Lpk97
        .ltorg
.Lpk97:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100097
        push {r11}
        ldr r11, =4294967295
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =97
        push {r11}
        ldr r11, =268435553
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =97
        push {r11}
        ldr r11, =268439922
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =97
        push {r11}
        ldr r11, =268444291
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =97
        push {r11}
        ldr r11, =268453029
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =97
        push {r11}
        ldr r11, =268461767
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =97
        ldr r0, =268435554
        ldr r1, =268439923
        ldr r2, =268444292
        ldr r3, =268448661
        ldr r4, =268453030
        ldr r5, =268457399
        ldr r12, =268461768
        ldr lr, =268466137
        ldr r1, =4294967295
        ldr r4, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU lr, r1, r4
        b .Lpk98
        .ltorg
.Lpk98:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100098
        push {r11}
        ldr r11, =1
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =98
        push {r11}
        ldr r11, =268435554
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =98
        push {r11}
        ldr r11, =268444292
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =98
        push {r11}
        ldr r11, =268448661
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =98
        push {r11}
        ldr r11, =268457399
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =98
        push {r11}
        ldr r11, =268461768
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =98
        ldr r0, =268435555
        ldr r1, =268439924
        ldr r2, =268444293
        ldr r3, =268448662
        ldr r4, =268453031
        ldr r5, =268457400
        ldr r12, =268461769
        ldr lr, =268466138
        ldr r5, =123456789
        ldr r1, =65536
        msr cpsr_f, #0xA0000000
        DIVU lr, r5, r1
        b .Lpk99
        .ltorg
.Lpk99:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100099
        push {r11}
        ldr r11, =1883
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =99
        push {r11}
        ldr r11, =268435555
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =99
        push {r11}
        ldr r11, =268444293
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =99
        push {r11}
        ldr r11, =268448662
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =99
        push {r11}
        ldr r11, =268453031
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =99
        push {r11}
        ldr r11, =268461769
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =99
        ldr r0, =268435556
        ldr r1, =268439925
        ldr r2, =268444294
        ldr r3, =268448663
        ldr r4, =268453032
        ldr r5, =268457401
        ldr r12, =268461770
        ldr lr, =268466139
        ldr r4, =100
        ldr r1, =7
        msr cpsr_f, #0xA0000000
        DIVU r2, r4, r1
        b .Lpk100
        .ltorg
.Lpk100:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100100
        push {r11}
        ldr r11, =14
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =100
        push {r11}
        ldr r11, =268435556
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =100
        push {r11}
        ldr r11, =268448663
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =100
        push {r11}
        ldr r11, =268457401
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =100
        push {r11}
        ldr r11, =268461770
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =100
        push {r11}
        ldr r11, =268466139
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =100
        ldr r0, =268435557
        ldr r1, =268439926
        ldr r2, =268444295
        ldr r3, =268448664
        ldr r4, =268453033
        ldr r5, =268457402
        ldr r12, =268461771
        ldr lr, =268466140
        ldr r1, =54000000
        ldr lr, =1000
        msr cpsr_f, #0xA0000000
        DIVU r2, r1, lr
        b .Lpk101
        .ltorg
.Lpk101:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100101
        push {r11}
        ldr r11, =54000
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =101
        push {r11}
        ldr r11, =268435557
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =101
        push {r11}
        ldr r11, =268448664
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =101
        push {r11}
        ldr r11, =268453033
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =101
        push {r11}
        ldr r11, =268457402
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =101
        push {r11}
        ldr r11, =268461771
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =101
        ldr r0, =268435558
        ldr r1, =268439927
        ldr r2, =268444296
        ldr r3, =268448665
        ldr r4, =268453034
        ldr r5, =268457403
        ldr r12, =268461772
        ldr lr, =268466141
        ldr r3, =4294967295
        ldr r12, =54
        msr cpsr_f, #0xA0000000
        DIVU r2, r3, r12
        b .Lpk102
        .ltorg
.Lpk102:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100102
        push {r11}
        ldr r11, =79536431
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =102
        push {r11}
        ldr r11, =268435558
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =102
        push {r11}
        ldr r11, =268439927
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =102
        push {r11}
        ldr r11, =268453034
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =102
        push {r11}
        ldr r11, =268457403
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =102
        push {r11}
        ldr r11, =268466141
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =102
        ldr r0, =268435559
        ldr r1, =268439928
        ldr r2, =268444297
        ldr r3, =268448666
        ldr r4, =268453035
        ldr r5, =268457404
        ldr r12, =268461773
        ldr lr, =268466142
        ldr r4, =396000000
        ldr r2, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r3, r4, r2
        b .Lpk103
        .ltorg
.Lpk103:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100103
        push {r11}
        ldr r11, =396
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =103
        push {r11}
        ldr r11, =268435559
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =103
        push {r11}
        ldr r11, =268439928
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =103
        push {r11}
        ldr r11, =268457404
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =103
        push {r11}
        ldr r11, =268461773
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =103
        push {r11}
        ldr r11, =268466142
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =103
        ldr r0, =268435560
        ldr r1, =268439929
        ldr r2, =268444298
        ldr r3, =268448667
        ldr r4, =268453036
        ldr r5, =268457405
        ldr r12, =268461774
        ldr lr, =268466143
        ldr r12, =5
        ldr r2, =0
        msr cpsr_f, #0xA0000000
        DIVU r1, r12, r2
        b .Lpk104
        .ltorg
.Lpk104:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100104
        push {r11}
        ldr r11, =0
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =104
        push {r11}
        ldr r11, =268435560
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =104
        push {r11}
        ldr r11, =268448667
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =104
        push {r11}
        ldr r11, =268453036
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =104
        push {r11}
        ldr r11, =268457405
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =104
        push {r11}
        ldr r11, =268466143
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =104
        ldr r0, =268435561
        ldr r1, =268439930
        ldr r2, =268444299
        ldr r3, =268448668
        ldr r4, =268453037
        ldr r5, =268457406
        ldr r12, =268461775
        ldr lr, =268466144
        ldr r5, =2147483648
        ldr r3, =3
        msr cpsr_f, #0xA0000000
        DIVU lr, r5, r3
        b .Lpk105
        .ltorg
.Lpk105:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100105
        push {r11}
        ldr r11, =715827882
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =105
        push {r11}
        ldr r11, =268435561
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =105
        push {r11}
        ldr r11, =268439930
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =105
        push {r11}
        ldr r11, =268444299
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =105
        push {r11}
        ldr r11, =268453037
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =105
        push {r11}
        ldr r11, =268461775
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =105
        ldr r0, =268435562
        ldr r1, =268439931
        ldr r2, =268444300
        ldr r3, =268448669
        ldr r4, =268453038
        ldr r5, =268457407
        ldr r12, =268461776
        ldr lr, =268466145
        ldr lr, =7
        ldr r3, =9
        msr cpsr_f, #0xA0000000
        DIVU r3, lr, r3
        b .Lpk106
        .ltorg
.Lpk106:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100106
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        push {r11}
        ldr r11, =268435562
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        push {r11}
        ldr r11, =268439931
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        push {r11}
        ldr r11, =268444300
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        push {r11}
        ldr r11, =268453038
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        push {r11}
        ldr r11, =268457407
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        push {r11}
        ldr r11, =268461776
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =106
        ldr r0, =268435563
        ldr r1, =268439932
        ldr r2, =268444301
        ldr r3, =268448670
        ldr r4, =268453039
        ldr r5, =268457408
        ldr r12, =268461777
        ldr lr, =268466146
        ldr r5, =4294967295
        ldr r4, =1
        msr cpsr_f, #0xA0000000
        DIVU r5, r5, r4
        b .Lpk107
        .ltorg
.Lpk107:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100107
        push {r11}
        ldr r11, =4294967295
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        push {r11}
        ldr r11, =268435563
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        push {r11}
        ldr r11, =268439932
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        push {r11}
        ldr r11, =268444301
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        push {r11}
        ldr r11, =268448670
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        push {r11}
        ldr r11, =268461777
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        push {r11}
        ldr r11, =268466146
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =107
        ldr r0, =268435564
        ldr r1, =268439933
        ldr r2, =268444302
        ldr r3, =268448671
        ldr r4, =268453040
        ldr r5, =268457409
        ldr r12, =268461778
        ldr lr, =268466147
        ldr r2, =4294967295
        ldr r0, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r4, r2, r0
        b .Lpk108
        .ltorg
.Lpk108:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100108
        push {r11}
        ldr r11, =1
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =108
        push {r11}
        ldr r11, =268439933
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =108
        push {r11}
        ldr r11, =268448671
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =108
        push {r11}
        ldr r11, =268457409
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =108
        push {r11}
        ldr r11, =268461778
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =108
        push {r11}
        ldr r11, =268466147
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =108
        ldr r0, =268435565
        ldr r1, =268439934
        ldr r2, =268444303
        ldr r3, =268448672
        ldr r4, =268453041
        ldr r5, =268457410
        ldr r12, =268461779
        ldr lr, =268466148
        ldr r3, =123456789
        ldr r2, =65536
        msr cpsr_f, #0xA0000000
        DIVU lr, r3, r2
        b .Lpk109
        .ltorg
.Lpk109:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100109
        push {r11}
        ldr r11, =1883
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =109
        push {r11}
        ldr r11, =268435565
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =109
        push {r11}
        ldr r11, =268439934
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =109
        push {r11}
        ldr r11, =268453041
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =109
        push {r11}
        ldr r11, =268457410
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =109
        push {r11}
        ldr r11, =268461779
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =109
        ldr r0, =268435566
        ldr r1, =268439935
        ldr r2, =268444304
        ldr r3, =268448673
        ldr r4, =268453042
        ldr r5, =268457411
        ldr r12, =268461780
        ldr lr, =268466149
        ldr r3, =100
        ldr r5, =7
        msr cpsr_f, #0xA0000000
        DIVU lr, r3, r5
        b .Lpk110
        .ltorg
.Lpk110:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100110
        push {r11}
        ldr r11, =14
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =110
        push {r11}
        ldr r11, =268435566
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =110
        push {r11}
        ldr r11, =268439935
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =110
        push {r11}
        ldr r11, =268444304
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =110
        push {r11}
        ldr r11, =268453042
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =110
        push {r11}
        ldr r11, =268461780
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =110
        ldr r0, =268435567
        ldr r1, =268439936
        ldr r2, =268444305
        ldr r3, =268448674
        ldr r4, =268453043
        ldr r5, =268457412
        ldr r12, =268461781
        ldr lr, =268466150
        ldr r0, =54000000
        ldr r5, =1000
        msr cpsr_f, #0xA0000000
        DIVU lr, r0, r5
        b .Lpk111
        .ltorg
.Lpk111:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100111
        push {r11}
        ldr r11, =54000
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =111
        push {r11}
        ldr r11, =268439936
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =111
        push {r11}
        ldr r11, =268444305
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =111
        push {r11}
        ldr r11, =268448674
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =111
        push {r11}
        ldr r11, =268453043
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =111
        push {r11}
        ldr r11, =268461781
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =111
        ldr r0, =268435568
        ldr r1, =268439937
        ldr r2, =268444306
        ldr r3, =268448675
        ldr r4, =268453044
        ldr r5, =268457413
        ldr r12, =268461782
        ldr lr, =268466151
        ldr r2, =4294967295
        ldr r0, =54
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, r0
        b .Lpk112
        .ltorg
.Lpk112:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100112
        push {r11}
        ldr r11, =79536431
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =112
        push {r11}
        ldr r11, =268448675
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =112
        push {r11}
        ldr r11, =268453044
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =112
        push {r11}
        ldr r11, =268457413
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =112
        push {r11}
        ldr r11, =268461782
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =112
        push {r11}
        ldr r11, =268466151
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =112
        ldr r0, =268435569
        ldr r1, =268439938
        ldr r2, =268444307
        ldr r3, =268448676
        ldr r4, =268453045
        ldr r5, =268457414
        ldr r12, =268461783
        ldr lr, =268466152
        ldr r2, =396000000
        ldr r5, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, r5
        b .Lpk113
        .ltorg
.Lpk113:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100113
        push {r11}
        ldr r11, =396
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =113
        push {r11}
        ldr r11, =268435569
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =113
        push {r11}
        ldr r11, =268448676
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =113
        push {r11}
        ldr r11, =268453045
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =113
        push {r11}
        ldr r11, =268461783
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =113
        push {r11}
        ldr r11, =268466152
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =113
        ldr r0, =268435570
        ldr r1, =268439939
        ldr r2, =268444308
        ldr r3, =268448677
        ldr r4, =268453046
        ldr r5, =268457415
        ldr r12, =268461784
        ldr lr, =268466153
        ldr r3, =5
        ldr r5, =0
        msr cpsr_f, #0xA0000000
        DIVU r12, r3, r5
        b .Lpk114
        .ltorg
.Lpk114:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100114
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =114
        push {r11}
        ldr r11, =268435570
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =114
        push {r11}
        ldr r11, =268439939
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =114
        push {r11}
        ldr r11, =268444308
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =114
        push {r11}
        ldr r11, =268453046
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =114
        push {r11}
        ldr r11, =268466153
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =114
        ldr r0, =268435571
        ldr r1, =268439940
        ldr r2, =268444309
        ldr r3, =268448678
        ldr r4, =268453047
        ldr r5, =268457416
        ldr r12, =268461785
        ldr lr, =268466154
        ldr r0, =2147483648
        ldr lr, =3
        msr cpsr_f, #0xA0000000
        DIVU r1, r0, lr
        b .Lpk115
        .ltorg
.Lpk115:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100115
        push {r11}
        ldr r11, =715827882
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =115
        push {r11}
        ldr r11, =268444309
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =115
        push {r11}
        ldr r11, =268448678
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =115
        push {r11}
        ldr r11, =268453047
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =115
        push {r11}
        ldr r11, =268457416
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =115
        push {r11}
        ldr r11, =268461785
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =115
        ldr r0, =268435572
        ldr r1, =268439941
        ldr r2, =268444310
        ldr r3, =268448679
        ldr r4, =268453048
        ldr r5, =268457417
        ldr r12, =268461786
        ldr lr, =268466155
        ldr r1, =7
        ldr r0, =9
        msr cpsr_f, #0xA0000000
        DIVU lr, r1, r0
        b .Lpk116
        .ltorg
.Lpk116:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100116
        push {r11}
        ldr r11, =0
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =116
        push {r11}
        ldr r11, =268444310
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =116
        push {r11}
        ldr r11, =268448679
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =116
        push {r11}
        ldr r11, =268453048
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =116
        push {r11}
        ldr r11, =268457417
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =116
        push {r11}
        ldr r11, =268461786
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =116
        ldr r0, =268435573
        ldr r1, =268439942
        ldr r2, =268444311
        ldr r3, =268448680
        ldr r4, =268453049
        ldr r5, =268457418
        ldr r12, =268461787
        ldr lr, =268466156
        ldr r5, =4294967295
        ldr r0, =1
        msr cpsr_f, #0xA0000000
        DIVU r1, r5, r0
        b .Lpk117
        .ltorg
.Lpk117:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100117
        push {r11}
        ldr r11, =4294967295
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =117
        push {r11}
        ldr r11, =268444311
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =117
        push {r11}
        ldr r11, =268448680
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =117
        push {r11}
        ldr r11, =268453049
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =117
        push {r11}
        ldr r11, =268461787
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =117
        push {r11}
        ldr r11, =268466156
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =117
        ldr r0, =268435574
        ldr r1, =268439943
        ldr r2, =268444312
        ldr r3, =268448681
        ldr r4, =268453050
        ldr r5, =268457419
        ldr r12, =268461788
        ldr lr, =268466157
        ldr lr, =4294967295
        ldr r4, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r2, lr, r4
        b .Lpk118
        .ltorg
.Lpk118:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100118
        push {r11}
        ldr r11, =1
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =118
        push {r11}
        ldr r11, =268435574
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =118
        push {r11}
        ldr r11, =268439943
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =118
        push {r11}
        ldr r11, =268448681
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =118
        push {r11}
        ldr r11, =268457419
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =118
        push {r11}
        ldr r11, =268461788
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =118
        ldr r0, =268435575
        ldr r1, =268439944
        ldr r2, =268444313
        ldr r3, =268448682
        ldr r4, =268453051
        ldr r5, =268457420
        ldr r12, =268461789
        ldr lr, =268466158
        ldr r3, =123456789
        ldr r0, =65536
        msr cpsr_f, #0xA0000000
        DIVU r1, r3, r0
        b .Lpk119
        .ltorg
.Lpk119:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100119
        push {r11}
        ldr r11, =1883
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =119
        push {r11}
        ldr r11, =268444313
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =119
        push {r11}
        ldr r11, =268453051
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =119
        push {r11}
        ldr r11, =268457420
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =119
        push {r11}
        ldr r11, =268461789
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =119
        push {r11}
        ldr r11, =268466158
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =119
        ldr r0, =268435576
        ldr r1, =268439945
        ldr r2, =268444314
        ldr r3, =268448683
        ldr r4, =268453052
        ldr r5, =268457421
        ldr r12, =268461790
        ldr lr, =268466159
        ldr r1, =100
        ldr r2, =7
        msr cpsr_f, #0xA0000000
        DIVU r2, r1, r2
        b .Lpk120
        .ltorg
.Lpk120:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100120
        push {r11}
        ldr r11, =14
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        push {r11}
        ldr r11, =268435576
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        push {r11}
        ldr r11, =268448683
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        push {r11}
        ldr r11, =268453052
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        push {r11}
        ldr r11, =268457421
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        push {r11}
        ldr r11, =268461790
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        push {r11}
        ldr r11, =268466159
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =120
        ldr r0, =268435577
        ldr r1, =268439946
        ldr r2, =268444315
        ldr r3, =268448684
        ldr r4, =268453053
        ldr r5, =268457422
        ldr r12, =268461791
        ldr lr, =268466160
        ldr lr, =54000000
        ldr r12, =1000
        msr cpsr_f, #0xA0000000
        DIVU r1, lr, r12
        b .Lpk121
        .ltorg
.Lpk121:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100121
        push {r11}
        ldr r11, =54000
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =121
        push {r11}
        ldr r11, =268435577
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =121
        push {r11}
        ldr r11, =268444315
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =121
        push {r11}
        ldr r11, =268448684
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =121
        push {r11}
        ldr r11, =268453053
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =121
        push {r11}
        ldr r11, =268457422
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =121
        ldr r0, =268435578
        ldr r1, =268439947
        ldr r2, =268444316
        ldr r3, =268448685
        ldr r4, =268453054
        ldr r5, =268457423
        ldr r12, =268461792
        ldr lr, =268466161
        ldr r4, =4294967295
        ldr r2, =54
        msr cpsr_f, #0xA0000000
        DIVU r0, r4, r2
        b .Lpk122
        .ltorg
.Lpk122:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100122
        push {r11}
        ldr r11, =79536431
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =122
        push {r11}
        ldr r11, =268439947
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =122
        push {r11}
        ldr r11, =268448685
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =122
        push {r11}
        ldr r11, =268457423
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =122
        push {r11}
        ldr r11, =268461792
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =122
        push {r11}
        ldr r11, =268466161
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =122
        ldr r0, =268435579
        ldr r1, =268439948
        ldr r2, =268444317
        ldr r3, =268448686
        ldr r4, =268453055
        ldr r5, =268457424
        ldr r12, =268461793
        ldr lr, =268466162
        ldr r1, =396000000
        ldr r3, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r5, r1, r3
        b .Lpk123
        .ltorg
.Lpk123:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100123
        push {r11}
        ldr r11, =396
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =123
        push {r11}
        ldr r11, =268435579
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =123
        push {r11}
        ldr r11, =268444317
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =123
        push {r11}
        ldr r11, =268453055
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =123
        push {r11}
        ldr r11, =268461793
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =123
        push {r11}
        ldr r11, =268466162
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =123
        ldr r0, =268435580
        ldr r1, =268439949
        ldr r2, =268444318
        ldr r3, =268448687
        ldr r4, =268453056
        ldr r5, =268457425
        ldr r12, =268461794
        ldr lr, =268466163
        ldr r1, =5
        ldr r2, =0
        msr cpsr_f, #0xA0000000
        DIVU r5, r1, r2
        b .Lpk124
        .ltorg
.Lpk124:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100124
        push {r11}
        ldr r11, =0
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =124
        push {r11}
        ldr r11, =268435580
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =124
        push {r11}
        ldr r11, =268448687
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =124
        push {r11}
        ldr r11, =268453056
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =124
        push {r11}
        ldr r11, =268461794
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =124
        push {r11}
        ldr r11, =268466163
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =124
        ldr r0, =268435581
        ldr r1, =268439950
        ldr r2, =268444319
        ldr r3, =268448688
        ldr r4, =268453057
        ldr r5, =268457426
        ldr r12, =268461795
        ldr lr, =268466164
        ldr lr, =2147483648
        ldr r12, =3
        msr cpsr_f, #0xA0000000
        DIVU r2, lr, r12
        b .Lpk125
        .ltorg
.Lpk125:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100125
        push {r11}
        ldr r11, =715827882
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =125
        push {r11}
        ldr r11, =268435581
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =125
        push {r11}
        ldr r11, =268439950
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =125
        push {r11}
        ldr r11, =268448688
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =125
        push {r11}
        ldr r11, =268453057
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =125
        push {r11}
        ldr r11, =268457426
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =125
        ldr r0, =268435582
        ldr r1, =268439951
        ldr r2, =268444320
        ldr r3, =268448689
        ldr r4, =268453058
        ldr r5, =268457427
        ldr r12, =268461796
        ldr lr, =268466165
        ldr r5, =7
        ldr r1, =9
        msr cpsr_f, #0xA0000000
        DIVU r12, r5, r1
        b .Lpk126
        .ltorg
.Lpk126:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100126
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =126
        push {r11}
        ldr r11, =268435582
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =126
        push {r11}
        ldr r11, =268444320
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =126
        push {r11}
        ldr r11, =268448689
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =126
        push {r11}
        ldr r11, =268453058
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =126
        push {r11}
        ldr r11, =268466165
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =126
        ldr r0, =268435583
        ldr r1, =268439952
        ldr r2, =268444321
        ldr r3, =268448690
        ldr r4, =268453059
        ldr r5, =268457428
        ldr r12, =268461797
        ldr lr, =268466166
        ldr r1, =4294967295
        ldr r2, =1
        msr cpsr_f, #0xA0000000
        DIVU lr, r1, r2
        b .Lpk127
        .ltorg
.Lpk127:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100127
        push {r11}
        ldr r11, =4294967295
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =127
        push {r11}
        ldr r11, =268435583
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =127
        push {r11}
        ldr r11, =268448690
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =127
        push {r11}
        ldr r11, =268453059
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =127
        push {r11}
        ldr r11, =268457428
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =127
        push {r11}
        ldr r11, =268461797
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =127
        ldr r0, =268435584
        ldr r1, =268439953
        ldr r2, =268444322
        ldr r3, =268448691
        ldr r4, =268453060
        ldr r5, =268457429
        ldr r12, =268461798
        ldr lr, =268466167
        ldr r1, =4294967295
        ldr r3, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r1, r1, r3
        b .Lpk128
        .ltorg
.Lpk128:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100128
        push {r11}
        ldr r11, =1
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        push {r11}
        ldr r11, =268435584
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        push {r11}
        ldr r11, =268444322
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        push {r11}
        ldr r11, =268453060
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        push {r11}
        ldr r11, =268457429
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        push {r11}
        ldr r11, =268461798
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        push {r11}
        ldr r11, =268466167
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =128
        ldr r0, =268435585
        ldr r1, =268439954
        ldr r2, =268444323
        ldr r3, =268448692
        ldr r4, =268453061
        ldr r5, =268457430
        ldr r12, =268461799
        ldr lr, =268466168
        ldr lr, =123456789
        ldr r2, =65536
        msr cpsr_f, #0xA0000000
        DIVU r2, lr, r2
        b .Lpk129
        .ltorg
.Lpk129:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100129
        push {r11}
        ldr r11, =1883
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        push {r11}
        ldr r11, =268435585
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        push {r11}
        ldr r11, =268439954
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        push {r11}
        ldr r11, =268448692
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        push {r11}
        ldr r11, =268453061
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        push {r11}
        ldr r11, =268457430
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        push {r11}
        ldr r11, =268461799
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =129
        ldr r0, =268435586
        ldr r1, =268439955
        ldr r2, =268444324
        ldr r3, =268448693
        ldr r4, =268453062
        ldr r5, =268457431
        ldr r12, =268461800
        ldr lr, =268466169
        ldr r1, =100
        ldr r2, =7
        msr cpsr_f, #0xA0000000
        DIVU r12, r1, r2
        b .Lpk130
        .ltorg
.Lpk130:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100130
        push {r11}
        ldr r11, =14
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =130
        push {r11}
        ldr r11, =268435586
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =130
        push {r11}
        ldr r11, =268448693
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =130
        push {r11}
        ldr r11, =268453062
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =130
        push {r11}
        ldr r11, =268457431
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =130
        push {r11}
        ldr r11, =268466169
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =130
        ldr r0, =268435587
        ldr r1, =268439956
        ldr r2, =268444325
        ldr r3, =268448694
        ldr r4, =268453063
        ldr r5, =268457432
        ldr r12, =268461801
        ldr lr, =268466170
        ldr r2, =54000000
        ldr r5, =1000
        msr cpsr_f, #0xA0000000
        DIVU r5, r2, r5
        b .Lpk131
        .ltorg
.Lpk131:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100131
        push {r11}
        ldr r11, =54000
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        push {r11}
        ldr r11, =268435587
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        push {r11}
        ldr r11, =268439956
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        push {r11}
        ldr r11, =268448694
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        push {r11}
        ldr r11, =268453063
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        push {r11}
        ldr r11, =268461801
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        push {r11}
        ldr r11, =268466170
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =131
        ldr r0, =268435588
        ldr r1, =268439957
        ldr r2, =268444326
        ldr r3, =268448695
        ldr r4, =268453064
        ldr r5, =268457433
        ldr r12, =268461802
        ldr lr, =268466171
        ldr r12, =4294967295
        ldr r2, =54
        msr cpsr_f, #0xA0000000
        DIVU r4, r12, r2
        b .Lpk132
        .ltorg
.Lpk132:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100132
        push {r11}
        ldr r11, =79536431
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =132
        push {r11}
        ldr r11, =268435588
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =132
        push {r11}
        ldr r11, =268439957
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =132
        push {r11}
        ldr r11, =268448695
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =132
        push {r11}
        ldr r11, =268457433
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =132
        push {r11}
        ldr r11, =268466171
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =132
        ldr r0, =268435589
        ldr r1, =268439958
        ldr r2, =268444327
        ldr r3, =268448696
        ldr r4, =268453065
        ldr r5, =268457434
        ldr r12, =268461803
        ldr lr, =268466172
        ldr lr, =396000000
        ldr r5, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r4, lr, r5
        b .Lpk133
        .ltorg
.Lpk133:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100133
        push {r11}
        ldr r11, =396
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =133
        push {r11}
        ldr r11, =268435589
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =133
        push {r11}
        ldr r11, =268439958
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =133
        push {r11}
        ldr r11, =268444327
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =133
        push {r11}
        ldr r11, =268448696
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =133
        push {r11}
        ldr r11, =268461803
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =133
        ldr r0, =268435590
        ldr r1, =268439959
        ldr r2, =268444328
        ldr r3, =268448697
        ldr r4, =268453066
        ldr r5, =268457435
        ldr r12, =268461804
        ldr lr, =268466173
        ldr r1, =5
        ldr lr, =0
        msr cpsr_f, #0xA0000000
        DIVU r3, r1, lr
        b .Lpk134
        .ltorg
.Lpk134:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100134
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =134
        push {r11}
        ldr r11, =268435590
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =134
        push {r11}
        ldr r11, =268444328
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =134
        push {r11}
        ldr r11, =268453066
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =134
        push {r11}
        ldr r11, =268457435
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =134
        push {r11}
        ldr r11, =268461804
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =134
        ldr r0, =268435591
        ldr r1, =268439960
        ldr r2, =268444329
        ldr r3, =268448698
        ldr r4, =268453067
        ldr r5, =268457436
        ldr r12, =268461805
        ldr lr, =268466174
        ldr r1, =2147483648
        ldr r4, =3
        msr cpsr_f, #0xA0000000
        DIVU r5, r1, r4
        b .Lpk135
        .ltorg
.Lpk135:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100135
        push {r11}
        ldr r11, =715827882
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =135
        push {r11}
        ldr r11, =268435591
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =135
        push {r11}
        ldr r11, =268444329
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =135
        push {r11}
        ldr r11, =268448698
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =135
        push {r11}
        ldr r11, =268461805
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =135
        push {r11}
        ldr r11, =268466174
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =135
        ldr r0, =268435592
        ldr r1, =268439961
        ldr r2, =268444330
        ldr r3, =268448699
        ldr r4, =268453068
        ldr r5, =268457437
        ldr r12, =268461806
        ldr lr, =268466175
        ldr r3, =7
        ldr r0, =9
        msr cpsr_f, #0xA0000000
        DIVU r0, r3, r0
        b .Lpk136
        .ltorg
.Lpk136:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100136
        push {r11}
        ldr r11, =0
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        push {r11}
        ldr r11, =268439961
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        push {r11}
        ldr r11, =268444330
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        push {r11}
        ldr r11, =268453068
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        push {r11}
        ldr r11, =268457437
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        push {r11}
        ldr r11, =268461806
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        push {r11}
        ldr r11, =268466175
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =136
        ldr r0, =268435593
        ldr r1, =268439962
        ldr r2, =268444331
        ldr r3, =268448700
        ldr r4, =268453069
        ldr r5, =268457438
        ldr r12, =268461807
        ldr lr, =268466176
        ldr r1, =4294967295
        ldr r4, =1
        msr cpsr_f, #0xA0000000
        DIVU r0, r1, r4
        b .Lpk137
        .ltorg
.Lpk137:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100137
        push {r11}
        ldr r11, =4294967295
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =137
        push {r11}
        ldr r11, =268444331
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =137
        push {r11}
        ldr r11, =268448700
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =137
        push {r11}
        ldr r11, =268457438
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =137
        push {r11}
        ldr r11, =268461807
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =137
        push {r11}
        ldr r11, =268466176
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =137
        ldr r0, =268435594
        ldr r1, =268439963
        ldr r2, =268444332
        ldr r3, =268448701
        ldr r4, =268453070
        ldr r5, =268457439
        ldr r12, =268461808
        ldr lr, =268466177
        ldr r5, =4294967295
        ldr r0, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r5, r5, r0
        b .Lpk138
        .ltorg
.Lpk138:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100138
        push {r11}
        ldr r11, =1
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        push {r11}
        ldr r11, =268439963
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        push {r11}
        ldr r11, =268444332
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        push {r11}
        ldr r11, =268448701
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        push {r11}
        ldr r11, =268453070
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        push {r11}
        ldr r11, =268461808
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        push {r11}
        ldr r11, =268466177
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =138
        ldr r0, =268435595
        ldr r1, =268439964
        ldr r2, =268444333
        ldr r3, =268448702
        ldr r4, =268453071
        ldr r5, =268457440
        ldr r12, =268461809
        ldr lr, =268466178
        ldr r12, =123456789
        ldr lr, =65536
        msr cpsr_f, #0xA0000000
        DIVU lr, r12, lr
        b .Lpk139
        .ltorg
.Lpk139:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100139
        push {r11}
        ldr r11, =1883
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        push {r11}
        ldr r11, =268435595
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        push {r11}
        ldr r11, =268439964
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        push {r11}
        ldr r11, =268444333
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        push {r11}
        ldr r11, =268448702
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        push {r11}
        ldr r11, =268453071
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        push {r11}
        ldr r11, =268457440
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =139
        ldr r0, =268435596
        ldr r1, =268439965
        ldr r2, =268444334
        ldr r3, =268448703
        ldr r4, =268453072
        ldr r5, =268457441
        ldr r12, =268461810
        ldr lr, =268466179
        ldr r4, =100
        ldr r2, =7
        msr cpsr_f, #0xA0000000
        DIVU r2, r4, r2
        b .Lpk140
        .ltorg
.Lpk140:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100140
        push {r11}
        ldr r11, =14
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        push {r11}
        ldr r11, =268435596
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        push {r11}
        ldr r11, =268439965
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        push {r11}
        ldr r11, =268448703
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        push {r11}
        ldr r11, =268457441
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        push {r11}
        ldr r11, =268461810
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        push {r11}
        ldr r11, =268466179
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =140
        ldr r0, =268435597
        ldr r1, =268439966
        ldr r2, =268444335
        ldr r3, =268448704
        ldr r4, =268453073
        ldr r5, =268457442
        ldr r12, =268461811
        ldr lr, =268466180
        ldr r3, =54000000
        ldr r2, =1000
        msr cpsr_f, #0xA0000000
        DIVU r12, r3, r2
        b .Lpk141
        .ltorg
.Lpk141:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100141
        push {r11}
        ldr r11, =54000
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =141
        push {r11}
        ldr r11, =268435597
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =141
        push {r11}
        ldr r11, =268439966
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =141
        push {r11}
        ldr r11, =268453073
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =141
        push {r11}
        ldr r11, =268457442
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =141
        push {r11}
        ldr r11, =268466180
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =141
        ldr r0, =268435598
        ldr r1, =268439967
        ldr r2, =268444336
        ldr r3, =268448705
        ldr r4, =268453074
        ldr r5, =268457443
        ldr r12, =268461812
        ldr lr, =268466181
        ldr r3, =4294967295
        ldr lr, =54
        msr cpsr_f, #0xA0000000
        DIVU lr, r3, lr
        b .Lpk142
        .ltorg
.Lpk142:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100142
        push {r11}
        ldr r11, =79536431
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        push {r11}
        ldr r11, =268435598
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        push {r11}
        ldr r11, =268439967
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        push {r11}
        ldr r11, =268444336
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        push {r11}
        ldr r11, =268453074
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        push {r11}
        ldr r11, =268457443
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        push {r11}
        ldr r11, =268461812
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =142
        ldr r0, =268435599
        ldr r1, =268439968
        ldr r2, =268444337
        ldr r3, =268448706
        ldr r4, =268453075
        ldr r5, =268457444
        ldr r12, =268461813
        ldr lr, =268466182
        ldr r0, =396000000
        ldr lr, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r3, r0, lr
        b .Lpk143
        .ltorg
.Lpk143:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100143
        push {r11}
        ldr r11, =396
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =143
        push {r11}
        ldr r11, =268439968
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =143
        push {r11}
        ldr r11, =268444337
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =143
        push {r11}
        ldr r11, =268453075
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =143
        push {r11}
        ldr r11, =268457444
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =143
        push {r11}
        ldr r11, =268461813
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =143
        ldr r0, =268435600
        ldr r1, =268439969
        ldr r2, =268444338
        ldr r3, =268448707
        ldr r4, =268453076
        ldr r5, =268457445
        ldr r12, =268461814
        ldr lr, =268466183
        ldr r4, =5
        ldr r0, =0
        msr cpsr_f, #0xA0000000
        DIVU r2, r4, r0
        b .Lpk144
        .ltorg
.Lpk144:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100144
        push {r11}
        ldr r11, =0
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =144
        push {r11}
        ldr r11, =268439969
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =144
        push {r11}
        ldr r11, =268448707
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =144
        push {r11}
        ldr r11, =268457445
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =144
        push {r11}
        ldr r11, =268461814
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =144
        push {r11}
        ldr r11, =268466183
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =144
        ldr r0, =268435601
        ldr r1, =268439970
        ldr r2, =268444339
        ldr r3, =268448708
        ldr r4, =268453077
        ldr r5, =268457446
        ldr r12, =268461815
        ldr lr, =268466184
        ldr r5, =2147483648
        ldr r4, =3
        msr cpsr_f, #0xA0000000
        DIVU r12, r5, r4
        b .Lpk145
        .ltorg
.Lpk145:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100145
        push {r11}
        ldr r11, =715827882
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =145
        push {r11}
        ldr r11, =268435601
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =145
        push {r11}
        ldr r11, =268439970
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =145
        push {r11}
        ldr r11, =268444339
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =145
        push {r11}
        ldr r11, =268448708
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =145
        push {r11}
        ldr r11, =268466184
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =145
        ldr r0, =268435602
        ldr r1, =268439971
        ldr r2, =268444340
        ldr r3, =268448709
        ldr r4, =268453078
        ldr r5, =268457447
        ldr r12, =268461816
        ldr lr, =268466185
        ldr r3, =7
        ldr r4, =9
        msr cpsr_f, #0xA0000000
        DIVU r0, r3, r4
        b .Lpk146
        .ltorg
.Lpk146:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100146
        push {r11}
        ldr r11, =0
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =146
        push {r11}
        ldr r11, =268439971
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =146
        push {r11}
        ldr r11, =268444340
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =146
        push {r11}
        ldr r11, =268457447
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =146
        push {r11}
        ldr r11, =268461816
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =146
        push {r11}
        ldr r11, =268466185
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =146
        ldr r0, =268435603
        ldr r1, =268439972
        ldr r2, =268444341
        ldr r3, =268448710
        ldr r4, =268453079
        ldr r5, =268457448
        ldr r12, =268461817
        ldr lr, =268466186
        ldr lr, =4294967295
        ldr r12, =1
        msr cpsr_f, #0xA0000000
        DIVU lr, lr, r12
        b .Lpk147
        .ltorg
.Lpk147:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100147
        push {r11}
        ldr r11, =4294967295
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        push {r11}
        ldr r11, =268435603
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        push {r11}
        ldr r11, =268439972
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        push {r11}
        ldr r11, =268444341
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        push {r11}
        ldr r11, =268448710
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        push {r11}
        ldr r11, =268453079
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        push {r11}
        ldr r11, =268457448
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =147
        ldr r0, =268435604
        ldr r1, =268439973
        ldr r2, =268444342
        ldr r3, =268448711
        ldr r4, =268453080
        ldr r5, =268457449
        ldr r12, =268461818
        ldr lr, =268466187
        ldr r12, =4294967295
        ldr r1, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU lr, r12, r1
        b .Lpk148
        .ltorg
.Lpk148:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100148
        push {r11}
        ldr r11, =1
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =148
        push {r11}
        ldr r11, =268435604
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =148
        push {r11}
        ldr r11, =268444342
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =148
        push {r11}
        ldr r11, =268448711
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =148
        push {r11}
        ldr r11, =268453080
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =148
        push {r11}
        ldr r11, =268457449
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =148
        ldr r0, =268435605
        ldr r1, =268439974
        ldr r2, =268444343
        ldr r3, =268448712
        ldr r4, =268453081
        ldr r5, =268457450
        ldr r12, =268461819
        ldr lr, =268466188
        ldr r3, =123456789
        ldr r1, =65536
        msr cpsr_f, #0xA0000000
        DIVU r12, r3, r1
        b .Lpk149
        .ltorg
.Lpk149:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100149
        push {r11}
        ldr r11, =1883
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =149
        push {r11}
        ldr r11, =268435605
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =149
        push {r11}
        ldr r11, =268444343
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =149
        push {r11}
        ldr r11, =268453081
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =149
        push {r11}
        ldr r11, =268457450
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =149
        push {r11}
        ldr r11, =268466188
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =149
        ldr r0, =268435606
        ldr r1, =268439975
        ldr r2, =268444344
        ldr r3, =268448713
        ldr r4, =268453082
        ldr r5, =268457451
        ldr r12, =268461820
        ldr lr, =268466189
        ldr r5, =100
        ldr lr, =7
        msr cpsr_f, #0xA0000000
        DIVU r5, r5, lr
        b .Lpk150
        .ltorg
.Lpk150:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100150
        push {r11}
        ldr r11, =14
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        push {r11}
        ldr r11, =268435606
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        push {r11}
        ldr r11, =268439975
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        push {r11}
        ldr r11, =268444344
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        push {r11}
        ldr r11, =268448713
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        push {r11}
        ldr r11, =268453082
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        push {r11}
        ldr r11, =268461820
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =150
        ldr r0, =268435607
        ldr r1, =268439976
        ldr r2, =268444345
        ldr r3, =268448714
        ldr r4, =268453083
        ldr r5, =268457452
        ldr r12, =268461821
        ldr lr, =268466190
        ldr r4, =54000000
        ldr lr, =1000
        msr cpsr_f, #0xA0000000
        DIVU r0, r4, lr
        b .Lpk151
        .ltorg
.Lpk151:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100151
        push {r11}
        ldr r11, =54000
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =151
        push {r11}
        ldr r11, =268439976
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =151
        push {r11}
        ldr r11, =268444345
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =151
        push {r11}
        ldr r11, =268448714
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =151
        push {r11}
        ldr r11, =268457452
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =151
        push {r11}
        ldr r11, =268461821
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =151
        ldr r0, =268435608
        ldr r1, =268439977
        ldr r2, =268444346
        ldr r3, =268448715
        ldr r4, =268453084
        ldr r5, =268457453
        ldr r12, =268461822
        ldr lr, =268466191
        ldr r1, =4294967295
        ldr lr, =54
        msr cpsr_f, #0xA0000000
        DIVU lr, r1, lr
        b .Lpk152
        .ltorg
.Lpk152:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100152
        push {r11}
        ldr r11, =79536431
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        push {r11}
        ldr r11, =268435608
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        push {r11}
        ldr r11, =268444346
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        push {r11}
        ldr r11, =268448715
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        push {r11}
        ldr r11, =268453084
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        push {r11}
        ldr r11, =268457453
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        push {r11}
        ldr r11, =268461822
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =152
        ldr r0, =268435609
        ldr r1, =268439978
        ldr r2, =268444347
        ldr r3, =268448716
        ldr r4, =268453085
        ldr r5, =268457454
        ldr r12, =268461823
        ldr lr, =268466192
        ldr r12, =396000000
        ldr lr, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r2, r12, lr
        b .Lpk153
        .ltorg
.Lpk153:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100153
        push {r11}
        ldr r11, =396
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =153
        push {r11}
        ldr r11, =268435609
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =153
        push {r11}
        ldr r11, =268439978
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =153
        push {r11}
        ldr r11, =268448716
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =153
        push {r11}
        ldr r11, =268453085
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =153
        push {r11}
        ldr r11, =268457454
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =153
        ldr r0, =268435610
        ldr r1, =268439979
        ldr r2, =268444348
        ldr r3, =268448717
        ldr r4, =268453086
        ldr r5, =268457455
        ldr r12, =268461824
        ldr lr, =268466193
        ldr r1, =5
        ldr r0, =0
        msr cpsr_f, #0xA0000000
        DIVU r3, r1, r0
        b .Lpk154
        .ltorg
.Lpk154:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100154
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =154
        push {r11}
        ldr r11, =268444348
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =154
        push {r11}
        ldr r11, =268453086
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =154
        push {r11}
        ldr r11, =268457455
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =154
        push {r11}
        ldr r11, =268461824
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =154
        push {r11}
        ldr r11, =268466193
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =154
        ldr r0, =268435611
        ldr r1, =268439980
        ldr r2, =268444349
        ldr r3, =268448718
        ldr r4, =268453087
        ldr r5, =268457456
        ldr r12, =268461825
        ldr lr, =268466194
        ldr r3, =2147483648
        ldr r5, =3
        msr cpsr_f, #0xA0000000
        DIVU r3, r3, r5
        b .Lpk155
        .ltorg
.Lpk155:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100155
        push {r11}
        ldr r11, =715827882
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        push {r11}
        ldr r11, =268435611
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        push {r11}
        ldr r11, =268439980
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        push {r11}
        ldr r11, =268444349
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        push {r11}
        ldr r11, =268453087
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        push {r11}
        ldr r11, =268461825
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        push {r11}
        ldr r11, =268466194
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =155
        ldr r0, =268435612
        ldr r1, =268439981
        ldr r2, =268444350
        ldr r3, =268448719
        ldr r4, =268453088
        ldr r5, =268457457
        ldr r12, =268461826
        ldr lr, =268466195
        ldr r12, =7
        ldr r2, =9
        msr cpsr_f, #0xA0000000
        DIVU r12, r12, r2
        b .Lpk156
        .ltorg
.Lpk156:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100156
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        push {r11}
        ldr r11, =268435612
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        push {r11}
        ldr r11, =268439981
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        push {r11}
        ldr r11, =268448719
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        push {r11}
        ldr r11, =268453088
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        push {r11}
        ldr r11, =268457457
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        push {r11}
        ldr r11, =268466195
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =156
        ldr r0, =268435613
        ldr r1, =268439982
        ldr r2, =268444351
        ldr r3, =268448720
        ldr r4, =268453089
        ldr r5, =268457458
        ldr r12, =268461827
        ldr lr, =268466196
        ldr r2, =4294967295
        ldr r3, =1
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, r3
        b .Lpk157
        .ltorg
.Lpk157:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100157
        push {r11}
        ldr r11, =4294967295
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =157
        push {r11}
        ldr r11, =268435613
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =157
        push {r11}
        ldr r11, =268453089
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =157
        push {r11}
        ldr r11, =268457458
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =157
        push {r11}
        ldr r11, =268461827
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =157
        push {r11}
        ldr r11, =268466196
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =157
        ldr r0, =268435614
        ldr r1, =268439983
        ldr r2, =268444352
        ldr r3, =268448721
        ldr r4, =268453090
        ldr r5, =268457459
        ldr r12, =268461828
        ldr lr, =268466197
        ldr r4, =4294967295
        ldr r2, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r12, r4, r2
        b .Lpk158
        .ltorg
.Lpk158:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100158
        push {r11}
        ldr r11, =1
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =158
        push {r11}
        ldr r11, =268435614
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =158
        push {r11}
        ldr r11, =268439983
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =158
        push {r11}
        ldr r11, =268448721
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =158
        push {r11}
        ldr r11, =268457459
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =158
        push {r11}
        ldr r11, =268466197
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =158
        ldr r0, =268435615
        ldr r1, =268439984
        ldr r2, =268444353
        ldr r3, =268448722
        ldr r4, =268453091
        ldr r5, =268457460
        ldr r12, =268461829
        ldr lr, =268466198
        ldr r12, =123456789
        ldr r2, =65536
        msr cpsr_f, #0xA0000000
        DIVU r2, r12, r2
        b .Lpk159
        .ltorg
.Lpk159:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100159
        push {r11}
        ldr r11, =1883
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        push {r11}
        ldr r11, =268435615
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        push {r11}
        ldr r11, =268439984
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        push {r11}
        ldr r11, =268448722
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        push {r11}
        ldr r11, =268453091
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        push {r11}
        ldr r11, =268457460
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        push {r11}
        ldr r11, =268466198
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =159
        ldr r0, =268435616
        ldr r1, =268439985
        ldr r2, =268444354
        ldr r3, =268448723
        ldr r4, =268453092
        ldr r5, =268457461
        ldr r12, =268461830
        ldr lr, =268466199
        ldr r2, =100
        ldr r3, =7
        msr cpsr_f, #0xA0000000
        DIVU r12, r2, r3
        b .Lpk160
        .ltorg
.Lpk160:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100160
        push {r11}
        ldr r11, =14
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =160
        push {r11}
        ldr r11, =268435616
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =160
        push {r11}
        ldr r11, =268439985
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =160
        push {r11}
        ldr r11, =268453092
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =160
        push {r11}
        ldr r11, =268457461
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =160
        push {r11}
        ldr r11, =268466199
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =160
        ldr r0, =268435617
        ldr r1, =268439986
        ldr r2, =268444355
        ldr r3, =268448724
        ldr r4, =268453093
        ldr r5, =268457462
        ldr r12, =268461831
        ldr lr, =268466200
        ldr r1, =54000000
        ldr r12, =1000
        msr cpsr_f, #0xA0000000
        DIVU r4, r1, r12
        b .Lpk161
        .ltorg
.Lpk161:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100161
        push {r11}
        ldr r11, =54000
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =161
        push {r11}
        ldr r11, =268435617
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =161
        push {r11}
        ldr r11, =268444355
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =161
        push {r11}
        ldr r11, =268448724
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =161
        push {r11}
        ldr r11, =268457462
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =161
        push {r11}
        ldr r11, =268466200
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =161
        ldr r0, =268435618
        ldr r1, =268439987
        ldr r2, =268444356
        ldr r3, =268448725
        ldr r4, =268453094
        ldr r5, =268457463
        ldr r12, =268461832
        ldr lr, =268466201
        ldr lr, =4294967295
        ldr r0, =54
        msr cpsr_f, #0xA0000000
        DIVU r4, lr, r0
        b .Lpk162
        .ltorg
.Lpk162:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100162
        push {r11}
        ldr r11, =79536431
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =162
        push {r11}
        ldr r11, =268439987
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =162
        push {r11}
        ldr r11, =268444356
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =162
        push {r11}
        ldr r11, =268448725
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =162
        push {r11}
        ldr r11, =268457463
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =162
        push {r11}
        ldr r11, =268461832
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =162
        ldr r0, =268435619
        ldr r1, =268439988
        ldr r2, =268444357
        ldr r3, =268448726
        ldr r4, =268453095
        ldr r5, =268457464
        ldr r12, =268461833
        ldr lr, =268466202
        ldr r4, =396000000
        ldr r0, =1000000
        msr cpsr_f, #0xA0000000
        DIVU lr, r4, r0
        b .Lpk163
        .ltorg
.Lpk163:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100163
        push {r11}
        ldr r11, =396
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =163
        push {r11}
        ldr r11, =268439988
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =163
        push {r11}
        ldr r11, =268444357
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =163
        push {r11}
        ldr r11, =268448726
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =163
        push {r11}
        ldr r11, =268457464
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =163
        push {r11}
        ldr r11, =268461833
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =163
        ldr r0, =268435620
        ldr r1, =268439989
        ldr r2, =268444358
        ldr r3, =268448727
        ldr r4, =268453096
        ldr r5, =268457465
        ldr r12, =268461834
        ldr lr, =268466203
        ldr r2, =5
        ldr r12, =0
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, r12
        b .Lpk164
        .ltorg
.Lpk164:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100164
        push {r11}
        ldr r11, =0
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =164
        push {r11}
        ldr r11, =268435620
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =164
        push {r11}
        ldr r11, =268448727
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =164
        push {r11}
        ldr r11, =268453096
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =164
        push {r11}
        ldr r11, =268457465
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =164
        push {r11}
        ldr r11, =268466203
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =164
        ldr r0, =268435621
        ldr r1, =268439990
        ldr r2, =268444359
        ldr r3, =268448728
        ldr r4, =268453097
        ldr r5, =268457466
        ldr r12, =268461835
        ldr lr, =268466204
        ldr r12, =2147483648
        ldr r1, =3
        msr cpsr_f, #0xA0000000
        DIVU r1, r12, r1
        b .Lpk165
        .ltorg
.Lpk165:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100165
        push {r11}
        ldr r11, =715827882
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        push {r11}
        ldr r11, =268435621
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        push {r11}
        ldr r11, =268444359
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        push {r11}
        ldr r11, =268448728
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        push {r11}
        ldr r11, =268453097
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        push {r11}
        ldr r11, =268457466
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        push {r11}
        ldr r11, =268466204
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =165
        ldr r0, =268435622
        ldr r1, =268439991
        ldr r2, =268444360
        ldr r3, =268448729
        ldr r4, =268453098
        ldr r5, =268457467
        ldr r12, =268461836
        ldr lr, =268466205
        ldr r3, =7
        ldr r12, =9
        msr cpsr_f, #0xA0000000
        DIVU r0, r3, r12
        b .Lpk166
        .ltorg
.Lpk166:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100166
        push {r11}
        ldr r11, =0
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =166
        push {r11}
        ldr r11, =268439991
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =166
        push {r11}
        ldr r11, =268444360
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =166
        push {r11}
        ldr r11, =268453098
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =166
        push {r11}
        ldr r11, =268457467
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =166
        push {r11}
        ldr r11, =268466205
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =166
        ldr r0, =268435623
        ldr r1, =268439992
        ldr r2, =268444361
        ldr r3, =268448730
        ldr r4, =268453099
        ldr r5, =268457468
        ldr r12, =268461837
        ldr lr, =268466206
        ldr r2, =4294967295
        ldr r0, =1
        msr cpsr_f, #0xA0000000
        DIVU r2, r2, r0
        b .Lpk167
        .ltorg
.Lpk167:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100167
        push {r11}
        ldr r11, =4294967295
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        push {r11}
        ldr r11, =268439992
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        push {r11}
        ldr r11, =268448730
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        push {r11}
        ldr r11, =268453099
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        push {r11}
        ldr r11, =268457468
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        push {r11}
        ldr r11, =268461837
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        push {r11}
        ldr r11, =268466206
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =167
        ldr r0, =268435624
        ldr r1, =268439993
        ldr r2, =268444362
        ldr r3, =268448731
        ldr r4, =268453100
        ldr r5, =268457469
        ldr r12, =268461838
        ldr lr, =268466207
        ldr lr, =4294967295
        ldr r0, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r0, lr, r0
        b .Lpk168
        .ltorg
.Lpk168:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100168
        push {r11}
        ldr r11, =1
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        push {r11}
        ldr r11, =268439993
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        push {r11}
        ldr r11, =268444362
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        push {r11}
        ldr r11, =268448731
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        push {r11}
        ldr r11, =268453100
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        push {r11}
        ldr r11, =268457469
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        push {r11}
        ldr r11, =268461838
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =168
        ldr r0, =268435625
        ldr r1, =268439994
        ldr r2, =268444363
        ldr r3, =268448732
        ldr r4, =268453101
        ldr r5, =268457470
        ldr r12, =268461839
        ldr lr, =268466208
        ldr r2, =123456789
        ldr r4, =65536
        msr cpsr_f, #0xA0000000
        DIVU r3, r2, r4
        b .Lpk169
        .ltorg
.Lpk169:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100169
        push {r11}
        ldr r11, =1883
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =169
        push {r11}
        ldr r11, =268435625
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =169
        push {r11}
        ldr r11, =268439994
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =169
        push {r11}
        ldr r11, =268457470
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =169
        push {r11}
        ldr r11, =268461839
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =169
        push {r11}
        ldr r11, =268466208
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =169
        ldr r0, =268435626
        ldr r1, =268439995
        ldr r2, =268444364
        ldr r3, =268448733
        ldr r4, =268453102
        ldr r5, =268457471
        ldr r12, =268461840
        ldr lr, =268466209
        ldr r1, =100
        ldr r12, =7
        msr cpsr_f, #0xA0000000
        DIVU r12, r1, r12
        b .Lpk170
        .ltorg
.Lpk170:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100170
        push {r11}
        ldr r11, =14
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        push {r11}
        ldr r11, =268435626
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        push {r11}
        ldr r11, =268444364
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        push {r11}
        ldr r11, =268448733
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        push {r11}
        ldr r11, =268453102
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        push {r11}
        ldr r11, =268457471
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        push {r11}
        ldr r11, =268466209
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =170
        ldr r0, =268435627
        ldr r1, =268439996
        ldr r2, =268444365
        ldr r3, =268448734
        ldr r4, =268453103
        ldr r5, =268457472
        ldr r12, =268461841
        ldr lr, =268466210
        ldr r4, =54000000
        ldr lr, =1000
        msr cpsr_f, #0xA0000000
        DIVU r2, r4, lr
        b .Lpk171
        .ltorg
.Lpk171:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100171
        push {r11}
        ldr r11, =54000
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =171
        push {r11}
        ldr r11, =268435627
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =171
        push {r11}
        ldr r11, =268439996
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =171
        push {r11}
        ldr r11, =268448734
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =171
        push {r11}
        ldr r11, =268457472
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =171
        push {r11}
        ldr r11, =268461841
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =171
        ldr r0, =268435628
        ldr r1, =268439997
        ldr r2, =268444366
        ldr r3, =268448735
        ldr r4, =268453104
        ldr r5, =268457473
        ldr r12, =268461842
        ldr lr, =268466211
        ldr r3, =4294967295
        ldr r1, =54
        msr cpsr_f, #0xA0000000
        DIVU lr, r3, r1
        b .Lpk172
        .ltorg
.Lpk172:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100172
        push {r11}
        ldr r11, =79536431
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =172
        push {r11}
        ldr r11, =268435628
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =172
        push {r11}
        ldr r11, =268444366
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =172
        push {r11}
        ldr r11, =268453104
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =172
        push {r11}
        ldr r11, =268457473
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =172
        push {r11}
        ldr r11, =268461842
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =172
        ldr r0, =268435629
        ldr r1, =268439998
        ldr r2, =268444367
        ldr r3, =268448736
        ldr r4, =268453105
        ldr r5, =268457474
        ldr r12, =268461843
        ldr lr, =268466212
        ldr r3, =396000000
        ldr r5, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r0, r3, r5
        b .Lpk173
        .ltorg
.Lpk173:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100173
        push {r11}
        ldr r11, =396
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =173
        push {r11}
        ldr r11, =268439998
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =173
        push {r11}
        ldr r11, =268444367
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =173
        push {r11}
        ldr r11, =268453105
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =173
        push {r11}
        ldr r11, =268461843
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =173
        push {r11}
        ldr r11, =268466212
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =173
        ldr r0, =268435630
        ldr r1, =268439999
        ldr r2, =268444368
        ldr r3, =268448737
        ldr r4, =268453106
        ldr r5, =268457475
        ldr r12, =268461844
        ldr lr, =268466213
        ldr r2, =5
        ldr r12, =0
        msr cpsr_f, #0xA0000000
        DIVU r12, r2, r12
        b .Lpk174
        .ltorg
.Lpk174:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100174
        push {r11}
        ldr r11, =0
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        push {r11}
        ldr r11, =268435630
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        push {r11}
        ldr r11, =268439999
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        push {r11}
        ldr r11, =268448737
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        push {r11}
        ldr r11, =268453106
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        push {r11}
        ldr r11, =268457475
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        push {r11}
        ldr r11, =268466213
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =174
        ldr r0, =268435631
        ldr r1, =268440000
        ldr r2, =268444369
        ldr r3, =268448738
        ldr r4, =268453107
        ldr r5, =268457476
        ldr r12, =268461845
        ldr lr, =268466214
        ldr r12, =2147483648
        ldr r4, =3
        msr cpsr_f, #0xA0000000
        DIVU r12, r12, r4
        b .Lpk175
        .ltorg
.Lpk175:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100175
        push {r11}
        ldr r11, =715827882
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        push {r11}
        ldr r11, =268435631
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        push {r11}
        ldr r11, =268440000
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        push {r11}
        ldr r11, =268444369
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        push {r11}
        ldr r11, =268448738
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        push {r11}
        ldr r11, =268457476
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        push {r11}
        ldr r11, =268466214
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =175
        ldr r0, =268435632
        ldr r1, =268440001
        ldr r2, =268444370
        ldr r3, =268448739
        ldr r4, =268453108
        ldr r5, =268457477
        ldr r12, =268461846
        ldr lr, =268466215
        ldr r5, =7
        ldr r12, =9
        msr cpsr_f, #0xA0000000
        DIVU r1, r5, r12
        b .Lpk176
        .ltorg
.Lpk176:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100176
        push {r11}
        ldr r11, =0
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =176
        push {r11}
        ldr r11, =268435632
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =176
        push {r11}
        ldr r11, =268444370
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =176
        push {r11}
        ldr r11, =268448739
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =176
        push {r11}
        ldr r11, =268453108
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =176
        push {r11}
        ldr r11, =268466215
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =176
        ldr r0, =268435633
        ldr r1, =268440002
        ldr r2, =268444371
        ldr r3, =268448740
        ldr r4, =268453109
        ldr r5, =268457478
        ldr r12, =268461847
        ldr lr, =268466216
        ldr r2, =4294967295
        ldr lr, =1
        msr cpsr_f, #0xA0000000
        DIVU r4, r2, lr
        b .Lpk177
        .ltorg
.Lpk177:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100177
        push {r11}
        ldr r11, =4294967295
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =177
        push {r11}
        ldr r11, =268435633
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =177
        push {r11}
        ldr r11, =268440002
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =177
        push {r11}
        ldr r11, =268448740
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =177
        push {r11}
        ldr r11, =268457478
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =177
        push {r11}
        ldr r11, =268461847
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =177
        ldr r0, =268435634
        ldr r1, =268440003
        ldr r2, =268444372
        ldr r3, =268448741
        ldr r4, =268453110
        ldr r5, =268457479
        ldr r12, =268461848
        ldr lr, =268466217
        ldr r2, =4294967295
        ldr r12, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r4, r2, r12
        b .Lpk178
        .ltorg
.Lpk178:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100178
        push {r11}
        ldr r11, =1
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =178
        push {r11}
        ldr r11, =268435634
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =178
        push {r11}
        ldr r11, =268440003
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =178
        push {r11}
        ldr r11, =268448741
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =178
        push {r11}
        ldr r11, =268457479
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =178
        push {r11}
        ldr r11, =268466217
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =178
        ldr r0, =268435635
        ldr r1, =268440004
        ldr r2, =268444373
        ldr r3, =268448742
        ldr r4, =268453111
        ldr r5, =268457480
        ldr r12, =268461849
        ldr lr, =268466218
        ldr r12, =123456789
        ldr r5, =65536
        msr cpsr_f, #0xA0000000
        DIVU r2, r12, r5
        b .Lpk179
        .ltorg
.Lpk179:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100179
        push {r11}
        ldr r11, =1883
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =179
        push {r11}
        ldr r11, =268435635
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =179
        push {r11}
        ldr r11, =268440004
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =179
        push {r11}
        ldr r11, =268448742
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =179
        push {r11}
        ldr r11, =268453111
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =179
        push {r11}
        ldr r11, =268466218
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =179
        ldr r0, =268435636
        ldr r1, =268440005
        ldr r2, =268444374
        ldr r3, =268448743
        ldr r4, =268453112
        ldr r5, =268457481
        ldr r12, =268461850
        ldr lr, =268466219
        ldr r0, =100
        ldr r12, =7
        msr cpsr_f, #0xA0000000
        DIVU r4, r0, r12
        b .Lpk180
        .ltorg
.Lpk180:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100180
        push {r11}
        ldr r11, =14
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =180
        push {r11}
        ldr r11, =268440005
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =180
        push {r11}
        ldr r11, =268444374
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =180
        push {r11}
        ldr r11, =268448743
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =180
        push {r11}
        ldr r11, =268457481
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =180
        push {r11}
        ldr r11, =268466219
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =180
        ldr r0, =268435637
        ldr r1, =268440006
        ldr r2, =268444375
        ldr r3, =268448744
        ldr r4, =268453113
        ldr r5, =268457482
        ldr r12, =268461851
        ldr lr, =268466220
        ldr r12, =54000000
        ldr r1, =1000
        msr cpsr_f, #0xA0000000
        DIVU r0, r12, r1
        b .Lpk181
        .ltorg
.Lpk181:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100181
        push {r11}
        ldr r11, =54000
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =181
        push {r11}
        ldr r11, =268444375
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =181
        push {r11}
        ldr r11, =268448744
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =181
        push {r11}
        ldr r11, =268453113
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =181
        push {r11}
        ldr r11, =268457482
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =181
        push {r11}
        ldr r11, =268466220
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =181
        ldr r0, =268435638
        ldr r1, =268440007
        ldr r2, =268444376
        ldr r3, =268448745
        ldr r4, =268453114
        ldr r5, =268457483
        ldr r12, =268461852
        ldr lr, =268466221
        ldr r4, =4294967295
        ldr r0, =54
        msr cpsr_f, #0xA0000000
        DIVU r5, r4, r0
        b .Lpk182
        .ltorg
.Lpk182:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100182
        push {r11}
        ldr r11, =79536431
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =182
        push {r11}
        ldr r11, =268440007
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =182
        push {r11}
        ldr r11, =268444376
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =182
        push {r11}
        ldr r11, =268448745
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =182
        push {r11}
        ldr r11, =268461852
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =182
        push {r11}
        ldr r11, =268466221
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =182
        ldr r0, =268435639
        ldr r1, =268440008
        ldr r2, =268444377
        ldr r3, =268448746
        ldr r4, =268453115
        ldr r5, =268457484
        ldr r12, =268461853
        ldr lr, =268466222
        ldr r4, =396000000
        ldr r3, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r12, r4, r3
        b .Lpk183
        .ltorg
.Lpk183:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100183
        push {r11}
        ldr r11, =396
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =183
        push {r11}
        ldr r11, =268435639
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =183
        push {r11}
        ldr r11, =268440008
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =183
        push {r11}
        ldr r11, =268444377
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =183
        push {r11}
        ldr r11, =268457484
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =183
        push {r11}
        ldr r11, =268466222
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =183
        ldr r0, =268435640
        ldr r1, =268440009
        ldr r2, =268444378
        ldr r3, =268448747
        ldr r4, =268453116
        ldr r5, =268457485
        ldr r12, =268461854
        ldr lr, =268466223
        ldr r0, =5
        ldr lr, =0
        msr cpsr_f, #0xA0000000
        DIVU lr, r0, lr
        b .Lpk184
        .ltorg
.Lpk184:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100184
        push {r11}
        ldr r11, =0
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        push {r11}
        ldr r11, =268440009
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        push {r11}
        ldr r11, =268444378
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        push {r11}
        ldr r11, =268448747
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        push {r11}
        ldr r11, =268453116
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        push {r11}
        ldr r11, =268457485
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        push {r11}
        ldr r11, =268461854
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =184
        ldr r0, =268435641
        ldr r1, =268440010
        ldr r2, =268444379
        ldr r3, =268448748
        ldr r4, =268453117
        ldr r5, =268457486
        ldr r12, =268461855
        ldr lr, =268466224
        ldr r12, =2147483648
        ldr r0, =3
        msr cpsr_f, #0xA0000000
        DIVU r12, r12, r0
        b .Lpk185
        .ltorg
.Lpk185:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100185
        push {r11}
        ldr r11, =715827882
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        push {r11}
        ldr r11, =268440010
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        push {r11}
        ldr r11, =268444379
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        push {r11}
        ldr r11, =268448748
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        push {r11}
        ldr r11, =268453117
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        push {r11}
        ldr r11, =268457486
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        push {r11}
        ldr r11, =268466224
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =185
        ldr r0, =268435642
        ldr r1, =268440011
        ldr r2, =268444380
        ldr r3, =268448749
        ldr r4, =268453118
        ldr r5, =268457487
        ldr r12, =268461856
        ldr lr, =268466225
        ldr r1, =7
        ldr r3, =9
        msr cpsr_f, #0xA0000000
        DIVU r4, r1, r3
        b .Lpk186
        .ltorg
.Lpk186:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100186
        push {r11}
        ldr r11, =0
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =186
        push {r11}
        ldr r11, =268435642
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =186
        push {r11}
        ldr r11, =268444380
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =186
        push {r11}
        ldr r11, =268457487
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =186
        push {r11}
        ldr r11, =268461856
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =186
        push {r11}
        ldr r11, =268466225
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =186
        ldr r0, =268435643
        ldr r1, =268440012
        ldr r2, =268444381
        ldr r3, =268448750
        ldr r4, =268453119
        ldr r5, =268457488
        ldr r12, =268461857
        ldr lr, =268466226
        ldr lr, =4294967295
        ldr r1, =1
        msr cpsr_f, #0xA0000000
        DIVU r4, lr, r1
        b .Lpk187
        .ltorg
.Lpk187:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100187
        push {r11}
        ldr r11, =4294967295
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =187
        push {r11}
        ldr r11, =268435643
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =187
        push {r11}
        ldr r11, =268444381
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =187
        push {r11}
        ldr r11, =268448750
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =187
        push {r11}
        ldr r11, =268457488
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =187
        push {r11}
        ldr r11, =268461857
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =187
        ldr r0, =268435644
        ldr r1, =268440013
        ldr r2, =268444382
        ldr r3, =268448751
        ldr r4, =268453120
        ldr r5, =268457489
        ldr r12, =268461858
        ldr lr, =268466227
        ldr r4, =4294967295
        ldr r12, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r5, r4, r12
        b .Lpk188
        .ltorg
.Lpk188:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100188
        push {r11}
        ldr r11, =1
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =188
        push {r11}
        ldr r11, =268435644
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =188
        push {r11}
        ldr r11, =268440013
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =188
        push {r11}
        ldr r11, =268444382
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =188
        push {r11}
        ldr r11, =268448751
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =188
        push {r11}
        ldr r11, =268466227
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =188
        ldr r0, =268435645
        ldr r1, =268440014
        ldr r2, =268444383
        ldr r3, =268448752
        ldr r4, =268453121
        ldr r5, =268457490
        ldr r12, =268461859
        ldr lr, =268466228
        ldr r4, =123456789
        ldr r12, =65536
        msr cpsr_f, #0xA0000000
        DIVU r0, r4, r12
        b .Lpk189
        .ltorg
.Lpk189:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100189
        push {r11}
        ldr r11, =1883
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =189
        push {r11}
        ldr r11, =268440014
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =189
        push {r11}
        ldr r11, =268444383
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =189
        push {r11}
        ldr r11, =268448752
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =189
        push {r11}
        ldr r11, =268457490
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =189
        push {r11}
        ldr r11, =268466228
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =189
        ldr r0, =268435646
        ldr r1, =268440015
        ldr r2, =268444384
        ldr r3, =268448753
        ldr r4, =268453122
        ldr r5, =268457491
        ldr r12, =268461860
        ldr lr, =268466229
        ldr r3, =100
        ldr r4, =7
        msr cpsr_f, #0xA0000000
        DIVU r5, r3, r4
        b .Lpk190
        .ltorg
.Lpk190:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100190
        push {r11}
        ldr r11, =14
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =190
        push {r11}
        ldr r11, =268435646
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =190
        push {r11}
        ldr r11, =268440015
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =190
        push {r11}
        ldr r11, =268444384
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =190
        push {r11}
        ldr r11, =268461860
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =190
        push {r11}
        ldr r11, =268466229
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =190
        ldr r0, =268435647
        ldr r1, =268440016
        ldr r2, =268444385
        ldr r3, =268448754
        ldr r4, =268453123
        ldr r5, =268457492
        ldr r12, =268461861
        ldr lr, =268466230
        ldr r4, =54000000
        ldr r5, =1000
        msr cpsr_f, #0xA0000000
        DIVU r2, r4, r5
        b .Lpk191
        .ltorg
.Lpk191:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100191
        push {r11}
        ldr r11, =54000
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =191
        push {r11}
        ldr r11, =268435647
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =191
        push {r11}
        ldr r11, =268440016
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =191
        push {r11}
        ldr r11, =268448754
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =191
        push {r11}
        ldr r11, =268461861
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =191
        push {r11}
        ldr r11, =268466230
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =191
        ldr r0, =268435648
        ldr r1, =268440017
        ldr r2, =268444386
        ldr r3, =268448755
        ldr r4, =268453124
        ldr r5, =268457493
        ldr r12, =268461862
        ldr lr, =268466231
        ldr lr, =4294967295
        ldr r1, =54
        msr cpsr_f, #0xA0000000
        DIVU r1, lr, r1
        b .Lpk192
        .ltorg
.Lpk192:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100192
        push {r11}
        ldr r11, =79536431
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        push {r11}
        ldr r11, =268435648
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        push {r11}
        ldr r11, =268444386
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        push {r11}
        ldr r11, =268448755
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        push {r11}
        ldr r11, =268453124
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        push {r11}
        ldr r11, =268457493
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        push {r11}
        ldr r11, =268461862
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =192
        ldr r0, =268435649
        ldr r1, =268440018
        ldr r2, =268444387
        ldr r3, =268448756
        ldr r4, =268453125
        ldr r5, =268457494
        ldr r12, =268461863
        ldr lr, =268466232
        ldr r5, =396000000
        ldr r12, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r0, r5, r12
        b .Lpk193
        .ltorg
.Lpk193:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100193
        push {r11}
        ldr r11, =396
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =193
        push {r11}
        ldr r11, =268440018
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =193
        push {r11}
        ldr r11, =268444387
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =193
        push {r11}
        ldr r11, =268448756
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =193
        push {r11}
        ldr r11, =268453125
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =193
        push {r11}
        ldr r11, =268466232
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =193
        ldr r0, =268435650
        ldr r1, =268440019
        ldr r2, =268444388
        ldr r3, =268448757
        ldr r4, =268453126
        ldr r5, =268457495
        ldr r12, =268461864
        ldr lr, =268466233
        ldr r3, =5
        ldr r1, =0
        msr cpsr_f, #0xA0000000
        DIVU r3, r3, r1
        b .Lpk194
        .ltorg
.Lpk194:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100194
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        push {r11}
        ldr r11, =268435650
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        push {r11}
        ldr r11, =268444388
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        push {r11}
        ldr r11, =268453126
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        push {r11}
        ldr r11, =268457495
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        push {r11}
        ldr r11, =268461864
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        push {r11}
        ldr r11, =268466233
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =194
        ldr r0, =268435651
        ldr r1, =268440020
        ldr r2, =268444389
        ldr r3, =268448758
        ldr r4, =268453127
        ldr r5, =268457496
        ldr r12, =268461865
        ldr lr, =268466234
        ldr r0, =2147483648
        ldr r12, =3
        msr cpsr_f, #0xA0000000
        DIVU r12, r0, r12
        b .Lpk195
        .ltorg
.Lpk195:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100195
        push {r11}
        ldr r11, =715827882
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        push {r11}
        ldr r11, =268440020
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        push {r11}
        ldr r11, =268444389
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        push {r11}
        ldr r11, =268448758
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        push {r11}
        ldr r11, =268453127
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        push {r11}
        ldr r11, =268457496
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        push {r11}
        ldr r11, =268466234
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =195
        ldr r0, =268435652
        ldr r1, =268440021
        ldr r2, =268444390
        ldr r3, =268448759
        ldr r4, =268453128
        ldr r5, =268457497
        ldr r12, =268461866
        ldr lr, =268466235
        ldr r2, =7
        ldr r12, =9
        msr cpsr_f, #0xA0000000
        DIVU r5, r2, r12
        b .Lpk196
        .ltorg
.Lpk196:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100196
        push {r11}
        ldr r11, =0
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =196
        push {r11}
        ldr r11, =268435652
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =196
        push {r11}
        ldr r11, =268440021
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =196
        push {r11}
        ldr r11, =268448759
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =196
        push {r11}
        ldr r11, =268453128
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =196
        push {r11}
        ldr r11, =268466235
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =196
        ldr r0, =268435653
        ldr r1, =268440022
        ldr r2, =268444391
        ldr r3, =268448760
        ldr r4, =268453129
        ldr r5, =268457498
        ldr r12, =268461867
        ldr lr, =268466236
        ldr r2, =4294967295
        ldr r12, =1
        msr cpsr_f, #0xA0000000
        DIVU r0, r2, r12
        b .Lpk197
        .ltorg
.Lpk197:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100197
        push {r11}
        ldr r11, =4294967295
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =197
        push {r11}
        ldr r11, =268440022
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =197
        push {r11}
        ldr r11, =268448760
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =197
        push {r11}
        ldr r11, =268453129
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =197
        push {r11}
        ldr r11, =268457498
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =197
        push {r11}
        ldr r11, =268466236
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =197
        ldr r0, =268435654
        ldr r1, =268440023
        ldr r2, =268444392
        ldr r3, =268448761
        ldr r4, =268453130
        ldr r5, =268457499
        ldr r12, =268461868
        ldr lr, =268466237
        ldr r2, =4294967295
        ldr r5, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r0, r2, r5
        b .Lpk198
        .ltorg
.Lpk198:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100198
        push {r11}
        ldr r11, =1
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =198
        push {r11}
        ldr r11, =268440023
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =198
        push {r11}
        ldr r11, =268448761
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =198
        push {r11}
        ldr r11, =268453130
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =198
        push {r11}
        ldr r11, =268461868
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =198
        push {r11}
        ldr r11, =268466237
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =198
        ldr r0, =268435655
        ldr r1, =268440024
        ldr r2, =268444393
        ldr r3, =268448762
        ldr r4, =268453131
        ldr r5, =268457500
        ldr r12, =268461869
        ldr lr, =268466238
        ldr r3, =123456789
        ldr r1, =65536
        msr cpsr_f, #0xA0000000
        DIVU r1, r3, r1
        b .Lpk199
        .ltorg
.Lpk199:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100199
        push {r11}
        ldr r11, =1883
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        push {r11}
        ldr r11, =268435655
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        push {r11}
        ldr r11, =268444393
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        push {r11}
        ldr r11, =268453131
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        push {r11}
        ldr r11, =268457500
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        push {r11}
        ldr r11, =268461869
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        push {r11}
        ldr r11, =268466238
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =199
        ldr r0, =268435656
        ldr r1, =268440025
        ldr r2, =268444394
        ldr r3, =268448763
        ldr r4, =268453132
        ldr r5, =268457501
        ldr r12, =268461870
        ldr lr, =268466239
        ldr r4, =100
        ldr r1, =7
        msr cpsr_f, #0xA0000000
        DIVU r12, r4, r1
        b .Lpk200
        .ltorg
.Lpk200:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100200
        push {r11}
        ldr r11, =14
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =200
        push {r11}
        ldr r11, =268435656
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =200
        push {r11}
        ldr r11, =268444394
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =200
        push {r11}
        ldr r11, =268448763
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =200
        push {r11}
        ldr r11, =268457501
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =200
        push {r11}
        ldr r11, =268466239
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =200
        ldr r0, =268435657
        ldr r1, =268440026
        ldr r2, =268444395
        ldr r3, =268448764
        ldr r4, =268453133
        ldr r5, =268457502
        ldr r12, =268461871
        ldr lr, =268466240
        ldr lr, =54000000
        ldr r5, =1000
        msr cpsr_f, #0xA0000000
        DIVU r0, lr, r5
        b .Lpk201
        .ltorg
.Lpk201:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100201
        push {r11}
        ldr r11, =54000
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =201
        push {r11}
        ldr r11, =268440026
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =201
        push {r11}
        ldr r11, =268444395
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =201
        push {r11}
        ldr r11, =268448764
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =201
        push {r11}
        ldr r11, =268453133
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =201
        push {r11}
        ldr r11, =268461871
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =201
        ldr r0, =268435658
        ldr r1, =268440027
        ldr r2, =268444396
        ldr r3, =268448765
        ldr r4, =268453134
        ldr r5, =268457503
        ldr r12, =268461872
        ldr lr, =268466241
        ldr lr, =4294967295
        ldr r1, =54
        msr cpsr_f, #0xA0000000
        DIVU lr, lr, r1
        b .Lpk202
        .ltorg
.Lpk202:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100202
        push {r11}
        ldr r11, =79536431
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        push {r11}
        ldr r11, =268435658
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        push {r11}
        ldr r11, =268444396
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        push {r11}
        ldr r11, =268448765
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        push {r11}
        ldr r11, =268453134
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        push {r11}
        ldr r11, =268457503
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        push {r11}
        ldr r11, =268461872
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =202
        ldr r0, =268435659
        ldr r1, =268440028
        ldr r2, =268444397
        ldr r3, =268448766
        ldr r4, =268453135
        ldr r5, =268457504
        ldr r12, =268461873
        ldr lr, =268466242
        ldr r2, =396000000
        ldr lr, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r1, r2, lr
        b .Lpk203
        .ltorg
.Lpk203:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100203
        push {r11}
        ldr r11, =396
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =203
        push {r11}
        ldr r11, =268435659
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =203
        push {r11}
        ldr r11, =268448766
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =203
        push {r11}
        ldr r11, =268453135
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =203
        push {r11}
        ldr r11, =268457504
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =203
        push {r11}
        ldr r11, =268461873
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =203
        ldr r0, =268435660
        ldr r1, =268440029
        ldr r2, =268444398
        ldr r3, =268448767
        ldr r4, =268453136
        ldr r5, =268457505
        ldr r12, =268461874
        ldr lr, =268466243
        ldr r2, =5
        ldr lr, =0
        msr cpsr_f, #0xA0000000
        DIVU r3, r2, lr
        b .Lpk204
        .ltorg
.Lpk204:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100204
        push {r11}
        ldr r11, =0
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =204
        push {r11}
        ldr r11, =268435660
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =204
        push {r11}
        ldr r11, =268440029
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =204
        push {r11}
        ldr r11, =268453136
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =204
        push {r11}
        ldr r11, =268457505
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =204
        push {r11}
        ldr r11, =268461874
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =204
        ldr r0, =268435661
        ldr r1, =268440030
        ldr r2, =268444399
        ldr r3, =268448768
        ldr r4, =268453137
        ldr r5, =268457506
        ldr r12, =268461875
        ldr lr, =268466244
        ldr r4, =2147483648
        ldr r1, =3
        msr cpsr_f, #0xA0000000
        DIVU lr, r4, r1
        b .Lpk205
        .ltorg
.Lpk205:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100205
        push {r11}
        ldr r11, =715827882
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =205
        push {r11}
        ldr r11, =268435661
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =205
        push {r11}
        ldr r11, =268444399
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =205
        push {r11}
        ldr r11, =268448768
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =205
        push {r11}
        ldr r11, =268457506
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =205
        push {r11}
        ldr r11, =268461875
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =205
        ldr r0, =268435662
        ldr r1, =268440031
        ldr r2, =268444400
        ldr r3, =268448769
        ldr r4, =268453138
        ldr r5, =268457507
        ldr r12, =268461876
        ldr lr, =268466245
        ldr r0, =7
        ldr r3, =9
        msr cpsr_f, #0xA0000000
        DIVU r4, r0, r3
        b .Lpk206
        .ltorg
.Lpk206:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100206
        push {r11}
        ldr r11, =0
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =206
        push {r11}
        ldr r11, =268440031
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =206
        push {r11}
        ldr r11, =268444400
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =206
        push {r11}
        ldr r11, =268457507
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =206
        push {r11}
        ldr r11, =268461876
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =206
        push {r11}
        ldr r11, =268466245
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =206
        ldr r0, =268435663
        ldr r1, =268440032
        ldr r2, =268444401
        ldr r3, =268448770
        ldr r4, =268453139
        ldr r5, =268457508
        ldr r12, =268461877
        ldr lr, =268466246
        ldr lr, =4294967295
        ldr r5, =1
        msr cpsr_f, #0xA0000000
        DIVU r3, lr, r5
        b .Lpk207
        .ltorg
.Lpk207:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100207
        push {r11}
        ldr r11, =4294967295
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =207
        push {r11}
        ldr r11, =268435663
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =207
        push {r11}
        ldr r11, =268440032
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =207
        push {r11}
        ldr r11, =268444401
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =207
        push {r11}
        ldr r11, =268453139
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =207
        push {r11}
        ldr r11, =268461877
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =207
        ldr r0, =268435664
        ldr r1, =268440033
        ldr r2, =268444402
        ldr r3, =268448771
        ldr r4, =268453140
        ldr r5, =268457509
        ldr r12, =268461878
        ldr lr, =268466247
        ldr r0, =4294967295
        ldr r1, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r3, r0, r1
        b .Lpk208
        .ltorg
.Lpk208:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100208
        push {r11}
        ldr r11, =1
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =208
        push {r11}
        ldr r11, =268444402
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =208
        push {r11}
        ldr r11, =268453140
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =208
        push {r11}
        ldr r11, =268457509
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =208
        push {r11}
        ldr r11, =268461878
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =208
        push {r11}
        ldr r11, =268466247
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =208
        ldr r0, =268435665
        ldr r1, =268440034
        ldr r2, =268444403
        ldr r3, =268448772
        ldr r4, =268453141
        ldr r5, =268457510
        ldr r12, =268461879
        ldr lr, =268466248
        ldr r3, =123456789
        ldr r12, =65536
        msr cpsr_f, #0xA0000000
        DIVU r1, r3, r12
        b .Lpk209
        .ltorg
.Lpk209:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100209
        push {r11}
        ldr r11, =1883
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =209
        push {r11}
        ldr r11, =268435665
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =209
        push {r11}
        ldr r11, =268444403
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =209
        push {r11}
        ldr r11, =268453141
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =209
        push {r11}
        ldr r11, =268457510
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =209
        push {r11}
        ldr r11, =268466248
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =209
        ldr r0, =268435666
        ldr r1, =268440035
        ldr r2, =268444404
        ldr r3, =268448773
        ldr r4, =268453142
        ldr r5, =268457511
        ldr r12, =268461880
        ldr lr, =268466249
        ldr r5, =100
        ldr r2, =7
        msr cpsr_f, #0xA0000000
        DIVU r3, r5, r2
        b .Lpk210
        .ltorg
.Lpk210:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100210
        push {r11}
        ldr r11, =14
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =210
        push {r11}
        ldr r11, =268435666
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =210
        push {r11}
        ldr r11, =268440035
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =210
        push {r11}
        ldr r11, =268453142
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =210
        push {r11}
        ldr r11, =268461880
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =210
        push {r11}
        ldr r11, =268466249
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =210
        ldr r0, =268435667
        ldr r1, =268440036
        ldr r2, =268444405
        ldr r3, =268448774
        ldr r4, =268453143
        ldr r5, =268457512
        ldr r12, =268461881
        ldr lr, =268466250
        ldr r5, =54000000
        ldr r0, =1000
        msr cpsr_f, #0xA0000000
        DIVU r2, r5, r0
        b .Lpk211
        .ltorg
.Lpk211:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100211
        push {r11}
        ldr r11, =54000
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =211
        push {r11}
        ldr r11, =268440036
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =211
        push {r11}
        ldr r11, =268448774
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =211
        push {r11}
        ldr r11, =268453143
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =211
        push {r11}
        ldr r11, =268461881
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =211
        push {r11}
        ldr r11, =268466250
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =211
        ldr r0, =268435668
        ldr r1, =268440037
        ldr r2, =268444406
        ldr r3, =268448775
        ldr r4, =268453144
        ldr r5, =268457513
        ldr r12, =268461882
        ldr lr, =268466251
        ldr r0, =4294967295
        ldr r5, =54
        msr cpsr_f, #0xA0000000
        DIVU r3, r0, r5
        b .Lpk212
        .ltorg
.Lpk212:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100212
        push {r11}
        ldr r11, =79536431
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =212
        push {r11}
        ldr r11, =268440037
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =212
        push {r11}
        ldr r11, =268444406
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =212
        push {r11}
        ldr r11, =268453144
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =212
        push {r11}
        ldr r11, =268461882
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =212
        push {r11}
        ldr r11, =268466251
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =212
        ldr r0, =268435669
        ldr r1, =268440038
        ldr r2, =268444407
        ldr r3, =268448776
        ldr r4, =268453145
        ldr r5, =268457514
        ldr r12, =268461883
        ldr lr, =268466252
        ldr r5, =396000000
        ldr r2, =1000000
        msr cpsr_f, #0xA0000000
        DIVU r5, r5, r2
        b .Lpk213
        .ltorg
.Lpk213:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100213
        push {r11}
        ldr r11, =396
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        push {r11}
        ldr r11, =268435669
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        push {r11}
        ldr r11, =268440038
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        push {r11}
        ldr r11, =268448776
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        push {r11}
        ldr r11, =268453145
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        push {r11}
        ldr r11, =268461883
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        push {r11}
        ldr r11, =268466252
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =213
        ldr r0, =268435670
        ldr r1, =268440039
        ldr r2, =268444408
        ldr r3, =268448777
        ldr r4, =268453146
        ldr r5, =268457515
        ldr r12, =268461884
        ldr lr, =268466253
        ldr r1, =5
        ldr r12, =0
        msr cpsr_f, #0xA0000000
        DIVU r5, r1, r12
        b .Lpk214
        .ltorg
.Lpk214:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100214
        push {r11}
        ldr r11, =0
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =214
        push {r11}
        ldr r11, =268435670
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =214
        push {r11}
        ldr r11, =268444408
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =214
        push {r11}
        ldr r11, =268448777
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =214
        push {r11}
        ldr r11, =268453146
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =214
        push {r11}
        ldr r11, =268466253
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =214
        ldr r0, =268435671
        ldr r1, =268440040
        ldr r2, =268444409
        ldr r3, =268448778
        ldr r4, =268453147
        ldr r5, =268457516
        ldr r12, =268461885
        ldr lr, =268466254
        ldr lr, =2147483648
        ldr r5, =3
        msr cpsr_f, #0xA0000000
        DIVU r2, lr, r5
        b .Lpk215
        .ltorg
.Lpk215:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100215
        push {r11}
        ldr r11, =715827882
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =215
        push {r11}
        ldr r11, =268435671
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =215
        push {r11}
        ldr r11, =268440040
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =215
        push {r11}
        ldr r11, =268448778
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =215
        push {r11}
        ldr r11, =268453147
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =215
        push {r11}
        ldr r11, =268461885
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =215
        ldr r0, =268435672
        ldr r1, =268440041
        ldr r2, =268444410
        ldr r3, =268448779
        ldr r4, =268453148
        ldr r5, =268457517
        ldr r12, =268461886
        ldr lr, =268466255
        ldr r3, =7
        ldr r1, =9
        msr cpsr_f, #0xA0000000
        DIVU r2, r3, r1
        b .Lpk216
        .ltorg
.Lpk216:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100216
        push {r11}
        ldr r11, =0
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =216
        push {r11}
        ldr r11, =268435672
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =216
        push {r11}
        ldr r11, =268453148
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =216
        push {r11}
        ldr r11, =268457517
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =216
        push {r11}
        ldr r11, =268461886
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =216
        push {r11}
        ldr r11, =268466255
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =216
        ldr r0, =268435673
        ldr r1, =268440042
        ldr r2, =268444411
        ldr r3, =268448780
        ldr r4, =268453149
        ldr r5, =268457518
        ldr r12, =268461887
        ldr lr, =268466256
        ldr r1, =4294967295
        ldr lr, =1
        msr cpsr_f, #0xA0000000
        DIVU r4, r1, lr
        b .Lpk217
        .ltorg
.Lpk217:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100217
        push {r11}
        ldr r11, =4294967295
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =217
        push {r11}
        ldr r11, =268435673
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =217
        push {r11}
        ldr r11, =268444411
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =217
        push {r11}
        ldr r11, =268448780
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =217
        push {r11}
        ldr r11, =268457518
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =217
        push {r11}
        ldr r11, =268461887
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =217
        ldr r0, =268435674
        ldr r1, =268440043
        ldr r2, =268444412
        ldr r3, =268448781
        ldr r4, =268453150
        ldr r5, =268457519
        ldr r12, =268461888
        ldr lr, =268466257
        ldr r0, =4294967295
        ldr r4, =4294967295
        msr cpsr_f, #0xA0000000
        DIVU r2, r0, r4
        b .Lpk218
        .ltorg
.Lpk218:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100218
        push {r11}
        ldr r11, =1
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =218
        push {r11}
        ldr r11, =268440043
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =218
        push {r11}
        ldr r11, =268448781
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =218
        push {r11}
        ldr r11, =268457519
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =218
        push {r11}
        ldr r11, =268461888
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =218
        push {r11}
        ldr r11, =268466257
        cmp lr, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =218
        ldr r0, =268435675
        ldr r1, =268440044
        ldr r2, =268444413
        ldr r3, =268448782
        ldr r4, =268453151
        ldr r5, =268457520
        ldr r12, =268461889
        ldr lr, =268466258
        ldr r2, =123456789
        ldr lr, =65536
        msr cpsr_f, #0xA0000000
        DIVU r2, r2, lr
        b .Lpk219
        .ltorg
.Lpk219:
        mrs r10, apsr
        and r10, r10, #0xF0000000
        cmp r10, #0xA0000000
        addne r11, r11, #1
        ldrne r10, =100219
        push {r11}
        ldr r11, =1883
        cmp r2, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        push {r11}
        ldr r11, =268435675
        cmp r0, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        push {r11}
        ldr r11, =268440044
        cmp r1, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        push {r11}
        ldr r11, =268448782
        cmp r3, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        push {r11}
        ldr r11, =268453151
        cmp r4, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        push {r11}
        ldr r11, =268457520
        cmp r5, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        push {r11}
        ldr r11, =268461889
        cmp r12, r11
        pop {r11}
        addne r11, r11, #1
        ldrne r10, =219
        mov r0, #100
        mov r1, #7
        mov r2, #55
        cmp r0, r0          @ eq: no divide
        DIVUNE r2, r0, r1
        cmp r2, #55
        addne r11, r11, #1
        movne r10, #201
        cmp r0, #1          @ ne
        DIVUNE r2, r0, r1
        cmp r2, #14
        addne r11, r11, #1
        movne r10, #202
        ldr r4, =0x4444
        ldr r12, =0xCCCC
        msr cpsr_f, #0x60000000
        RDCNT r5, r6
        RDCNT r7, r8
        mrs r9, apsr
        and r9, r9, #0xF0000000
        cmp r9, #0x60000000
        addne r11, r11, #1
        movne r10, #203
        cmp r4, #0x4400
        ldr r9, =0x4444
        cmp r4, r9
        addne r11, r11, #1
        movne r10, #204
        ldr r9, =0xCCCC
        cmp r12, r9
        addne r11, r11, #1
        movne r10, #205
        subs r9, r7, r5
        sbc r10, r8, r6
        cmp r9, #0
        addeq r11, r11, #1
        moveq r10, #206
        cmp r10, #0
        addne r11, r11, #1
        movne r10, #207
        ldr r0, =5000
        TMRVAL r0
        mov r0, #1
        TMRCTL r0
        ldr r3, =0x00A00600
        ldr r2, =100000000
1:      ldr r1, [r3, #12]
        tst r1, #1
        bne 2f
        subs r2, r2, #1
        bne 1b
        add r11, r11, #1     @ never fired
2:      ldr r1, [r3, #8]
        cmp r1, #5
        addne r11, r11, #1
        movne r10, #208
        mov r0, #0
        TMRCTL r0
        ldr r1, [r3, #12]
        cmp r1, #0
        addne r11, r11, #1
        movne r10, #209
        ldr r1, [r3, #8]
        cmp r1, #0
        addne r11, r11, #1
        movne r10, #210
        SPIRQ r5
        ldr r6, =0x10700000
        cmp r5, r6
        addne r11, r11, #1
        movne r10, #211
        mrs r6, cpsr
        and r6, r6, #0x1F
        cmp r6, #0x13
        addne r11, r11, #1
        movne r10, #212
        cps #0x1f
        ldr lr, =0x5A5A1234
        cps #0x13
        ldr lr, =0x13
        cmp r6, #0x10        @ ne
        cmp r6, #0x13        @ eq: take it
        movne r1, #0
        bne 3f
        sub sp, sp, #4
        stmia sp, {lr}^
        nop
        ldr r1, [sp], #4
3:      ldr r2, =0x5A5A1234
        cmp r1, r2
        addne r11, r11, #1
        movne r10, #213
        adr r12, s1d
        b s1go
s1d:    .word 0
s1go:   mov r0, #2
@ (b61) A Cortex-A9 comes out of reset with its L1 data cache holding
        @ junk: invalidate it by set/way before the caches go on. Then SMP
        @ (coherency, bit 6) and FW (maintenance broadcast, bit 0) in ACTLR,
        @ as core 0 has them.
        mov     r0, #0
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4                @ log2(line bytes)
        ubfx    r2, r0, #3, #10           @ ways - 1
        ubfx    r3, r0, #13, #15          @ sets - 1
        clz     r4, r2                    @ the way's shift
3:      mov     r5, r3
4:      lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c6, 2     @ DCISW
        subs    r5, r5, #1
        bge     4b
        subs    r2, r2, #1
        bge     3b
        dsb
        mrc     p15, 0, r0, c1, c0, 1     @ ACTLR
        str     r0, [r12, #D1_ACTLR]      @ (as it came: for *MWCInfo)
        orr     r0, r0, #0x41
        mcr     p15, 0, r0, c1, c0, 1
        isb

        mrc p15, 0, r0, c1, c0, 1
        tst r0, #0x40
        addeq r11, r11, #1
        moveq r10, #214
        ldr r0, =10845878    @ reciprocal for 396
        ldr r1, =396000   @ 1 ms
        umull r2, r3, r1, r0
        ldr r2, =1000
        cmp r3, r2
        addne r11, r11, #1
        movne r10, #215
@ report
        mov r4, r11
        bl phex
        mov r4, r10
        bl phex
        cmp r11, #0
        adreq r1, okmsg
        adrne r1, badmsg
        mov r0, #4
        svc 0x123456
        mov r0, #0x18
        ldr r1, =0x20026
        svc 0x123456
phex:   push {r0-r5, lr}
        mov r5, #8
1:      lsr r1, r4, #28
        cmp r1, #10
        addlo r1, r1, #48
        addhs r1, r1, #55
        sub sp, sp, #4
        str r1, [sp]
        mov r1, sp
        mov r0, #3
        svc 0x123456
        add sp, sp, #4
        lsl r4, r4, #4
        subs r5, r5, #1
        bne 1b
        mov r1, #10
        sub sp, sp, #4
        str r1, [sp]
        mov r1, sp
        mov r0, #3
        svc 0x123456
        add sp, sp, #4
        pop {r0-r5, pc}
okmsg:  .asciz "ALL PASS\n"
badmsg: .asciz "FAILURES\n"
        .balign 4
@ (b61, A9) The platform layer's routines, called by the macros (RDCNT,
@ DIVU, TMRCTL, TMRVAL) from core 0 and the workers alike. They may
@ corrupt r0-r3 and r12 (the macros keep them), never lr's caller's flags.
a9_gtva: .word  0                         @ the global timer's logical address (set at init)

@ -> r0, r1 the global timer (high word read twice: it may carry between)
a9_rdcnt:
        mrs     r12, apsr
        adr     r3, a9_gtva
        ldr     r3, [r3]
1:      ldr     r1, [r3, #4]
        ldr     r0, [r3, #0]
        ldr     r2, [r3, #4]
        cmp     r1, r2
        bne     1b
        msr     apsr_nzcvq, r12
        bx      lr

@ r0 / r1 -> r0 (0 if r1 is 0), unsigned: shift and subtract.
a9_udiv:
        mrs     r12, apsr
        mov     r2, r0
        mov     r0, #0
        cmp     r1, #0
        beq     9f
        mov     r3, #1
1:      cmp     r1, #0x80000000           @ divisor up to just below the dividend
        cmplo   r1, r2
        lsllo   r1, r1, #1
        lsllo   r3, r3, #1
        blo     1b
2:      cmp     r2, r1
        subhs   r2, r2, r1
        orrhs   r0, r0, r3
        lsr     r1, r1, #1
        lsrs    r3, r3, #1
        bne     2b
9:      msr     apsr_nzcvq, r12
        bx      lr

@ This core's private timer (the global timer's address + &400; banked per
@ core): r0 = 1 on (IRQ on reaching 0), 0 off. The event flag is cleared
@ either way (the IRQ follows it, as the generic timer's ISTATUS).
a9_ptctl:
        adr     r3, a9_gtva
        ldr     r3, [r3]
        add     r3, r3, #0x400
        mov     r1, #0
        str     r1, [r3, #8]              @ control: off
        mov     r1, #1
        str     r1, [r3, #12]             @ the event flag cleared
        add     r1, r0, r0, lsl #2        @ 1 -> 5: enable, IRQ
        str     r1, [r3, #8]
        dsb
        bx      lr

@ r0 = ticks from now (the load register: the counter starts from it).
a9_ptval:
        adr     r3, a9_gtva
        ldr     r3, [r3]
        add     r3, r3, #0x400
        str     r0, [r3, #0]
        bx      lr

        .ltorg
