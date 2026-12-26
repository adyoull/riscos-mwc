@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWC_Kill of one queued thread while core 1 runs another task's busy thread
 .arch armv7ve
 .fpu neon-vfpv4
 .syntax unified
 .arm
 .equ UART,0x09000000
 .equ MW,0x46020000
 .equ SC,0x46000000
 .equ D2,0x46040000
 .equ WB,0x46041000
 .equ TKA,0x46010000
 .equ TKB,0x46011000
 .equ T1,0x46012000
 .equ T2,0x46013000
 .globl _start,img
_start: ldr sp,=0x46080000
 mov r0,#0xf00000
 mcr p15,0,r0,c1,c0,2
 ldr r11,=MW
 ldr r10,=SC
 str r10,[r11,#4]
 ldr r0,=wkstart_a
 str r0,[r11,#8]
 mov r0,#3
 str r0,[r11,#12]
 mrc p15,0,r0,c14,c0,0
 str r0,[r11,#64]
 ldr r1,=WB
 str r1,[r11,#0]
 ldr r0,=D2
 str r0,[r1,#20]
 str r0,[r1,#24]
 str r0,[r1,#28]
 mov r0,#255
 str r0,[r10,#12]
 @ T1 (task A) queued, to be killed
 ldr r1,=T1
 ldr r0,=TKA
 str r0,[r1,#376]
 str r1,[r10,#128]
 mov r0,#1
 str r0,[r10,#8]
 mov r0,#2
 str r0,[r10,#52]
 @ T2 (task B) running on core 1, never leaves it
 .if BUSY
 ldr r2,=T2
 ldr r0,=TKB
 str r0,[r2,#376]
 mov r0,#1
 str r0,[r2]
 str r2,[r10,#84]
 str r0,[r10,#68]
 .endif
 ldr r1,=T1
 str r1,[r11,#60]
 ldr r2,=T2
 str r2,[r1,#412]
 mrrc p15,1,r8,r9,c14
 mov r0,r1
 push {r8,r9}
 bl kill_a
 pop {r8,r9}
 mrs r7,cpsr
 mrrc p15,1,r5,r6,c14
 sub r5,r5,r8
 mrc p15,0,r0,c14,c0,0
 ldr r1,=1000
 udiv r0,r0,r1
 udiv r5,r5,r0
 ldr r1,=T1
 ldr r1,[r1]
 cmp r1,#4
 adreq r0,m1
 bleq puts
 tst r7,#0x10000000
 adreq r0,m2
 adrne r0,m3
 bl puts
 mov r0,r5
 bl num
 adr r0,m4
 bl puts
 ldr r0,=0x84000008
 hvc #0
1: b 1b
num: ldr r2,=UART
 mov r3,#100
2: udiv r1,r0,r3
 mls r0,r1,r3,r0
 add r1,r1,#48
 str r1,[r2]
 mov r1,#10
 udiv r3,r3,r1
 cmp r3,#0
 bne 2b
 bx lr
puts: ldr r2,=UART
2: ldrb r1,[r0],#1
 cmp r1,#0
 bxeq lr
 str r1,[r2]
 b 2b
m1: .asciz "the thread was killed; "
 .balign 4
m2: .asciz "returned OK after "
 .balign 4
m3: .asciz "returned an ERROR after "
 .balign 4
m4: .asciz " ms"
 .balign 4
 .ltorg
 .balign 4096
img: .incbin "img.bin"
