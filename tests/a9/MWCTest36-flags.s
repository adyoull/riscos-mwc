@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
	.syntax unified
	.arm
	.global c0flag
	.type c0flag,%function
c0flag:	push	{r4-r11, lr}
	mov	r4, #0
loop:	add	r5, r0, #20
	ldr	r1, [r5, r4, lsl #2]
	add	r4, r4, #1
	cmp	r4, #5
	moveq	r4, #0
	msr	APSR_nzcvq, r1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mov	r2, r2
	add	r3, r3, #1
	mrs	r2, APSR
	and	r2, r2, #0xF0000000
	cmp	r2, r1
	beq	1f
	str	r2, [r0, #8]
	str	r1, [r0, #12]
	ldr	r6, [r0, #4]
	add	r6, r6, #1
	str	r6, [r0, #4]
1:	ldr	r6, [r0, #16]
	add	r6, r6, #1
	str	r6, [r0, #16]
	ldr	r6, [r0, #0]
	subs	r6, r6, #1
	str	r6, [r0, #0]
	bne	loop
	pop	{r4-r11, pc}
