@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWC's own sc_wake, unmodified, against two tasks' sleepers on one address
 .arch armv7ve
 .fpu neon-vfpv4
 .syntax unified
 .arm
 .equ UART,0x09000000
 .equ SC,0x46000000
 .equ TKA,0x46010000
 .equ TKB,0x46011000
 .equ T1,0x46012000      @ A's sleeper
 .equ T2,0x46013000      @ B's sleeper
 .globl _start,img
_start: ldr sp,=0x46080000
 mov r0,#0xf00000
 mcr p15,0,r0,c1,c0,2
 ldr r10,=SC
 mov r0,#255
 str r0,[r10,#12]
 mov r0,#3
 str r0,[r10,#1452]
 ldr r1,=T1
 ldr r2,=TKA
 str r2,[r1,#376]
 ldr r1,=T2
 ldr r2,=TKB
 str r2,[r1,#376]
 ldr r3,=ADDR
 ldr r1,=T1
 str r3,[r1,#368]
 ldr r1,=T2
 str r3,[r1,#368]
 @ list newest first; ORDER 0: B slept first (A newest). 1: A slept first
 .if ORDER == 0
 ldr r1,=T1
 ldr r2,=T2
 .else
 ldr r1,=T2
 ldr r2,=T1
 .endif
 str r1,[r10,#44]
 str r2,[r1,#372]
 mov r0,#2
 str r0,[r1,#0]
 str r0,[r2,#0]
 @ a thread of A calls FutexWake(ADDR,1)
 ldr r0,=ADDR
 mov r1,#1
 ldr r2,=TKA
 bl wake_a
 ldr r4,=T1
 ldr r4,[r4]
 ldr r5,=T2
 ldr r5,[r5]
 cmp r4,#0
 adreq r0,mA
 bleq puts
 cmp r5,#0
 adreq r0,mB
 bleq puts
 ldr r0,=0x84000008
 hvc #0
1: b 1b
puts: ldr r2,=UART
2: ldrb r1,[r0],#1
 cmp r1,#0
 bxeq lr
 str r1,[r2]
 b 2b
mA: .asciz "woke A's thread (right) "
 .balign 4
mB: .asciz "woke B's thread (WRONG: A's sleeps on) "
 .balign 4
 .ltorg
 .balign 4096
img: .incbin "img.bin"
