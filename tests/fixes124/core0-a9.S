@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
 .arch armv7-a
 .arch_extension sec
 .arch_extension mp
 .fpu neon-vfpv4
 .syntax unified
 .arm
 .include "eq.inc"
 .equ UART,0x10009000
 .equ MW,0x66020000
 .equ SC,0x66000000
 .equ D2,0x66040000
 .equ WB,0x66041000
 .equ L2T,0x66100000          @ linear L2PT (1 MB covers 1 GB)
 .equ L1,0x66030000
 .equ TKA,0x66010000
 .equ TKB,0x66011000
 .equ TH,0x66012000
 .equ SCR,0x66400000          @ scratch page
 .globl _start,img
 .macro DV d,n,m
 push {r9,r10,r12}
 mov r12,\m
 mov r9,\n
 mov r10,#0
901: cmp r9,r12
 subhs r9,r9,r12
 addhs r10,r10,#1
 bhs 901b
 str r10,[sp,#-4]!
 ldr r9,[sp,#4]
 ldr r10,[sp,#8]
 ldr r12,[sp,#12]
 ldr \d,[sp],#16
 .endm
 .macro W a,v
 ldr r1,=\a
 ldr r0,=\v
 str r0,[r1]
 .endm
 .macro SAY s
 adr r0,1f
 bl puts
 b 2f
1: .asciz "\s"
 .balign 4
2:
 .endm
_start: ldr sp,=0x66080000
 ldr r0,=vec
 mcr p15,0,r0,c12,c0,0
 cps #0x17
 ldr sp,=0x66084000
 cps #0x13
 mov r0,#0xf00000
 mcr p15,0,r0,c1,c0,2
 isb
 mov r0,#0x40000000
 vmsr fpexc,r0
@ L1: identity, MB 0-255 app: coarse tables at L2T, 0x664 coarse
 ldr r1,=L1
 mov r2,#0
1: orr r0,r2,#0xc00
 orr r0,r0,#0x0e
 cmp r2,#0x60000000
 biclo r0,r0,#0x0c
 orrlo r0,r0,#4
 str r0,[r1,r2,lsr #18]
 adds r2,r2,#0x100000
 bne 1b
 mov r2,#0
2: ldr r0,=L2T+1
 add r0,r0,r2,lsl #10
 str r0,[r1,r2,lsl #2]
 add r2,r2,#1
 cmp r2,#16
 blo 2b
 ldr r0,=(L2T+0x664*1024+1)
 ldr r3,=0x664*4
 str r0,[r1,r3]
 ldr r1,=L2T+0x66400*4
 mov r2,#0
 ldr r0,=SCR+0x32
3: str r0,[r1,r2,lsl #2]
 add r0,r0,#4096
 add r2,r2,#1
 cmp r2,#256
 blo 3b
 ldr r0,=L1+0x4a
 mcr p15,0,r0,c2,c0,0
 mov r0,#0
 mcr p15,0,r0,c2,c0,2
 mov r0,#1
 mcr p15,0,r0,c3,c0,0
 mov r0,#0
 mcr p15,0,r0,c8,c7,0
 dsb
 isb
 mrc p15,0,r0,c1,c0,0
 orr r0,r0,#5
 orr r0,r0,#0x1000
 mcr p15,0,r0,c1,c0,0
 isb
 ldr r11,=MW
 W MW+MW_SC,SC
 W MW+MW_IMG,wkstart_a
 W MW+MW_WB,WB
 W MW+MW_NW,1
 W MW+MW_L1PT,L1
 W MW+MW_L2PT,L2T
 W MW+MW_OSTTBR,L1+0x4a
 W MW+MW_DB,dbdev
 W MW+MW_EXT+EX_SCR,SCR
 W WB+WH_D2+4,D2
 W SC+SC_MASK,255
 W SC+SC_NWK,1
 ldr r0,=1000000
 str r0,[r11,#MW_FREQ]
 ldr r2,=1000
 DV r3,r0,r2
 ldr r1,=MW+MW_TPMS
 str r3,[r1]
 lsl r3,r3,#1
 str r3,[r1,#4]
 add r3,r3,r3,lsl #2
 str r3,[r1,#12]
 ldr r2,=1000000
 DV r3,r0,r2
 str r3,[r1,#MW_TPUS-MW_TPMS]
 mvn r3,#0
 lsr r3,r3,#4
 str r3,[r1,#MW_TBUD-MW_TPMS]
 W MW+MW_RUS,0xffffffff
 W l2va_a,0x1e00a000
 W epva_a,0x10011004-16
 W cxblk_a,cxb
 W gicd_a,0x1e001000
 W 0x1e00a100,1
 W 0x10011000,0
 W 0x10011000,0xffffffff
 W 0x10011008,0x82
 @ entry
 SAY "L2 cache id "
 ldr r0,=0x1e00a000
 ldr r0,[r0]
 bl hex
 SAY " control "
 ldr r0,=0x1e00a100
 ldr r0,[r0]
 bl num
 bl t_lost
 bl t_lost2
 bl t_slot
 bl t_6e
 bl t_moved
 bl t_close
 bl t_newapp
 bl t_stuck
 bl t_fail
 ldr r0,=0x84000008
 b t_fc
@ ---------- lost_clean: old 3 MB, new 2 MB
@ clear a table area, r0 base
clr: mov r1,#0
 mov r2,#0
1: str r2,[r0,r1]
 add r1,r1,#4
 cmp r1,#0x10000
 blo 1b
 bx lr
@ fill entry: r0=L1base r1=page r2=pte
put: push {r4-r6,lr}
 mov r4,r0
 mov r5,r1
 mov r6,r2
 lsr r0,r5,#8
 mov r1,#1
 str r1,[r4,r0,lsl #2]
 mov r1,r4
 bl l2loc_a
 and r1,r5,#255
 str r6,[r0,r1,lsl #2]
 pop {r4-r6,pc}
 .equ OLD,0x66800000
 .equ NEW,0x66820000
t_lost: push {r4-r11,lr}
 ldr r0,=OLD
 bl clr
 ldr r0,=NEW
 bl clr
 @ old: pages 8..1023 (4 MB) phys 0x48000000+; new: pages 8..599; page 100 moved; page 101 hole; page 300 other attributes
 mov r4,#8
1: ldr r0,=OLD
 mov r1,r4
 ldr r2,=0x68000032
 add r2,r2,r4,lsl #12
 bl put
 ldr r3,=600
 cmp r4,r3
 bhs 2f
 ldr r0,=NEW
 mov r1,r4
 ldr r2,=0x68000032
 add r2,r2,r4,lsl #12
 cmp r4,#100
 addeq r2,r2,#0x4000000
 cmp r4,#101
 moveq r2,#0
 cmp r4,#300
 orreq r2,r2,#0x200
 bl put
2: add r4,r4,#1
 cmp r4,#1024
 blo 1b
 W TKA+TK_L1,OLD
 W TKA+TK_NMB,4
 W MW+MW_EXT+EX_CLEXIT,0
 ldr r0,=TKA
 ldr r1,=NEW
 mov r2,#3
 ldr r4,=0x11111111
 ldr r5,=0x22222222
 ldr r6,=0x33333333
 ldr r7,=0x44444444
 ldr r8,=0x55555555
 ldr r9,=0x66666666
 ldr r10,=0x77777777
 mov r12,sp
 push {r12}
 bl lost_a
 pop {r12}
 cmp r12,sp
 bne bad
 ldr r0,=0x11111111
 cmp r4,r0
 ldreq r0,=0x22222222
 cmpeq r5,r0
 ldreq r0,=0x33333333
 cmpeq r6,r0
 ldreq r0,=0x44444444
 cmpeq r7,r0
 ldreq r0,=0x55555555
 cmpeq r8,r0
 ldreq r0,=0x66666666
 cmpeq r9,r0
 ldreq r0,=0x77777777
 cmpeq r10,r0
 bne bad
 SAY "lost_clean shrink (426 wanted): cleaned "
 ldr r0,=MW+MW_EXT+EX_CLEXIT
 ldr r0,[r0]
 bl num
 pop {r4-r11,pc}
t_lost2: push {r4-r11,lr}
 W MW+MW_EXT+EX_CLEXIT,0
 ldr r0,=OLD
 bl clr
 mov r4,#8
1: ldr r0,=OLD
 mov r1,r4
 ldr r2,=0x68000032
 add r2,r2,r4,lsl #12
 bl put
 add r4,r4,#1
 cmp r4,#512
 blo 1b
 W TKA+TK_NMB,2
 ldr r0,=NEW
 bl clr
 mov r4,#8
1: ldr r0,=NEW
 mov r1,r4
 ldr r2,=0x68000032
 add r2,r2,r4,lsl #12
 bl put
 add r4,r4,#1
 cmp r4,#768
 blo 1b
 ldr r0,=TKA
 ldr r1,=NEW
 mov r2,#3
 bl lost_a
 SAY "by way so far "
 ldr r0,=MW+MW_EXT+EX_CLWAY
 ldr r0,[r0]
 bl num
 SAY "hold left "
 ldr r0,=SC+SC_HOLD
 ldr r0,[r0]
 bl num
 SAY "lost_clean growth (0 wanted): cleaned "
 ldr r0,=MW+MW_EXT+EX_CLEXIT
 ldr r0,[r0]
 bl num
 pop {r4-r11,pc}
bad: SAY " REGISTERS OR STACK WRONG"
 b .
@ ---------- slot_in
t_slot: push {r4-r11,lr}
 W slotsz,0x40000
 bl unmap
 ldr r1,=0x7000
 ldr r2,=0x80000
 ldr r0,=0x1234
 ldr r3,=0x99
 bl slot_a
 ldr r4,=0x1234
 cmp r0,r4
 cmpeq r1,#0x7000
 cmpeq r2,#0x80000
 cmpeq r3,#0x99
 bne bad
 SAY "slot_in &7000-&80000, slot 256K (64 wanted): mapped "
 ldr r0,=nmap
 ldr r0,[r0]
 bl num
 bl unmap
 ldr r1,=0x9ffc
 ldr r2,=0xa001
 bl slot_a
 SAY "slot_in &9ffc-&a001 (2 wanted): mapped "
 ldr r0,=nmap
 ldr r0,[r0]
 bl num
 bl unmap
 @ through MWC_CacheOp, core 0
 mov r0,#0
 ldr r1,=0x9000
 ldr r2,=0xc000
 bl cacheop0_a
 mrs r4,cpsr
 push {r0,r4}
 SAY "CacheOp 0 on 3 lazy pages: V "
 pop {r0,r4}
 ubfx r0,r4,#28,#1
 bl num
 pop {r4-r11,pc}
unmap: ldr r1,=L2T+32
 mov r2,#0
 ldr r3,=L2T+0x4000
1: str r2,[r1],#4
 cmp r1,r3
 blo 1b
 dsb
 mcr p15,0,r2,c8,c7,0
 dsb
 isb
 ldr r1,=nmap
 str r2,[r1]
 bx lr
@ ---------- a served whole-form sync
now: ldr r0,=0x10011004
 ldr r0,[r0]
 mvn r0,r0
 bx lr
thr: ldr r0,=TH                 @ a thread of TKA, r1 = state
 mov r2,#0
 mov r3,#0
1: str r2,[r0,r3]
 add r3,r3,#4
 cmp r3,#T_SIZE
 blo 1b
 str r1,[r0]
 ldr r1,=TKA
 str r1,[r0,#T_TASK]
 bx lr
t_6e: push {r4-r11,lr}
 bl unmap
 ldr r0,=TKA
 bl clr1
 W TKA+TK_ID,0x68008000
 W TKA+TK_LIMIT,0x48000
 W MW+MW_TASKS,TKA
 mov r9,#0
77: mov r1,#6
 bl thr
 W TH+T_SWI,0x2006E
 W TH+T_CTX+64,0x90000010
 W TH+T_CTX,0x5A5A
 W SC+SC_FWDHEAD,TH
 W SC+SC_FWDTAIL,TH
 ldr r1,=D2+D2_FAULT
 str r9,[r1]
 W SC+SC_HEAD,0
 W SC+SC_TAIL,0
 W SC+SC_LIVE,1
 W MW+MW_EXT+EX_L1N,0
 W MW+MW_EXT+EX_L1BAD,0
 bl now
 mov r8,r0
 bl serve_a
 bl now
 sub r8,r0,r8
 SAY "6E served, core stopped "
 mov r0,r9
 bl numn
 SAY ": state "
 ldr r0,=TH
 ldr r0,[r0]
 bl numn
 SAY " queued "
 ldr r0,=SC+SC_TAIL
 ldr r0,[r0]
 bl numn
 SAY " V "
 ldr r0,=TH+T_CTX+64
 ldr r0,[r0]
 ubfx r0,r0,#28,#1
 bl numn
 SAY " l1 done "
 ldr r0,=MW+MW_EXT+EX_L1N
 ldr r0,[r0]
 bl numn
 SAY " failed "
 ldr r0,=MW+MW_EXT+EX_L1BAD
 ldr r0,[r0]
 bl numn
 SAY " us "
 ldr r0,=MW+MW_TPUS
 ldr r0,[r0]
 DV r0,r8,r0
 bl num
 cmp r9,#0
 moveq r9,#5
 beq 77b
 W D2+D2_FAULT,0
 pop {r4-r11,pc}
clr1: mov r1,#0
 mov r2,#0
1: str r2,[r0,r1]
 add r1,r1,#4
 cmp r1,#TK_SIZE
 blo 1b
 bx lr
@ ---------- Service_MemoryMoved after a shrink of 1 MB of a 16 MB slot
@ whose pages core 0 hasn't touched (lazy; the kernel's lists unusable)
svc: push {lr}                  @ r1 service, r0, r2
 ldr r12,=mwp
 bl svc_a
 pop {pc}
t_moved: push {r4-r11,lr}
 W slotsz,0xF00000-0x8000
 bl unmap
 mov r0,#0x8000              @ &8000 touched only
 ldrb r0,[r0]
 ldr r0,=OLD
 bl clr
 mov r4,#8
1: ldr r0,=OLD
 mov r1,r4
 ldr r2,=0x68000032
 add r2,r2,r4,lsl #12
 bl put
 add r4,r4,#1
 cmp r4,#4096
 blo 1b
 ldr r0,=TKA
 bl clr1
 W TKA+TK_ID,0x68008000
 W TKA+TK_L1,OLD
 W TKA+TK_NMB,16
 W TKA+TK_LIMIT,0x1000000
 W TKA+TK_PART,0x1000000
 W MW+MW_THREADS,0
 W MW+MW_EXT+EX_CLEXIT,0
 W 0x66012000,0
 bl now
 mov r8,r0
 mov r0,#0
 mov r1,#0x4E
 bl svc
 bl now
 sub r8,r0,r8
 SAY "MemoryMoved, 1 MB (256 pages) lost, core 0 has touched one page: cleaned "
 ldr r0,=MW+MW_EXT+EX_CLEXIT
 ldr r0,[r0]
 bl numn
 SAY " left out "
 ldr r0,=MW+MW_EXT+EX_LZPT
 ldr r0,[r0]
 bl numn
 SAY " limit "
 ldr r0,=TKA+TK_LIMIT
 ldr r0,[r0]
 lsr r0,r0,#12
 bl num
 pop {r4-r11,pc}
 .ltorg
@ ---------- Service_WimpCloseDown
tasks2: push {lr}
 ldr r0,=TKA
 bl clr1
 ldr r0,=TKB
 bl clr1
 W MW+MW_TASKS,TKA
 W TKA+TK_NEXT,TKB
 W TKA+TK_ID,0x68008000
 W TKB+TK_ID,0x49008000
 W TKA+TK_WIMP,0x111
 W TKB+TK_WIMP,0x222
 W TKA+TK_EXITSET,1
 W TKA+TK_OLDEXIT,0x12340
 W MW+MW_THREADS,0
 W env,exith_a
 W env+4,TKA
 W freed,0
 W MW+MW_KEPTCD,0
 pop {pc}
show: push {lr}
 SAY " kept "
 ldr r0,=MW+MW_KEPTCD
 ldr r0,[r0]
 bl numn
 SAY " blocks freed "
 ldr r0,=freed
 ldr r0,[r0]
 bl numn
 SAY " handler put back "
 ldr r0,=env
 ldr r0,[r0]
 ldr r1,=0x12340
 cmp r0,r1
 moveq r0,#1
 movne r0,#0
 bl num
 pop {pc}
t_close: push {r4-r11,lr}
 bl unmap
 bl tasks2
 mov r0,#0
 mov r1,#0x53
 ldr r2,=0x111
 bl svc
 SAY "CloseDown, lazy, our handler (1 0 0):"
 bl show
 bl tasks2
 bl unmap
 W env,0x7777
 mov r0,#0
 mov r1,#0x53
 ldr r2,=0x111
 bl svc
 SAY "CloseDown, lazy, handler replaced (0 1 0):"
 bl show
 bl tasks2
 mov r0,#0x8000
 ldrb r0,[r0]
 mov r0,#0
 mov r1,#0x53
 ldr r2,=0x111
 bl svc
 SAY "CloseDown, mapped, our handler (1 0 0):"
 bl show
 pop {r4-r11,pc}
t_newapp: push {r4-r11,lr}
 bl unmap
 bl tasks2
 W TKA+TK_WIMP,0
 mov r1,#0x2A
 mov r0,#0
 bl svc
 SAY "NewApplication, lazy, kept record (0 1 1):"
 bl show
 bl unmap
 bl tasks2
 W TKA+TK_HOLD,1
 mov r1,#0x2A
 mov r0,#0
 bl svc
 SAY "NewApplication, lazy, parked (0 0 0):"
 bl show
 pop {r4-r11,pc}
@ a core that doesn't let go: two records of the same Wimp task
t_stuck: push {r4-r11,lr}
 bl unmap
 bl tasks2
 W TKB+TK_WIMP,0x111
 W env,0x7777
 mov r1,#1
 bl thr
 W MW+MW_THREADS,TH
 W SC+SC_CUR+4,TH
 mov r0,#0
 mov r1,#0x53
 ldr r2,=0x111
 bl now
 mov r8,r0
 mov r0,#0
 mov r1,#0x53
 ldr r2,=0x111
 bl svc
 bl now
 sub r8,r0,r8
 SAY "CloseDown, a core stuck on the first of two (0 1 0):"
 bl show
 SAY "   ms "
 ldr r0,=MW+MW_TPMS
 ldr r0,[r0]
 DV r0,r8,r0
 bl num
 W SC+SC_CUR+4,0
 pop {r4-r11,pc}
@ refresh with no memory: V, stale, limit 0, registers
t_fail: push {r4-r11,lr}
 W MW+MW_THREADS,0
 ldr r0,=TKA
 bl clr1
 W TKA+TK_BLOCK,OLD
 W TKA+TK_LIMIT,0x100000
 W nomem,1
 ldr r0,=TKA
 bl refresh_a
 mrs r4,cpsr
 SAY "refresh, no memory (V 1 stale 1 limit 0): V "
 ubfx r0,r4,#28,#1
 bl numn
 SAY " stale "
 ldr r0,=TKA+TK_STALE
 ldr r0,[r0]
 bl numn
 SAY " limit "
 ldr r0,=TKA+TK_LIMIT
 ldr r0,[r0]
 bl num
 pop {r4-r11,pc}
 .ltorg
t_fc: W D2+D2_SCHED,SC
 W D2+D2_CUR,TH
 W D2+D2_SWIBASE,0x5B140
 W D2+D2_CORE,1
 mov r1,#1
 bl thr
 ldr r0,=D2
 mcr p15,0,r0,c13,c0,4
 ldr r0,=vtab_a
 mcr p15,0,r0,c12,c0,0
 isb
 W 0x1e000104,0xff            @ GICC: priority mask, on
 W 0x1e000100,1
 W 0x1e001000,1
 W 0x1e001f00,0x02000001      @ SGI 1 to this core: pending for ever
 dsb
 mrc p15,0,r0,c12,c1,0
 SAY "ISR IRQ pending "
 mrc p15,0,r0,c12,c1,0
 ubfx r0,r0,#7,#1
 bl num
 msr cpsr_c,#0x90             @ USR, IRQs masked
 isb
 ldr sp,=0x66078000
 .macro CO op,a,b,sw,nm
 SAY "\nm"
 mov r0,#\op
 ldr r1,=\a
 ldr r2,=\b
 msr cpsr_f,#0x10000000
 svcvs #\sw
 mrs r4,cpsr
 ldr r5,=\a
 ldr r6,=\b
 cmp r1,r5
 cmpeq r2,r6
 cmpeq r0,#\op
 moveq r7,#1
 movne r7,#0
 mov r0,r7
 bl numn
 SAY " V "
 ubfx r0,r4,#28,#1
 bl numn
 SAY " T_COP "
 ldr r0,=TH+T_COP
 ldr r0,[r0]
 bl num
 .endm
 .ltorg
 CO 1,0x68000104,0x68123456,0x7B154,"clean 1.1 MB, regs "
 CO 0,0x68000104,0x68123456,0x7B154,"clean+inv 1.1 MB, regs "
 CO 2,0x68000104,0x68123456,0x7B154,"invalidate 1.1 MB, regs "
 b 5f
 .ltorg
5: CO 1,0x68000000,0x68010000,0x7B154,"exactly 64K, regs "
 CO 1,0x68000000,0x680fffff,0x2006E,"sync 1 MB, regs "
 CO 1,0x68000000,0x684fffff,0x2006E,"sync 5 MB, regs "
 SAY "END"
 b .
 .ltorg
 .balign 32
vec: b .
 b vund
 b hsvc
 b vpab
 b vdab
 b .
 b .
 b .
vund: SAY "UNDEF"
 b .
vpab: SAY "PABORT"
 b .
vdab: push {r0-r3,lr}
 mrc p15,0,r0,c6,c0,0
 ldr r1,=slotsz
 ldr r1,[r1]
 add r1,r1,#0x8000
 cmp r0,r1
 bhs 1f
 cmp r0,#0x8000
 blo 1f
 lsr r0,r0,#12
 ldr r1,=L2T
 ldr r2,=0x68000032
 add r2,r2,r0,lsl #12
 str r2,[r1,r0,lsl #2]
 dsb
 ldr r1,=nmap
 ldr r2,[r1]
 add r2,r2,#1
 str r2,[r1]
 pop {r0-r3,lr}
 subs pc,lr,#8
1: mov r4,r0
 mov r5,lr
 SAY "DATA ABORT at "
 mov r0,r4
 bl hex
 SAY " pc "
 mov r0,r5
 bl hex
 ldr r0,=0x84000008

hsvc: push {r4-r6,lr}
 ldr r4,[lr,#-4]
 bic r4,r4,#0xff000000
 bic r4,r4,#0x20000
 mrs r5,spsr
 bic r5,r5,#0x10000000
 cmp r4,#0x40
 beq h40
 cmp r4,#0x5C
 beq h5c
 cmp r4,#0x1E
 beq h1e
 cmp r4,#0x10
 ldreq r1,=slotsz
 ldreq r1,[r1]
 addeq r1,r1,#0x8000
 beq 9f
 ldr r6,=0x400F2
 cmp r4,r6
 moveq r0,#0
9: msr spsr_cxsf,r5
 ldmfd sp!,{r4-r6,pc}^
h40: cmp r0,#11
 bne 9b
 ldr r4,=env
 ldr r6,[r4]
 push {r7}
 ldr r7,[r4,#4]
 cmp r1,#0
 strne r1,[r4]
 strne r2,[r4,#4]
 mov r1,r6
 mov r2,r7
 pop {r7}
 b 9b
h5c: mov r0,#0x8000
 ldr r1,=slotsz
 ldr r1,[r1]
 b 9b
h1e: cmp r0,#6
 bne 1f
 ldr r4,=nomem
 ldr r4,[r4]
 cmp r4,#0
 orrne r5,r5,#0x10000000
 adrne r0,err
 bne 9b
 ldr r2,=0x66300000
 b 9b
1: cmp r0,#7
 ldreq r4,=freed
 ldreq r6,[r4]
 addeq r6,r6,#1
 streq r6,[r4]
 b 9b
err: .word 1
 .asciz "no"
 .balign 4
hex: push {r4,lr}
 ldr r2,=UART
 mov r3,#28
1: lsr r1,r0,r3
 and r1,r1,#15
 cmp r1,#10
 addlo r1,r1,#48
 addhs r1,r1,#55
 str r1,[r2]
 subs r3,r3,#4
 bpl 1b
 pop {r4,pc}
num: push {lr}
 bl numn
 ldr r2,=UART
 mov r1,#10
 str r1,[r2]
 pop {pc}
numn: push {r4,lr}
 ldr r2,=UART
 mov r3,#1
1: mov r1,#10
 mul r4,r3,r1
 cmp r4,r0
 movls r3,r4
 bls 1b
2: DV r1,r0,r3
 mls r0,r1,r3,r0
 add r1,r1,#48
 str r1,[r2]
 mov r1,#10
 DV r3,r3,r1
 cmp r3,#0
 bne 2b
 pop {r4,pc}
puts: ldr r2,=UART
2: ldrb r1,[r0],#1
 cmp r1,#0
 bxeq lr
 str r1,[r2]
 b 2b
 .balign 4
cxb: .word 0,0,0,0
env: .word 0,0
freed: .word 0
slotsz: .word 0
nmap: .word 0
nomem: .word 0
mwp: .word MW
dbdev: .space 68
 .word dbring
dbring: bx lr
 .ltorg
 .balign 4096
img: .incbin "img.bin"
