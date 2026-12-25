@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWC's capture against a small copy of RISC OS's lazily mapped slot, in QEMU
@ (virt, Cortex-A15, MMU on). Run by run-capture.sh.
 .arch armv7ve
 .syntax unified
 .arm
 .equ MW,  0x46000000
 .equ L1,  0x44400000
 .equ L2,  0x44000000      @ linear: 4 bytes a page
 .equ CAM, 0x45000000
 .equ LIST,0x45800000
 .equ DAN, 0x45900000
 .equ PRT, 0x45900100
 .equ CAMP,0x45900200
 .equ HEAP,0x46100000
 .equ UART,0x09000000
 .text
 .globl _start,img
_start:
 ldr sp,=0x46080000
 mrc p15,0,r0,c0,c0,5
 cps #0x17
 ldr sp,=0x46090000
 cps #0x13
 @ L1: identity sections, but megabytes 0-63 tables (the slot)
 ldr r1,=L1
 mov r2,#0
1: orr r0,r2,#0xc00
 orr r0,r0,#2
 lsr r3,r2,#20
 str r0,[r1,r3,lsl #2]
 adds r2,r2,#0x100000
 bne 1b
 mov r2,#0
 ldr r3,=L2
1: add r0,r3,r2,lsl #10
 orr r0,r0,#1
 str r0,[r1,r2,lsl #2]
 add r2,r2,#1
 cmp r2,#64
 blo 1b
 @ L2 linear: identity for the heap (l2phys)
 ldr r2,=0x46000
 ldr r3,=L2
1: lsl r0,r2,#12
 orr r0,r0,#0x32
 str r0,[r3,r2,lsl #2]
 add r2,r2,#1
 ldr r0,=0x47000
 cmp r2,r0
 blo 1b
 @ RAM table: two chunks: pages 0-4095 at &48000000, 4096-8191 at &4A000000
 ldr r0,=PRT
 ldr r1,=0x48000
 ldr r2,=0x01000001
 ldr r3,=0x4a000
 ldr r4,=0x01000000
 mov r5,#0
 mov r6,#0
 stmia r0,{r1-r6}
 @ slot: NPG pages, page i is page number (i*7+3) mod 8192
 ldr r7,=NPG
 mov r2,#0
1: add r3,r2,r2,lsl #1
 add r3,r3,r2,lsl #2
 add r3,r3,#3
 ubfx r3,r3,#0,#13
 ldr r0,=LIST
 str r3,[r0,r2,lsl #2]
 ldr r0,=CAM
 add r0,r0,r3,lsl #4
 ldr r1,=0xFAFF8000
 str r1,[r0]
 ldr r1,=0x100000
 str r1,[r0,#4]
 ldr r1,=DAN
 str r1,[r0,#8]
 str r2,[r0,#12]
 add r2,r2,#1
 cmp r2,r7
 blo 1b
 ldr r0,=DAN
 ldr r1,=0x100000
 str r1,[r0,#12]
 ldr r1,=LIST
 str r1,[r0,#48]
 str r7,[r0,#52]
 ldr r0,=CAMP
 ldr r1,=CAM
 str r1,[r0]
 ldr r1,=8191
 str r1,[r0,#4]
 @ MMU on
 ldr r0,=vec
 mcr p15,0,r0,c12,c0,0
 ldr r0,=L1
 mcr p15,0,r0,c2,c0,0
 mov r0,#0
 mcr p15,0,r0,c2,c0,2
 mvn r0,#0
 mcr p15,0,r0,c3,c0,0
 mov r0,#0
 mcr p15,0,r0,c8,c7,0
 dsb
 isb
 mrc p15,0,r0,c1,c0,0
 orr r0,r0,#1
 mcr p15,0,r0,c1,c0,0
 isb
 ldr r11,=MW
 ldr r0,=L1
 str r0,[r11,#16]
 ldr r0,=L2
 str r0,[r11,#20]
 ldr r0,=0x4a
 str r0,[r11,#92]
 .if B22
 add r1,r11,#5376
 ldr r0,=PRT
 str r0,[r1,#468]
 ldr r0,=CAMP
 str r0,[r1,#4]
 add r0,r0,#4
 str r0,[r1,#8]
 .endif
 ldr r0,=0x8000*3+0x8000    @ a few already mapped: pages 0-2 and one more
 ldrb r0,[r0]
 ldr r0,=0x9000
 ldrb r0,[r0]
 .ifdef MODE
 @ 1: service call, &8000 not mapped. 2: service call, the CAM disagrees.
 @ 3: service call, list too short. 4: as 3, not in one (never touch those)
 .if MODE > 1
 ldr r0,=0x8000
 ldrb r0,[r0]
 .endif
 .if MODE == 2
 ldr r0,=CAM+3*16
 mov r1,#5
 str r1,[r0,#12]
 .endif
 .if MODE > 2
 ldr r0,=DAN
 mov r1,#7
 str r1,[r0,#52]
 .endif
 add r1,r11,#5376
 mov r0,#(MODE < 4) & 1
 str r0,[r1,#520]
 .endif
 ldr r0,=faults
 mov r1,#0
 str r1,[r0]
 bl capture_a
 movvs r0,#0
 bvs bad
 mov r8,r1                  @ L1
 mov r9,r3
 @ faults taken in capture
 ldr r0,=s_f
 bl puts
 ldr r0,=faults
 ldr r0,[r0]
 bl hex
 @ check each page: through the new table, by hand
 mov r4,#0
 mov r10,#0
2: add r5,r4,#8
 lsr r6,r5,#8
 ldr r6,[r8,r6,lsl #2]
 bfc r6,#0,#10
 and r0,r5,#255
 ldr r6,[r6,r0,lsl #2]
 ldr r0,=LIST
 ldr r1,[r0,r4,lsl #2]
 cmp r1,#4096
 ldrlo r2,=0x48000
 ldrhs r2,=0x49000
 add r1,r1,r2
 lsl r1,r1,#12
 orr r1,r1,#0x7e
 cmp r1,r6
 addne r10,r10,#1
 add r4,r4,#1
 ldr r0,=NPG
 cmp r4,r0
 blo 2b
 ldr r0,=s_w
 bl puts
 mov r0,r10
 bl hex
 @ and the entry after the end
 add r5,r4,#8
 lsr r6,r5,#8
 ldr r6,[r8,r6,lsl #2]
 bfc r6,#0,#10
 and r0,r5,#255
 ldr r0,[r6,r0,lsl #2]
 bl hex
 .ifdef MODE
 ldr r0,=s_v
 bl puts
 add r1,r11,#5376
 ldr r0,[r1,#524]
 bl hex
 add r1,r11,#5376
 ldr r0,[r1,#508]
 bl hex
 @ entries that are there but wrong: none may be
 ldr r0,=s_g
 bl puts
 ldr r0,=0x8000
 ldrb r0,[r0]
 ldr r5,=MW+0x7000
 ldr r0,=L2
 ldr r0,[r0,#32]
 lsr r0,r0,#12
 lsl r0,r0,#12
 mov r1,#0
 str r1,[r5]
 str r0,[r5,#4]
 str r5,[r11,#56]
 ldr r6,=NPG*4096+0x8000
 mov r0,#0                  @ its end 0: growth
 bl gt
 sub r0,r6,#0x4000          @ grown
 bl gt
 mov r0,r6                  @ the same
 bl gt
 add r0,r6,#0x4000          @ shrunk
 bl gt
 .endif
 b done
gt: push {r4,lr}
 str r0,[r5,#68]
 mov r0,#0
 str r0,[r5,#32]
 bl grown_a
 moveq r0,#1
 movne r0,#0
 bl hex
 pop {r4,pc}
bad: ldr r0,=s_b
 bl puts
done: ldr r0,=s_n
 bl puts
 ldr r0,=0x84000008
 hvc #0
 b .
 .balign 32
vec: b .
 b und
 b swi
 b pab
 b dab
 b .
 b .
 b .
und: ldr r0,=s_u
 b say
pab: ldr r0,=s_p
say: bl puts
 mov r0,lr
 bl hex
 b done
swi: push {r1,r12,lr}
 ldr r12,[lr,#-4]
 bic r12,r12,#0xff000000
 bic r12,r12,#0x20000
 cmp r12,#0x5c
 beq s5c
 cmp r12,#0x10
 beq s10
 cmp r12,#0x1e
 beq s1e
 b .
s5c: pop {r1,r12,lr}
 mov r0,#0x8000
 ldr r1,=NPG*4096
 b ret
s10: pop {r1,r12,lr}
 ldr r1,=NPG*4096+0x8000
 b ret
s1e: pop {r1,r12,lr}
 ldr r2,=HEAP+4
ret: push {r0}
 mrs r0,spsr
 bic r0,r0,#0x10000000
 msr spsr_cxsf,r0
 pop {r0}
 movs pc,lr
dab: sub lr,lr,#8          @ AMB_LazyFixUp
 push {r0-r5,lr}
 mrc p15,0,r0,c6,c0,0
 lsr r1,r0,#12
 subs r2,r1,#8
 blo 9f
 ldr r3,=NPG
 cmp r2,r3
 bhs 9f
 ldr r3,=LIST
 ldr r3,[r3,r2,lsl #2]
 ldr r4,=CAM
 add r4,r4,r3,lsl #4
 bic r0,r0,#0xff0
 bic r0,r0,#0xf
 str r0,[r4]
 cmp r3,#4096
 ldrlo r5,=0x48000
 ldrhs r5,=0x49000
 add r3,r3,r5
 lsl r3,r3,#12
 orr r3,r3,#0x7e
 ldr r4,=L2
 str r3,[r4,r1,lsl #2]
 dsb
 ldr r3,=faults
 ldr r4,[r3]
 add r4,r4,#1
 str r4,[r3]
 ldmfd sp!,{r0-r5,pc}^
9: mov r4,r0
 ldr r0,=s_d
 bl puts
 mov r0,r4
 bl hex
 ldr r0,[sp,#24]
 bl hex
 b done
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
s_f: .asciz "pages mapped in by capture "
s_w: .asciz "wrong entries "
s_b: .asciz "capture failed"
s_d: .asciz "real abort at "
s_u: .asciz "undefined "
s_p: .asciz "prefetch abort "
s_v: .asciz "left-out mark, check "
s_g: .asciz "waits (1 1 1 0) "
s_n: .asciz "\n"
 .balign 4
faults: .word 0
 .ltorg
 .balign 4096
img: .incbin "img.bin"
