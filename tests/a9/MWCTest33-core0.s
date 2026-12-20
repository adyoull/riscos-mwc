@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ MWCTest33's core-0 routine: r0 = block. Block: +0 iterations left,
@ +4..+48 patterns for r1..r12, +52 pattern for lr, +56 bad count,
@ +60 last bad register (14 = lr, 16+n = s n), +64 value seen,
@ +68 MRRC reads, +104 saved sp (no VFP: a BASIC CALL has no VFP context)
	.syntax unified
	.arm
	.global	entry
entry:	push	{r0-r12, lr}
	str	sp, [r0, #104]
	adr	r12, body + 1
	bx	r12
back:	pop	{r0-r12, lr}
	bx	lr

	.thumb
	.thumb_func
body:	ldr	r1, [r0, #52]
	mov	lr, r1
	add	r1, r0, #4
	ldmia	r1, {r1-r12}
loop:
	.irp	n, 1,2,3,4,5,6,7,8,9,10,11
	ldr	r12, [r0, #(\n*4)]
	cmp	r\n, r12
	itt	ne
	movne	r12, #\n
	blne	bad
	.endr
	ldr	r12, [r0, #52]
	cmp	lr, r12
	itt	ne
	movne	r12, #14
	blne	bad
	ldr	r12, [r0, #48]
	@ r12 itself, with r1 as the spare
	ldr	r1, [r0, #48]
	cmp	r12, r1
	itt	ne
	movne	r12, #12
	blne	bad
	@ the counter; every 16th round the counter register (MRRC: trapped
	@ and emulated on the ARMX6)
	ldr	r1, [r0, #0]
	subs	r1, r1, #1
	str	r1, [r0, #0]
	beq	out
	tst	r1, #15
	bne	1f
	mrrc	p15, 1, r1, r12, c14
	ldr	r1, [r0, #68]
	adds	r1, r1, #1
	str	r1, [r0, #68]
	ldr	r12, [r0, #48]
1:	ldr	r1, [r0, #4]
	b	loop
out:	ldr	r1, [r0, #104]		@ back to the ARM entry
	mov	sp, r1
	adr.w	r1, back
	bx	r1
bad:	@ r12 = which; the value is lost for r12 itself: record and repair
	str	r12, [r0, #60]
	ldr	r12, [r0, #56]
	adds	r12, r12, #1
	str	r12, [r0, #56]
	push	{r1}
	ldr	r1, [r0, #52]
	mov	lr, r1
	pop	{r1}
	add	r12, r0, #4
	ldmia	r12, {r1-r12}
	b	loop
