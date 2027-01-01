@ MWC for RISC OS on Linux (MWCL) 1.35 (30 Dec 2026), interface level 17:
@ the module header and the code that has to be assembler. The version
@ follows native (MWC_VERSION in mwcl.h; the help string below).
@ The native MWC (mwc.s and src/, at the repository's root) is the source of truth for
@ the interface; this build gives the same SWIs, with the same version
@ numbers, on RISC OS on Linux, where aux threads are Linux threads in a
@ helper process forked from RISC OS for each task (see mwcl.c, helper.c).
@
@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

	.syntax	unified
	.arm
	.fpu	vfpv3
	.section .text.header, "ax"
	.global	module_start
module_start:
	.word	0				@ start
	.word	cm_init - module_start
	.word	cm_final - module_start
	.word	service - module_start
	.word	title - module_start
	.word	help - module_start
	.word	commands - module_start
	.word	0x5B140				@ SWI chunk (ROOL allocation, 17 Dec 2026)
	.word	cm_swi - module_start
	.word	swi_names - module_start
	.word	0
	.word	0				@ messages file
	.word	flags - module_start

title:	.asciz	"MWC"
help:	.asciz	"MWC\t\t1.35 (30 Dec 2026) \251 Andrew Youll, RISC OS on Linux"
	.align	2
swi_names:
	.ascii	"MWC\0"
	.ascii	"Info\0ThreadCreate\0ThreadExit\0FutexWait\0FutexWake\0Yield\0"
	.ascii	"ThreadInfo\0ThreadFree\0Kill\0Park\0Resume\0TaskExit\0Refresh\0"
	.ascii	"SetFaultWord\0ReadCounter\0ReadStats\0EnumThreads\0SetThreadName\0"
	.ascii	"ReadThread\0ReadCore0\0CacheOp\0Core0Wait\0ThreadSuspend\0"
	.ascii	"ThreadResume\0SetForwardWord\0CurrentCore\0SetFaultEntry\0ResumeContext\0"
	.ascii	"SetPriority\0"
	.byte	0
	.align	2
@ (1.09) native's other commands: *MWCKill works here; the rest are for
@ native hardware (the i.MX6's clock and regulators, core 0's interrupts,
@ the doorbells, V3D waits) and only say so here, so launchers and scripts
@ written for native MWC behave the same
	.macro	ROLCMD	name, index, info, syn, help
	.asciz	"\name"
	.align	2
	.word	cm_command_\index - module_start
	.word	\info
	.word	\syn - module_start
	.word	\help - module_start
	.endm
commands:
	ROLCMD	MWCInfo, 0, 0x00010000, syn_info, help_info
	ROLCMD	MWCKill, 1, 0x00010001, syn_kill, help_kill
	ROLCMD	MWCWatchdog, 2, 0x00020000, syn_wdog, help_na
	ROLCMD	MWCProbe, 3, 0x00010000, syn_prb, help_na
	ROLCMD	MWCHist, 4, 0x00020000, syn_hist, help_na
	ROLCMD	MWCWatch, 5, 0x00020000, syn_watch, help_na
	ROLCMD	MWCDoorbell, 6, 0x00010000, syn_db, help_na
	ROLCMD	MWCClockHold, 7, 0x00010000, syn_ch, help_na
	ROLCMD	MWCVoltage, 8, 0x00010000, syn_volt, help_na
	ROLCMD	MWCClockCap, 9, 0x00010000, syn_cap, help_na
	.word	0
help_info:
	.asciz	"*MWCInfo shows MWC's helper processes and threads (RISC OS on Linux build). *MWCInfo reset clears the forward timings.\r"
syn_info:
	.asciz	"Syntax: *MWCInfo [reset]"
help_kill:
	.asciz	"*MWCKill stops an MWC thread (by its handle, in hex) or all of them.\r"
syn_kill:
	.asciz	"Syntax: *MWCKill <handle> | all"
help_na:
	.asciz	"This command is for native MWC's hardware (the CPU clock and regulators, core 0's interrupts, the doorbells, GPU waits). On RISC OS on Linux, Linux runs the cores and sets their speed, so here it does nothing and says so.\r"
syn_wdog:
	.asciz	"Syntax: *MWCWatchdog [on [<seconds>] | off | test]"
syn_prb:
	.asciz	"Syntax: *MWCProbe [on | off | auto]"
syn_hist:
	.asciz	"Syntax: *MWCHist [<n> | freeze | on | find <address>]"
syn_watch:
	.asciz	"Syntax: *MWCWatch [<address> <length> | off | save <file>]"
syn_db:
	.asciz	"Syntax: *MWCDoorbell [on | off]"
syn_ch:
	.asciz	"Syntax: *MWCClockHold [on | off]"
syn_volt:
	.asciz	"Syntax: *MWCVoltage [+<mV> | off]"
syn_cap:
	.asciz	"Syntax: *MWCClockCap [<MHz> | off]"
	.align	2
flags:	.word	1				@ 32-bit compatible

@ Service calls: Service_WimpCloseDown (&53): a task's threads end with it;
@ Service_DynamicAreaRemove (&91): helpers drop their mappings of it
	.word	service_table - module_start
service:
	mov	r0, r0
	teq	r1, #0x53
	teqne	r1, #0x87
	teqne	r1, #0x88
	teqne	r1, #0x2A
	teqne	r1, #0x91
	movne	pc, lr
service_handler:
	b	cm_service
service_table:
	.word	0
	.word	service_handler - module_start
	.word	0x2A
	.word	0x53
	.word	0x87
	.word	0x88
	.word	0x91
	.word	0

	.include "cmodule.inc"
	CM_COMMAND 0
	CM_COMMAND 1
	CM_COMMAND 2
	CM_COMMAND 3
	CM_COMMAND 4
	CM_COMMAND 5
	CM_COMMAND 6
	CM_COMMAND 7
	CM_COMMAND 8
	CM_COMMAND 9

@ =========================================================================
@ Linux system calls, through the HAL's gateway (&20800038: SVC 0; BX lr),
@ the one SVC the seccomp filter (and the fast SWI entry) passes to Linux.
@ Works in the RISC OS process and in a helper alike.
@ int lsys(int nr, a, b, c, d, e, f)  (a-d in r1-r4... see below)
@ C prototype: int lsys6(unsigned a, unsigned b, unsigned c, unsigned d,
@                        unsigned e, unsigned f, int nr)
	.global	lsys6
lsys6:
	stmfd	sp!, {r4-r7, lr}
	ldr	r4, [sp, #20]			@ e
	ldr	r5, [sp, #24]			@ f
	ldr	r7, [sp, #28]			@ nr
	ldr	ip, =0x20800038
	blx	ip
	ldmfd	sp!, {r4-r7, pc}

@ (1.18) void mwcl_end(volatile uint32_t *state, uint32_t v): this thread's
@ end: every signal blocked, its state stored, its joiners woken, and exit,
@ with no use of its stack from the store on (a joiner may free it at once).
	.global	mwcl_end
mwcl_end:
	mov	r9, #0
	b	1f
@ (1.21) void mwcl_end_fault(state, v, pid, iov, n, ending): as mwcl_end, and
@ between the state and the wake, still off the stack, the task is told: n
@ words (its fault word, its forward word) are written with
@ process_vm_writev, which gives an error where a store would fault, with
@ every signal blocked, and take the helper with it. iov: two local entries,
@ then two remote ones, in the thread's record. Core 0, told of a fault, must
@ find the state saying so. Then *ending is cleared: MWC_ThreadFree waits for
@ that, so the word never names a freed record.
	.global	mwcl_end_fault
mwcl_end_fault:
	mov	r9, r2				@ (never 0)
	mov	r10, r3
	ldr	r11, [sp]
	ldr	r4, [sp, #4]
1:	mov	r5, r0
	mov	r6, r1
	ldr	r8, =0x20800038
	mov	r0, #2				@ SIG_SETMASK
	adr	r1, mwcl_allsigs
	mov	r2, #0
	mov	r3, #8
	mov	r7, #175			@ rt_sigprocmask
	blx	r8
	str	r6, [r5]
	dmb	ish
	cmp	r9, #0				@ a fault?
	beq	2f
	cmp	r11, #0
	beq	3f
	mov	r0, r9
	mov	r9, r4
	mov	r6, r5
	mov	r1, r10
	mov	r2, r11
	add	r3, r10, #16
	mov	r4, r11
	mov	r5, #0
	ldr	r7, =377			@ process_vm_writev
	blx	r8
	mov	r5, r6
	mov	r4, r9
3:	dmb	ish
	mov	r1, #0
	str	r1, [r4]
	dmb	ish
2:	mov	r0, r5
	mov	r1, #1				@ FUTEX_WAKE
	mvn	r2, #0x80000000			@ all of them
	mov	r3, #0
	mov	r7, #240
	blx	r8
1:	mov	r0, #0
	mov	r7, #1				@ exit (this thread)
	blx	r8
	b	1b
	.balign	8
mwcl_allsigs: .word	0xFFFFFFFF, 0xFFFFFFFF
	.ltorg

@ (1.18) oserror *swix_serve(unsigned swi, regs *r, uint32_t *flags): as
@ swix_regs, with the caller's flags in (V clear) and the SWI's out: C is a
@ result of some SWIs (OS_BGet's end of file), and the others keep it.
	.global	swix_serve
swix_serve:
	stmfd	sp!, {r1, r2, r4-r11, lr}
	orr	r12, r0, #0x20000
	ldr	r3, [r2]
	bic	r3, r3, #0x10000000
	msr	CPSR_f, r3
	ldmia	r1, {r0-r9}
	swi	0x20071				@ XOS_CallASWIR12
	ldr	r12, [sp]
	stmia	r12, {r0-r9}
	ldr	r12, [sp, #4]
	mrs	r3, CPSR
	str	r3, [r12]
	movvc	r0, #0
	ldmfd	sp!, {r1, r2, r4-r11, pc}

@ int mwcl_fork(void (*child)(void *), void *stack_top, void *arg):
@ fork; the parent gets the pid (or -errno); the child switches to its own
@ stack and calls child(arg), which never returns.
	.global	mwcl_fork
mwcl_fork:
	stmfd	sp!, {r4-r7, lr}
	mov	r4, r0
	mov	r5, r1
	mov	r6, r2
	mov	r7, #2				@ fork
	ldr	ip, =0x20800038
	blx	ip
	cmp	r0, #0
	ldmnefd	sp!, {r4-r7, pc}
	mov	sp, r5
	mov	r0, r6
	blx	r4
1:	b	1b

@ int mwcl_clone(unsigned flags, void *sp, void *tls): a new thread in this
@ (helper) process, on the given stack, starting at thread_start; its record
@ is in mwcl_new_thread (the creator waits until the thread has taken it).
@ The creator gets the tid (or -errno).
	.global	mwcl_clone
	.extern	thread_begin
mwcl_clone:
	stmfd	sp!, {r4-r7, lr}
	mov	r3, r2				@ tls
	mov	r2, #0				@ parent tid pointer
	mov	r4, #0				@ child tid pointer
	mov	r7, #120			@ clone
	ldr	ip, =0x20800038
	blx	ip
	cmp	r0, #0
	ldmnefd	sp!, {r4-r7, pc}
	b	thread_start			@ (the child, on its own stack)
	.ltorg

@ int mwcl_clone_fn(unsigned flags, void *sp, void (*fn)(void)): a helper's
@ own thread (no record, no SWIs): it runs fn on the given stack.
	.global	mwcl_clone_fn
mwcl_clone_fn:
	stmfd	sp!, {r4-r7, lr}
	mov	r5, r2				@ fn (kept in the child)
	mov	r2, #0
	mov	r3, #0
	mov	r4, #0
	mov	r7, #120			@ clone
	ldr	ip, =0x20800038
	blx	ip
	cmp	r0, #0
	ldmnefd	sp!, {r4-r7, pc}
	blx	r5				@ (the child: never returns)
5:	b	5b
	.ltorg

@ The new thread takes its record from mwcl_new_thread.
	.global	mwcl_new_thread
thread_start:
	mov	r0, #0
	vmsr	fpscr, r0			@ FPSCR 0, as native MWC's threads
	ldr	r0, 2f
1:	add	r0, r0, pc
	ldr	r0, [r0]			@ the record
	bl	thread_begin			@ -> entry, arg, lr (never returns)
3:	b	3b
2:	.word	mwcl_new_thread - (1b + 8)

@ Called by thread_begin: r0 entry, r1 arg; the thread returns into
@ thread_ret with its result in r0.
	.global	mwcl_enter
mwcl_enter:
	mov	ip, r0
	mov	r0, r1
	adr	lr, thread_ret
	bx	ip
thread_ret:
	bl	thread_return			@ (C: never returns)
4:	b	4b

@ =========================================================================
@ The helper's SWI entry: the fast SWI entry (prctl PR_RISCOS_SWI) or a
@ SIGSYS from seccomp. r1 = siginfo, r2 = a ucontext with r0-r15 and the
@ CPSR from +32, on the thread's stack below the registers it saved.
@ helper_swi (C) answers it in the frame; then we go back into the thread.
	.global	hswi_entry
	.extern	helper_swi
hswi_entry:
	add	r4, r2, #32			@ r0-r15, CPSR
	mov	r5, sp
	bic	sp, sp, #7
	mov	r0, r4
	bl	helper_swi
	mov	sp, r5
	ldr	r1, [r4, #64]			@ the caller's flags (C may change V)
	msr	CPSR_fs, r1			@ (level 14: and GE)
	ldmia	r4, {r0-r15}			@ back to the caller (sp, pc too)

@ The helper's fault and signal handlers (SA_SIGINFO): r0 signo, r1
@ siginfo, r2 ucontext. They call helper_signal (C); if it returns, the
@ thread goes on through rt_sigreturn (the HAL's signal_exit, &20800034,
@ is "MOV r7, #rt_sigreturn" then the gateway's SVC).
	.global	hsig_entry, hsig_restorer
	.extern	helper_signal
hsig_entry:
	stmfd	sp!, {r4, lr}
	bl	helper_signal
	ldmfd	sp!, {r4, pc}
hsig_restorer:
	mov	r7, #173			@ rt_sigreturn
	ldr	ip, =0x20800038
	bx	ip
	.ltorg

@ =========================================================================
@ Core 0: SIGUSR2 from a helper is the HAL's IRQ device 524. The device
@ vector handler clears it (HAL_IRQClear through the address OS_Hardware 1
@ gave) and adds a callback; the callback serves forwarded SWIs.
@ r12 = the module's private word
	.global	irq524_handler, mwcl_halclear, mwcl_halclear_sb
	.extern	serve_callback
irq524_handler:
	stmfd	sp!, {r0-r3, r9, r12, lr}
	ldr	r9, mwcl_halclear_sb
	ldr	ip, mwcl_halclear
	mov	r0, #524
	cmp	ip, #0
	blxne	ip
	ldr	r12, [sp, #20]
	bl	add_callback
	ldmfd	sp!, {r0-r3, r9, r12, pc}

@ add_callback: r12 = private word; once until it runs
	.global	add_callback, mwcl_cb_pending
add_callback:
	stmfd	sp!, {r0-r1, lr}
	ldr	r0, mwcl_cb_pending
	cmp	r0, #0
	bne	1f
	mov	r0, #1
	str	r0, mwcl_cb_pending
	adr	r0, callback
	mov	r1, r12
	swi	0x20054				@ XOS_AddCallBack
	movvs	r0, #0
	strvs	r0, mwcl_cb_pending
1:	ldmfd	sp!, {r0-r1, pc}

callback:
	stmfd	sp!, {r0-r12, lr}
	mov	r0, #0
	str	r0, mwcl_cb_pending
	mov	r4, sp
	bic	sp, sp, #7
	bl	serve_callback
	mov	sp, r4
	ldmfd	sp!, {r0-r12, pc}

@ The centisecond ticker (OS_CallEvery): a callback if anything is waiting
@ (for a task that isn't paged in when its SIGUSR2 came).
	.global	ticker
	.extern	mwcl_pending_now
ticker:
	stmfd	sp!, {r0-r3, r12, lr}
	bl	mwcl_pending_now
	cmp	r0, #0
	ldrne	r12, [sp, #16]
	blne	add_callback
	ldmfd	sp!, {r0-r3, r12, pc}

@ (0.47) The Wimp filters, for core 0's time per Wimp task (as native):
@ the post-filter (a task gets control back from Wimp_Poll) begins its
@ turn, the pre-filter (it calls Wimp_Poll) ends it. r2 = the task handle.
@ Filters may be called in USR mode: the C runs in SVC. Every register kept.
	.global	filt_post_v, filt_pre_v
	.extern	filt_post, filt_pre
filt_post_v:
	stmfd	sp!, {r0-r4, r12, lr}
	mrs	r4, cpsr
	tst	r4, #0xf
	swieq	0x20016				@ XOS_EnterOS (from USR)
	mov	r0, r2
	bl	filt_post
	msr	cpsr_cxsf, r4
	ldmfd	sp!, {r0-r4, r12, pc}
filt_pre_v:
	stmfd	sp!, {r0-r4, r12, lr}
	mrs	r4, cpsr
	tst	r4, #0xf
	swieq	0x20016
	mov	r0, r2
	bl	filt_pre
	msr	cpsr_cxsf, r4
	ldmfd	sp!, {r0-r4, r12, pc}

@ (b88) The exit handler MWC chains onto a task that has MWC threads (as
@ native's exit_h): user mode, r12 = &helper->oldexit. Ends the task's
@ threads (XMWC_TaskExit, which puts the old handler back), then goes on to
@ the handler it replaced.
	.global	exit_v
exit_v:
	ldr	r4, [r12, #0]
	ldr	r5, [r12, #4]
	swi	0x5B140 + 0x20000 + 11
	mov	r12, r5
	mov	pc, r4

mwcl_halclear:	.word	0
mwcl_halclear_sb: .word	0
mwcl_cb_pending: .word	0

@ CNTVCT (user mode may read it on RISC OS on Linux's kernels)
	.global	read_cntvct, read_cntfrq
read_cntvct:
	isb
	mrrc	p15, 1, r0, r1, c14
	bx	lr
read_cntfrq:
	mrc	p15, 0, r0, c14, c0, 0
	bx	lr

@ Save the VFP registers (D0-D31) and FPSCR: r0 = 256-byte area, r1 = word
	.global	save_vfp
save_vfp:
	vstmia	r0!, {d0-d15}
	vstmia	r0, {d16-d31}
	vmrs	r2, fpscr
	str	r2, [r1]
	bx	lr

@ The thread pointer: TPIDRURW on RISC OS on Linux (MWC_Info r6 = 1), as the
@ native interface reserves for it; TPIDRURO there is the HAL's vcpu.
@ (level 14) MWC_ResumeContext: the thread's D0-D31 and FPSCR from its block.
	.global	load_vfp
load_vfp:
	vldmia	r0!, {d0-d15}
	vldmia	r0, {d16-d31}
	vmsr	fpscr, r1
	bx	lr

	.global	set_tpidrurw
set_tpidrurw:
	mcr	p15, 0, r0, c13, c0, 2
	bx	lr

	.global	dmb_ish
dmb_ish:
	dmb	ish
	bx	lr
