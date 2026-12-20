@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
	.syntax unified
	.arm
	.global c0chk
	.type c0chk,%function
c0chk:	push	{r4-r11, lr}
	sub	sp, sp, #8
reload:	ldr	lr, [r0, #80]
	add	r12, r0, #32
	ldmia	r12, {r1-r12}
loop:
	ldr	r12, [r0, #32]
	cmp	r1, r12
	beq	1f
	str	r1, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #1
	b	bad
1:
	ldr	r12, [r0, #36]
	cmp	r2, r12
	beq	1f
	str	r2, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #2
	b	bad
1:
	ldr	r12, [r0, #40]
	cmp	r3, r12
	beq	1f
	str	r3, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #3
	b	bad
1:
	ldr	r12, [r0, #44]
	cmp	r4, r12
	beq	1f
	str	r4, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #4
	b	bad
1:
	ldr	r12, [r0, #48]
	cmp	r5, r12
	beq	1f
	str	r5, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #5
	b	bad
1:
	ldr	r12, [r0, #52]
	cmp	r6, r12
	beq	1f
	str	r6, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #6
	b	bad
1:
	ldr	r12, [r0, #56]
	cmp	r7, r12
	beq	1f
	str	r7, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #7
	b	bad
1:
	ldr	r12, [r0, #60]
	cmp	r8, r12
	beq	1f
	str	r8, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #8
	b	bad
1:
	ldr	r12, [r0, #64]
	cmp	r9, r12
	beq	1f
	str	r9, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #9
	b	bad
1:
	ldr	r12, [r0, #68]
	cmp	r10, r12
	beq	1f
	str	r10, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #10
	b	bad
1:
	ldr	r12, [r0, #72]
	cmp	r11, r12
	beq	1f
	str	r11, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #11
	b	bad
1:
	ldr	r12, [r0, #80]
	cmp	lr, r12
	beq	1f
	str	lr, [r0, #12]
	str	r12, [r0, #16]
	mov	r12, #14
	b	bad
1:
	ldr	r12, [r0, #76]
	str	r1, [sp]
	ldr	r1, [r0, #76]
	cmp	r12, r1
	ldr	r1, [sp]
	beq	1f
	str	r12, [r0, #12]
	mov	r12, #12
	b	bad
1:
	str	r1, [sp]
	ldr	r1, [r0, #20]
	add	r1, r1, #1
	str	r1, [r0, #20]
	ldr	r1, [r0, #0]
	subs	r1, r1, #1
	str	r1, [r0, #0]
	ldr	r1, [sp]
	bne	loop
	add	sp, sp, #8
	pop	{r4-r11, pc}
bad:	str	r12, [r0, #8]
	ldr	r12, [r0, #4]
	add	r12, r12, #1
	str	r12, [r0, #4]
	b	reload
