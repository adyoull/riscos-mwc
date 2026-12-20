@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWCTest39 core-0 part: first-touch stores with registers and flags held.
@ Block (words): 0 left, 1 bad, 2 which, 3 seen, 4 expect, 5 done, 6 addr,
@ 7 end, 8 flag pattern, 9-19 r1-r11 patterns, 20 variant, 21 flags seen,
@ 22-25 d16-d17 pattern (16 bytes).
@ Each round: set the flags, store to the next fresh page (one of 4 kinds:
@ STR, STRD, STM, VST1), then check the flags and r1-r11. A page that isn't
@ mapped yet aborts, and the store is done by the abort handling (the
@ kernel's AbortTrap emulation for an abortable area).
	.syntax unified
	.arm
	.fpu	neon
	.global c0touch
	.type c0touch,%function
c0touch:
	push	{r4-r11, lr}
	add	r12, r0, #88
	vld1.32	{d16-d17}, [r12]
reload:	add	r12, r0, #36
	ldmia	r12, {r1-r11}
loop:	ldr	r12, [r0, #24]
	ldr	lr, [r0, #28]
	cmp	r12, lr
	bhs	out
	ldr	lr, [r0, #32]
	msr	APSR_nzcvq, lr
	ldr	lr, [r0, #80]
	add	pc, pc, lr, lsl #3
	nop
	str	r3, [r12]
	b	after
	strd	r4, r5, [r12, #8]
	b	after
	stmia	r12, {r6-r9}
	b	after
	vst1.32	{d16-d17}, [r12]
	b	after
after:	mrs	lr, APSR
	and	lr, lr, #0xF0000000
	str	lr, [r0, #84]
	ldr	r12, [r0, #32]
	cmp	lr, r12
	movne	lr, #0
	bne	bad
	.irp	n, 1,2,3,4,5,6,7,8,9,10,11
	ldr	r12, [r0, #(32 + 4 * \n)]
	cmp	r\n, r12
	movne	lr, #\n
	movne	r12, r\n
	bne	badr
	.endr
next:	ldr	r12, [r0, #24]
	add	r12, r12, #4096
	str	r12, [r0, #24]
	ldr	lr, [r0, #80]
	add	lr, lr, #1
	and	lr, lr, #3
	str	lr, [r0, #80]
	ldr	lr, [r0, #20]
	add	lr, lr, #1
	str	lr, [r0, #20]
	ldr	lr, [r0, #0]
	subs	lr, lr, #1
	str	lr, [r0, #0]
	bne	loop
out:	pop	{r4-r11, pc}
@ lr = 0: the flags (seen at [84]); else register lr, value r12
bad:	ldr	r12, [r0, #84]
badr:	str	lr, [r0, #8]
	str	r12, [r0, #12]
	ldr	r12, [r0, #32]
	cmp	lr, #0
	addne	r12, r0, #32
	ldrne	r12, [r12, lr, lsl #2]
	str	r12, [r0, #16]
	ldr	r12, [r0, #4]
	add	r12, r12, #1
	str	r12, [r0, #4]
	ldr	r12, [r0, #24]
	add	r12, r12, #4096
	str	r12, [r0, #24]
	ldr	lr, [r0, #80]
	add	lr, lr, #1
	and	lr, lr, #3
	str	lr, [r0, #80]
	b	reload
