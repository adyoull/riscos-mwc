@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWCTest40 core-0 part: read the counter (MRRC CNTVCT, which traps and is
@ emulated on the A9) and use VFP between, holding r2-r11 and the flags.
@ Block (words): 0 left, 1 bad, 2 which (0 flags, 2-11 reg, 12 d0, 13 counter
@ went back), 3 seen, 4 expect, 5 done, 6 flag pattern, 7 last lo, 8 last hi,
@ 9-18 r2-r11 patterns, 19 d0 lo pattern, 20 d0 hi pattern, 21 back-steps
	.syntax unified
	.arm
	.fpu	vfpv3
	.global c0cnt
	.type c0cnt,%function
c0cnt:
	push	{r4-r11, lr}
	vpush	{d8}
	mov	r12, r0
	add	r0, r12, #76
	vldr	d0, [r0]
	mov	r0, #0
	vmov	d1, r0, r0
reload:	add	r0, r12, #36
	ldmia	r0, {r2-r11}
loop:	ldr	lr, [r12, #24]
	msr	APSR_nzcvq, lr
	mrrc	p15, 1, r0, r1, c14
	str	r0, [r12, #28]
	str	r1, [r12, #32]
	vadd.f64 d0, d0, d1
	mrs	lr, APSR
	and	lr, lr, #0xF0000000
	ldr	r0, [r12, #24]
	cmp	lr, r0
	movne	r0, #0
	movne	r1, lr
	bne	bad
	.irp	n, 2,3,4,5,6,7,8,9,10,11
	ldr	r0, [r12, #(36 + 4 * (\n - 2))]
	cmp	r\n, r0
	movne	r1, r\n
	movne	r0, #\n
	bne	bad
	.endr
	vmov	r0, r1, d0
	ldr	lr, [r12, #76]
	cmp	r0, lr
	ldreq	lr, [r12, #80]
	cmpeq	r1, lr
	movne	r1, r0
	movne	r0, #12
	bne	bad
next:	ldr	lr, [r12, #20]
	add	lr, lr, #1
	str	lr, [r12, #20]
	ldr	lr, [r12, #0]
	subs	lr, lr, #1
	str	lr, [r12, #0]
	bne	loop
	vpop	{d8}
	pop	{r4-r11, pc}
@ r0 which, r1 value seen
bad:	str	r0, [r12, #8]
	str	r1, [r12, #12]
	cmp	r0, #0
	ldreq	r1, [r12, #24]
	beq	1f
	cmp	r0, #12
	ldreq	r1, [r12, #76]
	beq	1f
	add	r1, r12, #36 - 8
	ldr	r1, [r1, r0, lsl #2]
1:	str	r1, [r12, #16]
	ldr	r1, [r12, #4]
	add	r1, r1, #1
	str	r1, [r12, #4]
	add	r0, r12, #76
	vldr	d0, [r0]
	b	reload
