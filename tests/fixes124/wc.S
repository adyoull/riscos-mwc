@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWC's real worker image on core 1 (QEMU virt, 2 cores), core 0 playing the hub.
 .arch armv7ve
 .fpu neon-vfpv4
 .arch_extension sec
 .syntax unified
 .arm
 .equ UART,0x09000000
 .equ MW,  0x46020000
 .equ SC,  0x46000000
 .equ D2,  SC+1536
 .equ TK,  0x46010000
 .equ TCB, 0x46012000
 .equ RES, 0x46014000
 .equ L1,  0x46030000
 .equ GICD,0x08000000
 .equ GICC,0x08010000
 .equ APP, 0x10000000
 .globl _start,img
_start: ldr sp,=0x46080000
 bl mmu
 ldr r11,=MW
 ldr r10,=SC
 str r10,[r11,#4]
 ldr r0,=wkstart_a
 str r0,[r11,#8]
 ldr r0,=MW+0x100
 str r0,[r11,#24]
 mov r0,#1
 str r0,[r10,#1520]          @ SC_NODB
 str r0,[r10,#1452]
 mov r0,#255
 str r0,[r10,#12]
 ldr r1,=D2
 str r10,[r1,#44]
 mov r0,#1
 str r0,[r1,#48]
 ldr r0,=400                @ slice: 48 us
 str r0,[r1,#52]
 ldr r0,=0x46060000
 add r0,r0,#0x1000
 str r0,[r1,#8]
 add r0,r0,#0x1000
 str r0,[r1,#12]
 add r0,r0,#0x1000
 str r0,[r1,#16]
 add r0,r0,#0x1000
 str r0,[r1,#20]
 add r0,r0,#0x1000
 str r0,[r1,#24]
 mov r0,#30
 str r0,[r1,#128]
 ldr r0,=irqen
 str r0,[r1,#132]
 ldr r0,=0x5B140
 str r0,[r1,#124]
 ldr r0,=irqsrc
 str r0,[r1,#116]
 ldr r0,=irqclr
 str r0,[r1,#120]
 ldr r0,=(L1+0x4a)
 str r0,[r1,#4]
 ldr r1,=GICD
 mov r0,#1
 str r0,[r1]
 ldr r0,=0x84000003          @ PSCI CPU_ON
 mov r1,#1
 ldr r2,=core1
 mov r3,#0
 hvc #0
 @ ---- the tests
 ldr r9,=tests
1: ldr r0,[r9],#4
 cmp r0,#0
 beq 9f
 push {r0,r9}
 ldr r0,[r9]
 bl puts
 pop {r0,r9}
 bl runit
 ldr r9,=tests
 ldr r1,=tno
 ldr r2,[r1]
 add r2,r2,#1
 str r2,[r1]
 add r9,r9,r2,lsl #3
 b 1b
9: ldr r0,=0x84000008
 hvc #0
 b .
tno: .word 0
@ r0 = the thread's code: run it, serve refreshes, print what it left
runit: push {r4-r11,lr}
 mov r4,r0
 ldr r5,=TCB
 mov r0,#0
 mov r1,#0
1: str r0,[r5,r1]
 add r1,r1,#4
 cmp r1,#560
 blo 1b
 ldr r1,=RES
 mov r2,#0
2: str r0,[r1,r2]
 add r2,r2,#4
 cmp r2,#64
 blo 2b
 ldr r1,=TK
 str r1,[r5,#376]
 mvn r0,#0
 str r0,[r5,#12]
 str r4,[r5,#92]
 mov r0,#0x10
 str r0,[r5,#96]
 ldr r0,=0x46070000
 str r0,[r5,#84]
 ldr r1,=D2
 ldr r6,[r1,#136]            @ ticks before
 mov r0,r5
 bl push1
 mov r8,#0                   @ refreshes asked
 mrrc p15,1,r2,r3,c14
 ldr r7,=62500000*3
 add r7,r2,r7
3: ldr r0,[r5]
 cmp r0,#3
 beq 5f
 cmp r0,#5
 beq 5f
 ldr r0,=D2
 ldr r0,[r0,#68]
 cmp r0,#0
 bne 7f
 ldr r0,[r10,#36]            @ something sent to core 0?
 cmp r0,#0
 bne 4f
 mrrc p15,1,r2,r3,c14
 subs r2,r2,r7
 bmi 3b
 adr r0,m_to
 bl puts
 b 8f
4: add r8,r8,#1              @ a refresh (-1): map the memory, put it back
 ldr r1,[r5,#400]
 cmn r1,#1
 bne 45f
 ldr r1,=(APP>>20)*4+L1
 ldr r2,=0x48000c0e
 str r2,[r1]
 dsb
 mov r0,#0
 mcr p15,0,r0,c8,c3,0
 dsb
 isb
45: cmp r8,#3
 bhi 46f
 mov r0,#0
 str r0,[r10,#36]
 str r0,[r10,#40]
 str r0,[r5]
 mov r0,r5
 bl push1
 b 3b
46: adr r0,m_many
 bl puts
 b 8f
5: ldr r1,=RES
 ldr r0,[r1]
 cmp r0,#1
 adreq r0,m_ok
 adrne r0,m_bad
 bl puts
 adr r0,m_tick
 bl puts
 ldr r1,=D2
 ldr r0,[r1,#136]
 sub r0,r0,r6
 bl num
 adr r0,m_ref
 bl puts
 mov r0,r8
 bl num
 ldr r1,[r5]
 cmp r1,#5
 adreq r0,m_flt
 bleq puts
 ldr r1,=(APP>>20)*4+L1      @ unmapped again
 mov r2,#0
 str r2,[r1]
 dsb
 mov r0,#0
 mcr p15,0,r0,c8,c3,0
 dsb
 isb
8: adr r0,m_nl
 bl puts
 pop {r4-r11,pc}
7: adr r0,m_dead
 bl puts
 b 8b
push1: push {r4-r11,lr}
 mov r4,r0
 bl lock_a
 mov r0,r4
 bl push_a
 bl unlock_a
 sev
 pop {r4-r11,pc}
m_ok: .asciz " right"
 .balign 4
m_bad: .asciz " WRONG"
 .balign 4
m_to: .asciz " TIMED OUT"
 .balign 4
m_many: .asciz " asked for ever"
 .balign 4
m_dead: .asciz " THE CORE STOPPED"
 .balign 4
m_flt: .asciz " (thread fault)"
 .balign 4
m_tick: .asciz "; ticks taken "
 .balign 4
m_ref: .asciz ", new tables asked for "
 .balign 4
m_nl: .asciz "\n"
 .balign 4
 .ltorg
num: push {r4,lr}
 ldr r2,=UART
 mov r3,#10000
2: udiv r1,r0,r3
 mls r0,r1,r3,r0
 add r1,r1,#48
 str r1,[r2]
 mov r1,#10
 udiv r3,r3,r1
 cmp r3,#0
 bne 2b
 pop {r4,pc}
puts: ldr r2,=UART
2: ldrb r1,[r0],#1
 cmp r1,#0
 bxeq lr
 str r1,[r2]
 b 2b
mmu: ldr r1,=L1
 mov r2,#0
1: orr r0,r2,#0xc00
 orr r0,r0,#0x0e             @ normal WB, user RW
 cmp r2,#0x40000000
 bichs r0,r0,#0
 biclo r0,r0,#0x0c
 orrlo r0,r0,#0x04           @ device below RAM
 lsr r3,r2,#20
 str r0,[r1,r3,lsl #2]
 adds r2,r2,#0x100000
 bne 1b
 ldr r1,=(0x300>>0)*4+L1
 str r2,[r1]
 ldr r1,=(APP>>20)*4+L1
 str r2,[r1]
 str r2,[r1,#4]
 str r2,[r1,#8]
 str r2,[r1,#12]
mmu1: ldr r0,=(L1+0x4a)
 mcr p15,0,r0,c2,c0,0
 mov r0,#0
 mcr p15,0,r0,c2,c0,2
 mvn r0,#0
 mov r0,#1
 mcr p15,0,r0,c3,c0,0
 mov r0,#0
 mcr p15,0,r0,c8,c7,0
 mcr p15,0,r0,c7,c5,0
 dsb
 isb
 mrc p15,0,r0,c1,c0,0
 orr r0,r0,#1
 orr r0,r0,#0x1000
 orr r0,r0,#4
 mcr p15,0,r0,c1,c0,0
 isb
 mov r0,#0xf00000
 mcr p15,0,r0,c1,c0,2
 isb
 mov r0,#0x40000000
 vmsr fpexc,r0
 bx lr
core1: ldr sp,=0x46064000
 bl mmu1
 ldr r3,=D2
 mov r5,#0
 ldr r0,=wkcommon_a
 bx r0
irqen: ldr r1,=GICD
 mov r2,#0x40000000
 str r2,[r1,#0x100]
 ldr r1,=GICC
 mov r2,#0xff
 str r2,[r1,#4]
 mov r2,#1
 str r2,[r1]
 mov r0,#0
 bx lr
irqsrc: ldr r1,=GICC
 ldr r0,[r1,#0xc]
 ubfx r0,r0,#0,#10
 ldr r1,=1023
 cmp r0,r1
 mvneq r0,#0
 bx lr
irqclr: ldr r1,=GICC
 str r0,[r1,#0x10]
 bx lr
 .ltorg
 .macro OK                   @ r4 = 1 if right
 ldr r5,=RES
 str r4,[r5]
 mov r0,#0
 svc #0x7B142
 .endm
@ 1: clean 8 MB: registers kept, V clear, done
u1: mov r0,#1
 ldr r1,=0x48000000
 ldr r2,=0x48800000
 msr cpsr_f,#0x10000000
 svc #0x7B154
 mrs r3,cpsr
 mov r4,#1
 tst r3,#0x10000000
 movne r4,#0
 cmp r0,#1
 movne r4,#0
 ldr r6,=0x48000000
 cmp r1,r6
 movne r4,#0
 OK
@ 2: the same, only if V is set (it is): must run to the end
u2: mov r0,#1
 ldr r1,=0x48000000
 ldr r2,=0x48800000
 mov r4,#1
 msr cpsr_f,#0x10000000
 svcvs #0x7B154
 mrs r3,cpsr
 tst r3,#0x10000000
 movne r4,#0
 ldr r5,=TCB
 .if B24
 ldr r6,[r5,#536]
 .else
 ldr r6,[r5,#440]
 .endif
 cmp r6,#0                   @ left half done?
 movne r4,#0
 OK
@ 3: code sync, 1 MB by address; 4: 8 MB
u3: ldr r1,=0x48000000
 ldr r2,=0x480fffff
 b 1f
u4: ldr r1,=0x48000000
 ldr r2,=0x487fffff
1: mov r0,#1
 mov r8,#0
2: mov r0,#1
 svc #0x2006E
 mrs r3,cpsr
 mov r4,#1
 tst r3,#0x10000000
 movne r4,#0
 cmp r0,#1
 movne r4,#0
 ldr r6,=0x48000000
 cmp r1,r6
 movne r4,#0
 OK
@ 5: clean memory the table hasn't got yet
u5: mov r0,#1
 ldr r1,=APP+0x3000
 ldr r2,=APP+0x9000
 svc #0x7B154
 mrs r3,cpsr
 mov r4,#1
 tst r3,#0x10000000
 movne r4,#0
 OK
@ 6: clean memory that isn't there at all: error 21, once asked
u6: mov r0,#1
 ldr r1,=APP+0x200000
 ldr r2,=APP+0x201000
 svc #0x7B154
 mrs r3,cpsr
 mov r4,#0
 tst r3,#0x10000000
 beq 1f
 ldr r3,[r0]
 ldr r6,=0x824415
 cmp r3,r6
 moveq r4,#1
1: OK
@ 7: futex wait on a word the table hasn't got yet (0 there, 5 expected: 1)
u7: ldr r0,=APP+0x5000
 mov r1,#5
 mov r2,#0
 mov r3,#0
 svc #0x7B143
 mov r4,#0
 cmp r0,#1
 moveq r4,#1
 OK
@ 8: resume from a block that isn't there: error 26
u8: ldr r0,=APP+0x200000
 svc #0x7B15B
 mrs r3,cpsr
 mov r4,#0
 tst r3,#0x10000000
 beq 1f
 ldr r3,[r0]
 ldr r6,=0x82441a
 cmp r3,r6
 moveq r4,#1
1: OK
@ 9: through OS_CallASWIR12, 8 MB
u9: mov r0,#1
 ldr r1,=0x48000000
 ldr r2,=0x48800000
 ldr r12,=0x7B154
 svc #0x20071
 mov r4,#1
 ldr r6,=0x7B154
 cmp r12,r6
 movne r4,#0
 cmp r0,#1
 movne r4,#0
 OK
 .ltorg
uN: mov r0,#1                 @ 512 MB up, not there: error 21, no table asked for
 ldr r1,=0x30001000
 ldr r2,=0x30003000
 svc #0x7B154
 mrs r3,cpsr
 mov r4,#0
 tst r3,#0x10000000
 beq 1f
 ldr r3,[r0]
 ldr r6,=0x824415
 cmp r3,r6
 moveq r4,#1
1: OK
uM: mov r0,#1
 ldr r1,=0x30001000
 ldr r2,=0x30002fff
 svc #0x2006E
 mov r4,#1
 OK
 .ltorg
tests: .word u1,n1,u5,n5,u6,n6,uN,nN,0
n1: .asciz "1 clean 8 MB:"
n5: .asciz "5 clean, page not in the table yet:"
n6: .asciz "6 clean, page not there at all:"
nN: .asciz "N clean, dynamic area gone:"
nM: .asciz "M sync, dynamic area gone:"
 .balign 4096
img: .incbin "img_co.bin"
