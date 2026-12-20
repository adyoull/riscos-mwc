@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
	.syntax unified
	.arm
	.fpu neon-vfpv3
	.global c0loop
	.type c0loop,%function
c0loop:	push	{r4-r11, lr}
	vpush	{d8-d15}
	mov	r12, r0
	str	sp, [r12, #20]
	sub	r0, sp, #1024
	ldr	r1, =0xC0DEF00D
	mov	r2, #256
1:	str	r1, [r0], #4
	subs	r2, r2, #1
	bne	1b
reload:	add	r0, r12, #64
	vldmia	r0!, {d0-d15}
	vldmia	r0, {d16-d31}
	add	r0, r12, #32
	ldmia	r0, {r4-r11}
loop:
	vmov	r0, r1, d0
	ldr	r2, [r12, #64]
	ldr	r3, [r12, #64+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #0
	bne	bad
	vmov	r0, r1, d1
	ldr	r2, [r12, #72]
	ldr	r3, [r12, #72+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #1
	bne	bad
	vmov	r0, r1, d2
	ldr	r2, [r12, #80]
	ldr	r3, [r12, #80+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #2
	bne	bad
	vmov	r0, r1, d3
	ldr	r2, [r12, #88]
	ldr	r3, [r12, #88+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #3
	bne	bad
	vmov	r0, r1, d4
	ldr	r2, [r12, #96]
	ldr	r3, [r12, #96+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #4
	bne	bad
	vmov	r0, r1, d5
	ldr	r2, [r12, #104]
	ldr	r3, [r12, #104+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #5
	bne	bad
	vmov	r0, r1, d6
	ldr	r2, [r12, #112]
	ldr	r3, [r12, #112+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #6
	bne	bad
	vmov	r0, r1, d7
	ldr	r2, [r12, #120]
	ldr	r3, [r12, #120+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #7
	bne	bad
	vmov	r0, r1, d8
	ldr	r2, [r12, #128]
	ldr	r3, [r12, #128+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #8
	bne	bad
	vmov	r0, r1, d9
	ldr	r2, [r12, #136]
	ldr	r3, [r12, #136+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #9
	bne	bad
	vmov	r0, r1, d10
	ldr	r2, [r12, #144]
	ldr	r3, [r12, #144+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #10
	bne	bad
	vmov	r0, r1, d11
	ldr	r2, [r12, #152]
	ldr	r3, [r12, #152+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #11
	bne	bad
	vmov	r0, r1, d12
	ldr	r2, [r12, #160]
	ldr	r3, [r12, #160+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #12
	bne	bad
	vmov	r0, r1, d13
	ldr	r2, [r12, #168]
	ldr	r3, [r12, #168+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #13
	bne	bad
	vmov	r0, r1, d14
	ldr	r2, [r12, #176]
	ldr	r3, [r12, #176+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #14
	bne	bad
	vmov	r0, r1, d15
	ldr	r2, [r12, #184]
	ldr	r3, [r12, #184+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #15
	bne	bad
	vmov	r0, r1, d16
	ldr	r2, [r12, #192]
	ldr	r3, [r12, #192+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #16
	bne	bad
	vmov	r0, r1, d17
	ldr	r2, [r12, #200]
	ldr	r3, [r12, #200+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #17
	bne	bad
	vmov	r0, r1, d18
	ldr	r2, [r12, #208]
	ldr	r3, [r12, #208+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #18
	bne	bad
	vmov	r0, r1, d19
	ldr	r2, [r12, #216]
	ldr	r3, [r12, #216+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #19
	bne	bad
	vmov	r0, r1, d20
	ldr	r2, [r12, #224]
	ldr	r3, [r12, #224+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #20
	bne	bad
	vmov	r0, r1, d21
	ldr	r2, [r12, #232]
	ldr	r3, [r12, #232+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #21
	bne	bad
	vmov	r0, r1, d22
	ldr	r2, [r12, #240]
	ldr	r3, [r12, #240+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #22
	bne	bad
	vmov	r0, r1, d23
	ldr	r2, [r12, #248]
	ldr	r3, [r12, #248+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #23
	bne	bad
	vmov	r0, r1, d24
	ldr	r2, [r12, #256]
	ldr	r3, [r12, #256+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #24
	bne	bad
	vmov	r0, r1, d25
	ldr	r2, [r12, #264]
	ldr	r3, [r12, #264+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #25
	bne	bad
	vmov	r0, r1, d26
	ldr	r2, [r12, #272]
	ldr	r3, [r12, #272+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #26
	bne	bad
	vmov	r0, r1, d27
	ldr	r2, [r12, #280]
	ldr	r3, [r12, #280+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #27
	bne	bad
	vmov	r0, r1, d28
	ldr	r2, [r12, #288]
	ldr	r3, [r12, #288+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #28
	bne	bad
	vmov	r0, r1, d29
	ldr	r2, [r12, #296]
	ldr	r3, [r12, #296+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #29
	bne	bad
	vmov	r0, r1, d30
	ldr	r2, [r12, #304]
	ldr	r3, [r12, #304+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #30
	bne	bad
	vmov	r0, r1, d31
	ldr	r2, [r12, #312]
	ldr	r3, [r12, #312+4]
	cmp	r0, r2
	cmpeq	r1, r3
	movne	r0, #31
	bne	bad
	ldr	r2, [r12, #32]
	cmp	r4, r2
	movne	r0, #104
	bne	bad
	ldr	r2, [r12, #36]
	cmp	r5, r2
	movne	r0, #105
	bne	bad
	ldr	r2, [r12, #40]
	cmp	r6, r2
	movne	r0, #106
	bne	bad
	ldr	r2, [r12, #44]
	cmp	r7, r2
	movne	r0, #107
	bne	bad
	ldr	r2, [r12, #48]
	cmp	r8, r2
	movne	r0, #108
	bne	bad
	ldr	r2, [r12, #52]
	cmp	r9, r2
	movne	r0, #109
	bne	bad
	ldr	r2, [r12, #56]
	cmp	r10, r2
	movne	r0, #110
	bne	bad
	ldr	r2, [r12, #60]
	cmp	r11, r2
	movne	r0, #111
	bne	bad
	ldr	r0, [r12, #0]
	subs	r0, r0, #1
	str	r0, [r12, #0]
	beq	out
	tst	r0, #255
	bne	loop
	ldr	r0, [r12, #12]
	add	r0, r0, #1
	str	r0, [r12, #12]
	sub	r0, sp, #1024
	ldr	r1, =0xC0DEF00D
	mov	r2, #256
2:	ldr	r3, [r0]
	cmp	r3, r1
	beq	3f
	str	r1, [r0]
	ldr	r3, [r12, #16]
	add	r3, r3, #1
	str	r3, [r12, #16]
3:	add	r0, r0, #4
	subs	r2, r2, #1
	bne	2b
	b	loop
bad:	str	r0, [r12, #8]
	ldr	r0, [r12, #4]
	add	r0, r0, #1
	str	r0, [r12, #4]
	b	reload
out:	vpop	{d8-d15}
	pop	{r4-r11, pc}
	.ltorg
