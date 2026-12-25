@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ Late abort test in QEMU (virt, Cortex-A15 with Hyp mode): runs MWC's own
@ worker code (the module's image) with a virtual asynchronous abort pending.
@ Built and run by run-lateabort.sh.
@ CASE 1: waiting as `run` starts a thread. 2: arrives while a thread runs.
@ 3: waiting as the core goes idle. 4: none. 5, 6: waiting as a thread leaves
@ (at an undefined instruction, at an alignment fault). 7, 8: as the core enters MWC for a SWI, for an
@ undefined instruction.
 .arch armv7ve
 .fpu neon-vfpv4
 .syntax unified
 .arch_extension virt
 .arch_extension sec
 .arm
 .equ D2, 0x48000000
 .equ SC, 0x48001000
 .equ TCB, 0x48003000
 .equ TASK, 0x48004000
 .equ STK, 0x48020000
 .equ UART, 0x09000000
 .text
 .globl _start, img
_start:
 ldr sp,=STK+0x9000
 ldr r0,=hvec
 mcr p15,4,r0,c12,c0,0
 ldr r1,=0x480a0000
 mcr p15,4,r1,c13,c0,2       @ unused scratch
 mov r0,#0
 mrc p15,0,r0,c1,c0,2
 orr r0,r0,#0xf00000
 mcr p15,0,r0,c1,c0,2
 mov r0,#0
 mcr p15,4,r0,c1,c1,2        @ HCPTR
 isb
 mov r0,#0x40000000
 vmsr fpexc,r0
 mov r0,#3
 mcr p15,4,r0,c14,c1,0
 mrc p15,0,r0,c1,c0,0
 orr r0,r0,#0x50000          @ nTWI, nTWE: user may WFI
 mcr p15,0,r0,c1,c0,0
 ldr r0,=wk_vtab_a
 mcr p15,0,r0,c12,c0,0       @ VBAR
 ldr r12,=D2
 mcr p15,0,r12,c13,c0,4
 ldr r10,=SC
 str r10,[r12,#44]
 mov r0,#1
 str r0,[r12,#48]
 ldr r0,=0x7000000
 str r0,[r12,#52]            @ slice: long
 ldr r0,=STK+0x1000
 str r0,[r12,#8]
 mov r0,#255
 str r0,[r10,#12]
 mov r0,#4
 str r0,[r10,#1452]
 mov r0,#1
 str r0,[r10,#52]            @ one live
 ldr r0,=TCB
 ldr r1,=TASK
 str r1,[r0,#376]
 mov r2,#1
 str r2,[r1,#36]
 ldr r2,=0x1234a0c
 str r2,[r1,#8]
 ldr r2,=0x656e6f54          @ "Tone"
 str r2,[r0,#496]
 ldr r2,=user
 str r2,[r0,#32+60]
 mov r2,#0x10
 .if (CASE == 5) || (CASE == 6)
 orr r2,r2,#0x100             @ the thread has them masked, so it waits
 .endif
 str r2,[r0,#32+64]
 ldr r2,=STK+0x7000
 str r2,[r0,#32+52]
 mvn r2,#0
 str r2,[r0,#12]
 .if CASE != 4
 .if B21
 ldr r2,=0x20031111          @ as if another thread ran here before
 str r2,[r12,#256]
 ldr r2,=0x00646c4f          @ "Old"
 str r2,[r12,#264]
 .endif
 .endif
 @ stacks for ABT, UND, IRQ
 ldr r0,=STK+0x2000
 msr sp_abt,r0
 ldr r0,=STK+0x3000
 msr sp_und,r0
 ldr r0,=STK+0x4000
 msr sp_irq,r0
 ldr r0,=STK+0x1000
 msr sp_svc,r0
 mov r0,#0x20                @ HCR.AMO
 .if (CASE == 1) || (CASE == 3) || (CASE >= 7)
 orr r0,r0,#0x100            @ HCR.VA: an abort waits
 .endif
 orr r0,r0,#0x6000           @ TWI, TWE: trapped here
 mcr p15,4,r0,c1,c1,0
 isb
 mov r0,#0x1d3               @ SVC, A I F masked
 msr spsr_cxsf,r0
 .if CASE == 3
 ldr r1,=sched_idle_a
 .else
 ldr r1,=run_a
 .endif
 .if CASE >= 7
 ldr r12,=D2
 ldr r3,=TCB
 str r3,[r12,#56]
 ldr r3,=0x5B140
 str r3,[r12,#124]
 ldr r3,=useswi
 mov r2,#0x10
 .if CASE == 7
 ldr r1,=wk_vtab_a+8
 msr spsr_svc,r2
 msr lr_svc,r3
 mov r0,#0x93
 .else
 ldr r1,=wk_vtab_a+4
 msr spsr_und,r2
 msr lr_und,r3
 mov r0,#0x9b
 .endif
 msr spsr_cxsf,r0
 .endif
 msr elr_hyp,r1
 ldr r0,=TCB
 ldr r10,=SC
 ldr r12,=D2
 eret

 svc 0x5B199
useswi: b .
user: @ the thread
 mov r4,#0x55
 mov r5,#1
 .if CASE == 2
 wfi                         @ Hyp makes an abort pending
 nop
 nop
 .endif
 .if (CASE == 5) || (CASE == 6)
 wfi
 nop
 .if CASE == 5
 udf #0
 .else
 ldr r0,=D2+0x801
 ldrex r1,[r0]
 .endif
 .endif
 ldr r0,=s_ran
 bl puts
 wfe                         @ Hyp prints and stops
 b .

 .balign 32
hvec: b .
 b hund
 b .
 b .
 b .
 b htrap
 b .
 b .
hund: b .
htrap: @ a trapped WFI or WFE
 mrc p15,4,r7,c5,c2,0        @ HSR
 tst r7,#1
 bne show
 mrc p15,4,r7,c1,c1,0
 orr r7,r7,#0x100
 bic r7,r7,#0x2000
 mcr p15,4,r7,c1,c1,0
 mrs r7,elr_hyp
 add r7,r7,#4
 msr elr_hyp,r7
 eret
show:
 ldr r12,=D2
 ldr r11,=TCB
 ldr r0,=s_t
 bl puts
 ldr r0,[r11]
 bl hex
 ldr r0,=s_f
 bl puts
 ldr r0,[r11,#388]
 bl hex
 ldr r0,=s_pc
 bl puts
 ldr r0,[r11,#396]
 ldr r1,=user
 sub r0,r0,r1
 bl hex
 .if B21
 ldr r0,=s_n
 bl puts
 mov r9,#304
1: add r0,r12,r9
 ldr r0,[r0]
 bl hex
 add r9,r9,#4
 cmp r9,#416
 blo 1b
 .endif
 ldr r0,=s_nl
 bl puts
 ldr r0,=0x84000008
 smc #0
 b .
puts: ldr r2,=UART
1: ldrb r1,[r0],#1
 cmp r1,#0
 bxeq lr
 str r1,[r2]
 b 1b
hex: ldr r2,=UART
 mov r3,#8
1: lsr r1,r0,#28
 cmp r1,#10
 addlo r1,r1,#48
 addhs r1,r1,#55
 str r1,[r2]
 lsl r0,r0,#4
 subs r3,r3,#1
 bne 1b
 mov r1,#32
 str r1,[r2]
 bx lr
s_ran: .asciz "the thread ran; "
s_t: .asciz "thread state "
s_f: .asciz "its fault FSR "
s_pc: .asciz "at thread+"
s_n: .asciz "\n   D2+304: "
s_nl: .asciz "\n"
 .ltorg
 .balign 4096
img: .incbin "img.bin"
