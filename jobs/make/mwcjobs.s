@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWCJobs' engine: the part that runs on the worker cores (and on core 0
@ when there's no MWC). Position independent; genwords.py turns it into the
@ words in c.mwcjobs and in the BASIC library.
@ Job block: +0 next item, +4 items, +8 left, +12 function, +16 its argument,
@ +20 poll word (0: none), +24 non-zero: with MWC, +28 XMWC_FutexWake
	.arch	armv7-a
	.arm
start:	b	thread			@ +0 a thread's entry: r0 -> {job, stack limit}
	b	run			@ +4 run (r0 = job, r1 = most items to do) -> r0 done
	b	callswi			@ +8 (r0 = SWI number, r1 -> 10 registers) -> r0 = 0 or the error
	b	lock			@ +12 (r0 -> lock word, r1 = XMWC_Info, or 0 without MWC)
	b	unlock			@ +16 (the same)
thread:	stmfd	sp!, {r4, lr}
	ldr	r10, [r0, #4]		@ sl, as APCS code that checks its stack needs
	mov	r11, #0
	ldr	r0, [r0]
	mvn	r1, #0x80000000
	bl	run
	ldmfd	sp!, {r4, pc}		@ back to MWC: the thread ends

run:	stmfd	sp!, {r3-r7, lr}
	mov	r4, r0
	mov	r5, r1
	mov	r6, #0
	ldr	r7, [r4, #24]
1:	cmp	r6, r5
	bge	9f
	ldr	r2, [r4, #4]
	cmp	r7, #0
	beq	3f
2:	ldrex	r1, [r4]		@ take the next item
	cmp	r1, r2
	bge	9f
	add	r3, r1, #1
	strex	r12, r3, [r4]
	cmp	r12, #0
	bne	2b
	b	4f
3:	ldr	r1, [r4]		@ (one core, any ARM)
	cmp	r1, r2
	bge	9f
	add	r3, r1, #1
	str	r3, [r4]
4:	ldr	r0, [r4, #16]
	ldr	r12, [r4, #12]
	mov	lr, pc
	mov	pc, r12			@ function (argument, item)
	add	r6, r6, #1
	add	r0, r4, #8
	cmp	r7, #0
	beq	6f
	dmb				@ its results first, then "one less"
5:	ldrex	r1, [r0]
	sub	r1, r1, #1
	strex	r12, r1, [r0]
	cmp	r12, #0
	bne	5b
	cmp	r1, #0
	bne	1b
	dmb
	ldr	r2, [r4, #20]		@ the last one: tell core 0
	cmp	r2, #0
	movne	r1, #1
	strne	r1, [r2]
	mvn	r1, #0x80000000
	ldr	r12, [r4, #28]
	swi	0x20071			@ XOS_CallASWIR12: MWC_FutexWake (left, all)
	b	9f
6:	ldr	r1, [r0]
	subs	r1, r1, #1
	str	r1, [r0]
	bne	1b
	ldr	r2, [r4, #20]
	cmp	r2, #0
	movne	r1, #1
	strne	r1, [r2]
9:	mov	r0, r6
	ldmfd	sp!, {r3-r7, pc}

@ A SWI from C, on any core. (_kernel_swi keeps its errors in the C library's
@ own data, which it finds through sl: not on a worker.)
callswi: stmfd	sp!, {r1, r4-r9, lr}
	orr	r12, r0, #0x20000
	ldmia	r1, {r0-r9}
	swi	0x20071			@ XOS_CallASWIR12
	ldr	r12, [sp]
	stmia	r12, {r0-r9}
	movvc	r0, #0
	ldmfd	sp!, {r1, r4-r9, pc}

@ A lock: 0 free, 1 held, 2 held and someone may be asleep on it.
lock:	cmp	r1, #0
	moveq	pc, lr			@ no MWC: nothing else is running
	stmfd	sp!, {r4, r5, r6, lr}
	mov	r4, r0
	add	r5, r1, #3		@ MWC_FutexWait
	mov	r6, #1
1:	ldrex	r2, [r4]
	cmp	r2, #0
	bne	2f
	strex	r3, r6, [r4]
	cmp	r3, #0
	bne	1b
	dmb
	ldmfd	sp!, {r4, r5, r6, pc}
2:	mov	r6, #2
	cmp	r2, #2
	beq	3f
	strex	r3, r6, [r4]
	cmp	r3, #0
	bne	1b
3:	mov	r0, r4
	mov	r1, #2
	mov	r2, #0
	mov	r3, #0
	mov	r12, r5
	swi	0x20071			@ (core 0 doesn't sleep: it looks again)
	b	1b

unlock:	cmp	r1, #0
	moveq	pc, lr
	stmfd	sp!, {r4, lr}
	mov	r3, #0
	dmb
1:	ldrex	r2, [r0]
	strex	r12, r3, [r0]
	cmp	r12, #0
	bne	1b
	cmp	r2, #2
	addeq	r12, r1, #4		@ MWC_FutexWake
	moveq	r1, #1
	swieq	0x20071
	ldmfd	sp!, {r4, pc}

@ The same as callswi, and the C flag too: r2 -> a word for it. (At the end, so that nothing else moves: c.mwcjobs
@ finds it from there, 14 words back.)
callswic: stmfd	sp!, {r1-r9, lr}
	orr	r12, r0, #0x20000
	ldmia	r1, {r0-r9}
	cmp	r12, #0			@ C set, as _kernel_swi_c has it, for a SWI that leaves it alone
	swi	0x20071
	ldr	r12, [sp]
	stmia	r12, {r0-r9}
	ldr	r12, [sp, #4]
	mov	r1, #0
	movcs	r1, #1
	movvs	r1, #0			@ (as _kernel_swi_c)
	str	r1, [r12]
	movvc	r0, #0
	ldmfd	sp!, {r1-r9, pc}
