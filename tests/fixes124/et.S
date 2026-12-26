@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ free_task on the task whose environment is current, with &8000 mapped or not:
@ is the old exit handler put back? (SWIs answered by a small stand-in)
 .arch armv7ve
 .fpu neon-vfpv4
 .syntax unified
 .arm
 .equ UART,0x09000000
 .equ MW,0x46020000
 .equ SC,0x46000000
 .equ D2,0x46040000
 .equ WB,0x46041000
 .equ L2,0x46050000
 .equ TKA,0x46010000
 .globl _start,img
_start: ldr sp,=0x46080000
 ldr r0,=vec
 mcr p15,0,r0,c12,c0,0
 ldr r11,=MW
 ldr r10,=SC
 str r10,[r11,#4]
 ldr r0,=wkstart_a
 str r0,[r11,#8]
 mov r0,#3
 str r0,[r11,#12]
 mrc p15,0,r0,c14,c0,0
 str r0,[r11,#64]
 mov r0,#62
 str r0,[r11,#3896]
 ldr r1,=WB
 str r1,[r11]
 ldr r0,=D2
 str r0,[r1,#20]
 str r0,[r1,#24]
 str r0,[r1,#28]
 ldr r0,=L2
 str r0,[r11,#20]
 .if MAPPED
 ldr r1,=0x48003032
 str r1,[r0,#32]
 .endif
 ldr r4,=TKA
 str r4,[r11,#56]
 ldr r0,=0x48003000
 str r0,[r4,#4]
 ldr r0,=0x01D
 str r0,[r4,#8]
 ldr r0,=0x12345678
 str r0,[r4,#40]
 mov r0,#1
 str r0,[r4,#48]
 ldr r0,=exith_a
 ldr r1,=env
 str r0,[r1]
 str r4,[r1,#4]
 mov r0,r4
 bl free_a
 ldr r1,=env
 ldr r0,[r1]
 ldr r2,=0x12345678
 cmp r0,r2
 adreq r0,m1
 adrne r0,m2
 bl puts
 ldr r0,=0x84000008
 hvc #0
1: b 1b
 .balign 32
vec: b .
 b .
 b hsvc
 b .
 b .
 b .
 b .
 b .
hsvc: push {r4,lr}
 ldr r4,[lr,#-4]
 bic r4,r4,#0xff000000
 bic r4,r4,#0x20000
 cmp r4,#0x40
 bne 2f
 cmp r0,#11
 bne 2f
 ldr r4,=env
 cmp r1,#0
 push {r5,r6}
 ldr r5,[r4]
 ldr r6,[r4,#4]
 strne r1,[r4]
 strne r2,[r4,#4]
 mov r1,r5
 mov r2,r6
 pop {r5,r6}
2: mrs r4,spsr
 bic r4,r4,#0x10000000
 msr spsr_cxsf,r4
 ldmfd sp!,{r4,pc}^
puts: ldr r2,=UART
2: ldrb r1,[r0],#1
 cmp r1,#0
 bxeq lr
 str r1,[r2]
 b 2b
m1: .asciz "old exit handler put back"
 .balign 4
m2: .asciz "MWC's exit handler LEFT IN PLACE, its record freed"
 .balign 4
env: .word 0,0
 .ltorg
 .balign 4096
img: .incbin "img.bin"
