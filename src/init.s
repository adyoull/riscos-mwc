@ MWC, init.s: starting the module: the checks, the workspace and the system variables.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

        .ifdef PLAT_TI
        TI_PRIMARY_CODE
        .endif

@ =========================================================================
@ Initialisation
mod_init:
        push    {r7-r12, lr}              @ r12 = the private word pointer
        @ SMP module? We don't run beside it.
        mov     r0, #18
        .ifdef  PLAT_TI
        adrl    r1, str_smp
        .else
        adr     r1, str_smp
        .endif
        swi     XOS_Module
        adrlvc  r0, e_smp
        bvc     init_err
        @ (b116) RISC OS on Linux (its IXSupport module is there)? That
        @ has its own build; this one would read the CPU's registers.
        mov     r0, #18
        adrl    r1, str_ixs
        swi     XOS_Module
        adrlvc  r0, e_onrol
        bvc     init_err
        @ the gate programs left code on the cores?
        adrl    r0, str_gatevar
        sub     sp, sp, #64
        mov     r1, sp
        mov     r2, #60
        mov     r3, #0
        mov     r4, #0
        swi     XOS_ReadVarVal
        add     sp, sp, #64
        adrlvc  r0, e_gates
        bvc     init_err
        .ifdef PLAT_TI
        bl      ti_identify
        bvs     init_err
        .else
        @ cores
        mvn     r0, #0
        mov     r8, #0
        mov     r9, #56                   @ HAL_CPUCount
        swi     XOS_Hardware
        adrlvs  r0, e_nocores
        bvs     init_err
        cmp     r0, #2
        adrllo  r0, e_nocores
        blo     init_err
        cmp     r0, #4
        movhi   r0, #4
        sub     r7, r0, #1                @ workers
        @ generic timer (A9: a Cortex-A9), short descriptors
        .ifdef  PLAT_A9
        mrc     p15, 0, r0, c0, c0, 0     @ MIDR: part number &C09
        ubfx    r1, r0, #4, #12
        movw    r2, #0xC09
        cmp     r1, r2
        adrlne  r0, e_nota9
        bne     init_err
        @ (b116) and an i.MX6 (Quad, Dual, DualLite, Solo), before any of
        @ its registers is touched (a9_tminit writes the EPIT2, GPT and
        @ SRC at the i.MX6's addresses). First the private memory region
        @ (CBAR), from the CPU: &00A00000 on the i.MX6. Only then, at an
        @ address that is the i.MX6's, the chip's own ID: CCM_ANALOG's
        @ DIGPROG, &63xxxx i.MX6Q/D, &61xxxx i.MX6DL/S.
        mrc     p15, 4, r0, c15, c0, 0    @ CBAR
        lsr     r0, r0, #15
        lsl     r0, r0, #15
        cmp     r0, #0x00A00000
        adrlne  r0, e_notimx6
        bne     init_err
        mov     r0, #13
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        bvs     init_err
        ldr     r0, [r3, #0x260]          @ DIGPROG
        lsr     r0, r0, #16
        cmp     r0, #0x63
        cmpne   r0, #0x61
        adrlne  r0, e_notimx6
        bne     init_err
        .else
        mrc     p15, 0, r0, c0, c1, 1     @ ID_PFR1
        tst     r0, #0xF0000
        adrleq  r0, e_notimer
        beq     init_err
        @ (b119) and a Pi's CPU: a Cortex-A72 (Pi 4, 400, CM4), A53 (Pi 3,
        @ Zero 2, late Pi 2) or A7 (Pi 2). Other boards have these too, so
        @ the doorbell device is checked as well, below, once it's found.
        bl      pi_kind
        cmp     r0, #0
        adrleq  r0, e_notpi
        beq     init_err
        .ifndef PI3TEST                   @ the Pi 2 and 3 code has never run on
        cmp     r0, #1                    @ one: refused, but in a test build
        adrlne  r0, e_pi23                @ (--defsym PI3TEST=1)
        bne     init_err
        .endif
        .endif
        .endif
        mrc     p15, 0, r0, c2, c0, 2     @ TTBCR
        cmp     r0, #0
        adrlne  r0, e_ttbcr
        bne     init_err
        @ workspace
        mov     r0, #6
        mov     r3, #MW_SIZE
        swi     XOS_Module
        bvs     init_err
        mov     r11, r2
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r11, r1]
        add     r1, r1, #4
        cmp     r1, #MW_SIZE
        blo     1b
        str     r7, [r11, #MW_NW]
        .ifdef  PLAT_A9
        bl      a9_tminit                 @ the counter (EPIT2) and the private timers' rate
        bvs     init_err_free
        .else
        mrc     p15, 0, r0, c14, c0, 0    @ CNTFRQ
        .ifdef  PLAT_TI
        cmp     r0, #0                    @ Titanium firmware can leave CNTFRQ unset
        movweq  r0, #(TI_COUNTER_HZ & 0xffff)
        movteq  r0, #(TI_COUNTER_HZ >> 16)
        .endif
        str     r0, [r11, #MW_FREQ]
        .ifdef  PLAT_TI
        bl      ti_rate                   @ is it? (measured)
        .endif
        .endif
        bl      mk_div                    @ (b61) the divisions by it, once
        .ifndef PLAT_A9
        .ifndef PLAT_TI                   @ (ti_rate has measured it)
        bl      pi_counter                @ (b136) does it run at that rate?
        bvs     init_err_free
        .endif
        .endif
        @ (b71; b136: on a Pi too) Core 0's TPIDRURO: UnixLib takes a non-zero value as "this
        @ is a thread on a worker" (nothing on a Pi sets it either; RISC OS
        @ doesn't use it). A Cortex-A9 comes out of reset with it unknown,
        @ and the ARMX6 had it set: UnixLib then took core 0 for an aux
        @ thread and spun for ever on the big lock. Cleared (noted for
        @ *MWCInfo).
        mrc     p15, 0, r0, c13, c0, 3
        str     r0, [r11, #MW_TPRO0]
        mov     r0, #0
        mcr     p15, 0, r0, c13, c0, 3
        mrc     p15, 0, r0, c2, c0, 0
        str     r0, [r11, #MW_OSTTBR]
        mov     r0, #6
        mov     r1, #0
        mov     r2, #13
        swi     XOS_ReadSysInfo
        bvs     init_err_free
        str     r2, [r11, #MW_L1PT]
        mov     r0, #6
        mov     r1, #0
        mov     r2, #14
        swi     XOS_ReadSysInfo
        bvs     init_err_free
        str     r2, [r11, #MW_L2PT]
        mov     r0, #6                    @ (b107) where OS_ReadMonotonicTime's
        mov     r1, #0                    @ value lives (0 if the kernel doesn't
        mov     r2, #77                   @ say): workers read it themselves
        swi     XOS_ReadSysInfo
        movvs   r2, #0
        cmp     r2, #0x8000               @ (review) only a kernel address: from
        bhs     .Lmono_hi                 @ 512 MB up (the shared tables), or in
        cmp     r2, #0x100                @ zero page when it's at 0 (the ARMX6's
        movlo   r2, #0                    @ ROM), whose page every private table
        b       .Lmono_chk                @ copies with megabyte 0. And only if
.Lmono_hi:                                @ it holds what OS_ReadMonotonicTime
        cmp     r2, #0x20000000           @ says (or one tick on)
        movlo   r2, #0
.Lmono_chk:
        cmp     r2, #0
        beq     .Lmono_set
        ldr     r1, [r2]
        swi     0x20042                   @ XOS_ReadMonotonicTime
        subs    r0, r0, r1
        cmpne   r0, #1
        movne   r2, #0
.Lmono_set:
        str     r2, [r11, #MW_MONO]
        add     r3, r11, #MW_EXT          @ (b107) the CAM and the free pool's
        mov     r0, #6                    @ node, so pmv_class can tell a page
        mov     r1, #0                    @ in the free pool (0s: it can't, and
        mov     r2, #0                    @ every move of a page no private
        swi     XOS_ReadSysInfo           @ table maps holds every worker)
        movvs   r2, #0
        str     r2, [r3, #EX_CAMP]
        mov     r0, #6
        mov     r1, #0
        mov     r2, #1
        swi     XOS_ReadSysInfo
        movvs   r2, #0
        str     r2, [r3, #EX_CAMMAX]
        mov     r0, #6
        mov     r1, #0
        mov     r2, #87                   @ CAM format: 1 = 16 bytes an entry
        swi     XOS_ReadSysInfo
        movvs   r2, #0
        cmp     r2, #1
        mov     r2, #0
        str     r2, [r3, #EX_PRT]
        bne     .Lfp_none
        mov     r0, #6                    @ (b122) the RAM table, so capture can
        mov     r1, #0                    @ turn a page number into an address
        mov     r2, #3
        swi     XOS_ReadSysInfo
        movvs   r2, #0
        str     r2, [r3, #EX_PRT]
        mov     r0, #6
        mov     r1, #0
        mov     r2, #8                    @ the application space's node; the
        swi     XOS_ReadSysInfo           @ free pool's follows it in the
        bvs     .Lfp_none                 @ kernel's workspace (15 words each;
        cmp     r2, #0                    @ zero page may be at 0 or high)
        beq     .Lfp_none
        add     r2, r2, #60
        ldr     r0, [r2, #4]              @ DANode_Number: 6, the free pool
        cmp     r0, #6
        bne     .Lfp_none
        ldr     r0, [r2, #12]             @ DANode_Flags: a PMP
        tst     r0, #0x100000
        beq     .Lfp_none
        ldr     r0, [r2, #48]             @ DANode_PMP: its page list
        cmp     r0, #0
        bne     .Lfp_set
.Lfp_none:
        mov     r2, #0
.Lfp_set:
        str     r2, [r3, #EX_FPNODE]
        cmp     r2, #0                    @ (b132) the page map (128K). With no
        beq     .Lph_go                   @ free pool to look in, or no memory,
        mov     r0, #6                    @ it does without
        mov     r3, #BM_SIZE
        swi     XOS_Module
        bvs     .Lph_go
        mov     r0, #0
        add     r1, r2, #BM_SIZE
.Lbm_z: str     r0, [r1, #-4]!
        cmp     r1, r2
        bhi     .Lbm_z
        add     r3, r11, #MW_EXT
        str     r2, [r3, #EX_BM]
        b       .Lph_go
.Lph_var: .asciz "MWC$PageHold"
        .balign 4
.Lph_go:
        sub     sp, sp, #16               @ (b107) MWC$PageHold: narrowed holds
        adr     r0, .Lph_var              @ (only the workers that could touch
        mov     r1, sp                    @ the pages being moved) unless it's
        mov     r2, #12                   @ set to something other than
        mov     r3, #0                    @ "narrow..." ("all"). b109: on by
        mov     r4, #3                    @ default (b108 fixed the stale data
        swi     XOS_ReadVarVal            @ that kept it off; a value too long
                                          @ to read counts as unset)
        movvs   r2, #0
        mov     r0, #1                    @ (b109) narrowed by default (1.08
        cmp     r2, #0                    @ fixed what kept it off): unset or
        ldrbne  r1, [sp]                  @ "narrow" -> narrowed; anything
        orrne   r1, r1, #0x20             @ else ("all") -> every worker, as
        cmpne   r1, #'n'                  @ 1.07 did by default
        movne   r0, #0
        add     sp, sp, #16
        add     r3, r11, #MW_EXT
        str     r0, [r3, #EX_PHMODE]
        mov     r0, #6                    @ (b108) the scratch page: 8K of RMA
        mov     r3, #8192                 @ holds a whole 4K page (claimed here:
        swi     XOS_Module                @ a claim in Service_PagesUnsafe could
        movvs   r2, #0                    @ grow the RMA inside a page move)
        add     r3, r11, #MW_EXT
        str     r2, [r3, #EX_SCRRAW]
        cmp     r2, #0
        addne   r2, r2, #4096
        bicne   r2, r2, #0xFF0
        bicne   r2, r2, #0x00F
        str     r2, [r3, #EX_SCR]
        .ifdef PLAT_TI
        bl      ti_platform
        bvs     init_err_free
        .else
        @ the doorbell device and HAL routines
        movw    r0, #0x406
        mov     r1, #0
        mov     r8, #4
        swi     XOS_Hardware
        bvs     init_err_free
        cmn     r1, #1
        adrleq  r0, e_nodb
        beq     init_err_free
        .ifndef PLAT_A9
        ldrh    r0, [r2, #2]              @ (b119) the BCM2836's mailboxes (ID
        cmp     r0, #0                    @ 0): every Pi from the 2 on has them
        adrlne  r0, e_notpi
        bne     init_err_free
        .endif
        str     r2, [r11, #MW_DB]
        mov     r0, r2
        mov     r1, #0
        ldr     r3, [r2, #64]             @ GetIRQ (core 0's doorbell)
        blx     r3
        str     r0, [r11, #MW_DEV0]
        mov     r8, #1
        mov     r9, #3                    @ HAL_IRQClear
        swi     XOS_Hardware
        bvs     init_err_free
        str     r0, [r11, #MW_IRQCLR]
        str     r1, [r11, #MW_HALSB]
        mov     r8, #1
        mov     r9, #4                    @ HAL_IRQSource
        swi     XOS_Hardware
        bvs     init_err_free
        str     r0, [r11, #MW_IRQSRC]
        mov     r8, #1
        mov     r9, #1                    @ HAL_IRQEnable
        swi     XOS_Hardware
        bvs     init_err_free
        str     r0, [r11, #MW_IRQEN]
        .endif
        @ SWIs found by name
        adrl    r1, str_rama
        swi     XOS_SWINumberFromString
        bvs     init_err_free
        str     r0, [r11, #MW_SWIRAMA]
        adrl    r1, str_ramf
        swi     XOS_SWINumberFromString
        bvs     init_err_free
        str     r0, [r11, #MW_SWIRAMF]
        adrl    r1, str_freg
        swi     XOS_SWINumberFromString
        movvs   r0, #0
        str     r0, [r11, #MW_SWIFREG]
        adrl    r1, str_fdereg
        swi     XOS_SWINumberFromString
        movvs   r0, #0
        str     r0, [r11, #MW_SWIFDEREG]
        adrl    r1, str_pfreg
        swi     XOS_SWINumberFromString
        movvs   r0, #0
        str     r0, [r11, #MW_SWIPREG]
        adrl    r1, str_pfdereg
        swi     XOS_SWINumberFromString
        movvs   r0, #0
        str     r0, [r11, #MW_SWIPDEREG]
        @ the worker cores: already running ours (a reload), or start them
        bl      find_workers
        bvs     init_err_free
        cmp     r0, #0
        bne     2f
        bl      start_cores
        bvs     init_err_free
2:      @ (b84) lazy task swapping left as it is: only read. Off, every Wimp
        @ task switch on the desktop mapped whole slots in and out (on the
        @ ARMx6, 25% of core 0 for an 8 MB task, 50% for 32 MB; Reel 2-3x
        @ slower). capture turns it off just while it copies a table instead.
        mov     r0, #5
        mvn     r1, #0
        swi     XOS_AMBControl
        movvs   r1, #0
        str     r1, [r11, #MW_LAZY]
        .ifndef PLAT_TI
        @ the hub: core 0's doorbell
        ldr     r0, [r11, #MW_DEV0]
        adrl    r1, hub_irq
        mov     r2, r11
        swi     XOS_ClaimDeviceVector
        bvs     init_err_free
        mov     r0, #1
        str     r0, [r11, #MW_CLAIMED]
        ldr     r0, [r11, #MW_DEV0]
        bic     r0, r0, #0x80000000
        mov     r8, #0
        mov     r9, #1                    @ HAL_IRQEnable
        swi     XOS_Hardware
        .else
        bl      ti_door                   @ (or the ticker, if it can't)
        .endif
        bl      filter_on
        @ (0.41, level 12) user mode on core 0 may read the counters too
        @ (CNTKCTL.PL0VCTEN/PL0PCTEN), as on the workers, so a library can
        @ time itself without a SWI. (0.42) Left on at finalisation.
        .ifndef PLAT_A9                   @ (A9: no counter user mode can read)
        mrc     p15, 0, r0, c14, c1, 0
        str     r0, [r11, #MW_KCTL0]
        orr     r0, r0, #3
        mcr     p15, 0, r0, c14, c1, 0
        isb
        .endif
        @ the clock anchor
        RDCNT    r0, r1       @ CNTVCT
        str     r0, [r11, #MW_ALO]
        str     r1, [r11, #MW_AHI]
        swi     XOS_ReadMonotonicTime
        str     r0, [r11, #MW_ACS]
        SPIRQ   r0                        @ (0.13) the IRQ stack's top, for the
        add     r0, r0, #0xFF0            @ pc sampler: the end of sp_irq's page
        add     r0, r0, #0xF              @ (RMLoad may run in a callback, with
        bic     r0, r0, #0xFF0            @ a frame still on the IRQ stack)
        bic     r0, r0, #0xF
        str     r0, [r11, #MW_IRQTOP]
        mov     r0, sp                    @ (0.27) the SVC stack's top, for the
        add     r0, r0, #0xFF0            @ watchdog: the end of sp's page
        add     r0, r0, #0xF
        bic     r0, r0, #0xFF0
        bic     r0, r0, #0xF
        str     r0, [r11, #MW_SVCTOP]
        .ifdef  PLAT_TI
        ldr     r3, [r11, #MW_DB]         @ already mapped by ti_platform
        .else
        .ifndef PLAT_A9                   @ (b122, review: a Pi 4's address,
        bl      pi_kind                   @ nothing there on the older ones)
        cmp     r0, #1
        movne   r3, #0
        bne     1f
        .endif
        mov     r0, #13                   @ (0.30) the GIC-400 distributor
        .ifdef  PLAT_A9                   @ (A9: the private region + &1000)
        ldr     r1, [r11, #MW_GTPHYS]
        add     r1, r1, #0x1000
        .else
        mov     r1, #0xFF000000           @ (&FF841000 on the Pi 4) for the
        orr     r1, r1, #0x00840000       @ watchdog: which interrupts are
        orr     r1, r1, #0x1000           @ active or pending. Read only.
        .endif
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        movvs   r3, #0
1:
        .endif
        str     r3, [r11, #MW_GICD]
        mov     r0, #1                    @ every 2 cs (0 was refused)
        adrl    r1, smp_tick
        mov     r2, r11
        swi     XOS_CallEvery
        movvs   r0, #0                    @ (no ticker: no sampler)
        strvs   r0, [r11, #MW_IRQTOP]
        mov     r0, #0x1D                 @ (0.19) UpCallV: serve inside
        adrl    r1, upc_h                 @ V3DRender's marked GPU waits
        mov     r2, r11
        swi     XOS_Claim
        movvc   r0, #1
        movvs   r0, #0
        str     r0, [r11, #MW_UPCV]
        mov     r0, #9                    @ (b78) Portable_Speed2 9: can the
        swi     0x62FCE                   @ CPU speeds be set? (XPortable_Speed2)
        movvc   r0, #1
        movvs   r0, #0
        str     r0, [r11, #MW_BOOSTOK]
        mov     r0, #0x1C                 @ (b73) TickerV: resume paused serving
        adrl    r1, tick_h                @ at the next tick (OS_CallAfter 1
        mov     r2, r11                   @ waited two: 10-20 ms)
        swi     XOS_Claim
        movvc   r0, #1
        movvs   r0, #0
        str     r0, [r11, #MW_TICKV]
        bl      hist_on                   @ (b97) core 0's exception history
        bl      usb_find                  @ (b118)
        mov     r0, #0                    @ (0.32) *MWCProbe off by default again:
        str     r0, [r11, #MW_ANYPRB]     @ auto broke test16's unsignalled waits
        mov     r0, #1                    @ (0.47) MWC$Version, $Level, $Cores
        bl      mwc_vars
        .ifdef  PLAT_A9
        adrl    r0, cap_auto              @ (1.06) the i.MX6 clock cap, once
        mov     r1, r11                   @ the module is in (a callback: its
        swi     XOS_AddCallBack           @ own command isn't there yet)
        .endif
        CLRV
        ldr     r12, [sp, #20]
        str     r11, [r12]
        pop     {r7-r12, lr}
        CLRV
        mov     pc, lr
init_err_free:
        push    {r0}
        add     r3, r11, #MW_EXT          @ (b108) the scratch page
        ldr     r2, [r3, #EX_SCRRAW]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        add     r3, r11, #MW_EXT          @ (b132) the page map
        ldr     r2, [r3, #EX_BM]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r11
        swi     XOS_Module
        pop     {r0}
init_err:
        pop     {r7-r12, lr}
        SETV
        mov     pc, lr

@ (0.47b) MWC's own Wimp task. StartWimp: start it (once); StartedWimp:
@ it didn't start; Reset: gone. Entered straight from mod_service (r12 =
@ private word, registers as the service call gave them).
s_wimptask:
        push    {r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     9f
        cmp     r1, #0x49
        bne     1f
        ldr     lr, [r11, #MW_TASK]
        cmp     lr, #0
        bne     9f
        mvn     lr, #0                    @ starting
        str     lr, [r11, #MW_TASK]
        adrl    r0, str_desktop
        mov     r1, #0                    @ claimed
        pop     {r11, pc}
1:      cmp     r1, #0x4A
        bne     2f
        ldr     lr, [r11, #MW_TASK]
        cmn     lr, #1                    @ asked for but never started, or
        cmnne   lr, #2                    @ failed: try again next desktop
        moveq   lr, #0
        streq   lr, [r11, #MW_TASK]
        b       9f
2:      mov     lr, #0                    @ Reset
        str     lr, [r11, #MW_TASK]
9:      pop     {r11, pc}
str_desktop:
        .asciz  "Desktop_MWC"
        .balign 4

@ *Desktop_MWC: enter the module (its start code becomes the task).
cmd_desktop:
        push    {lr}
        mov     r2, r0
        adrl    r1, mod_title
        mov     r0, #2                    @ OS_Module 2: enter
        swi     XOS_Module
        pop     {pc}

@ (0.47b) The start code: MWC's own Wimp task, in user mode. It only
@ polls, with a high-priority poll word that the doorbell sets when a
@ worker forwards a SWI and core 0 isn't in user mode. The Wimp then
@ returns to this task at its next pass, in user mode, so MWC's pending
@ callback runs at once, and SWIs that need no Wimp context are served
@ then, rather than at whichever task's next poll (up to about 2 cs while
@ the desktop is idle). Message_Quit (or Wimp_CloseDown at finalisation)
@ ends it.
mod_start:
        ldr     r11, [r12]
        cmp     r11, #0
        beq     8f
        add     sp, r11, #MW_TSTK
        ldr     r0, [r11, #MW_TASK]
        cmp     r0, #0
        cmpne   r0, #-1
        bne     8f                        @ already running
        mov     r0, #0
        str     r0, [r11, #MW_PWORD]
        movw    r0, #310
        movw    r1, #0x4154               @ "TASK"
        movt    r1, #0x4B53
        adrl    r2, mod_title
        adrl    r3, tmsgs
        swi     0x600C0                   @ XWimp_Initialise
        bvs     7f
        str     r1, [r11, #MW_TASK]
        mov     r0, #0                    @ no application memory: it runs
        mvn     r1, #0                    @ from the RMA
        swi     0x600EC                   @ XWimp_SlotSize
1:      movw    r0, #0x19FF               @ nothing but the poll word and
        movt    r0, #0x00C8               @ messages (bits 22, 23: priority)
        add     r1, r11, #MW_TBLK
        add     r3, r11, #3840            @ (MW_PWORD: not an ARM immediate)
        add     r3, r3, #MW_PWORD-3840
        swi     0x600C7                   @ XWimp_Poll
        bvs     1b
        cmp     r0, #13                   @ PollWordNonZero: the callback has
        bne     2f                        @ run by now
        mov     r2, #0
        str     r2, [r11, #MW_PWORD]
        ldr     r2, [r11, #MW_TWAKES]
        add     r2, r2, #1
        str     r2, [r11, #MW_TWAKES]
        b       1b
2:      cmp     r0, #17
        cmpne   r0, #18
        bne     1b
        ldr     r2, [r1, #16]
        cmp     r2, #0                    @ Message_Quit
        bne     1b
        ldr     r0, [r11, #MW_TASK]
        movw    r1, #0x4154
        movt    r1, #0x4B53
        swi     0x600DD                   @ XWimp_CloseDown
        mov     r0, #0
        str     r0, [r11, #MW_TASK]
        b       8f
7:      mvn     r0, #1                    @ (-2) failed: not again this desktop
        str     r0, [r11, #MW_TASK]
8:      swi     0x11                      @ OS_Exit
tmsgs:  .word   0                         @ messages: Quit only


@ (0.47) r0 = 1: set MWC$Version ("0.47"), MWC$Level ("15") and MWC$Cores
@ (worker cores + 1) as literal strings, so an Obey file, a launcher or BASIC
@ can see MWC without a SWI; r0 = 0: remove them. Keeps r4-r11.
mwc_vars:
        push    {r4-r6, lr}
        mov     r6, r0
        adrl    r0, str_vver
        adrl    r1, str_vval
        mov     r2, #4
        bl      1f
        adrl    r0, str_vlev
        adrl    r1, str_vlevv
        mov     r2, #2
        bl      1f
        ldr     r0, [r11, #MW_NW]
        add     r0, r0, #1
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertCardinal4      @ -> r0 buffer, r1 its end
        sub     r2, r1, r0
        mov     r1, r0
        adrl    r0, str_vcor
        bl      1f
        pop     {r4-r6, pc}
1:      cmp     r6, #0
        mvneq   r2, #0                    @ (r2 < 0: delete)
        mov     r3, #0
        mov     r4, #4                    @ literal string
        push    {lr}
        swi     XOS_SetVarVal
        pop     {pc}

@ (b61) The divisions by the counter's rate, done once (the A9 has no
@ hardware divide; on the Pi they were a DIVU each time). r11 = MW.
mk_div: push    {r0-r3, lr}
        ldr     r0, [r11, #MW_FREQ]
        mov     r1, #1000
        DIVU    r2, r0, r1
        str     r2, [r11, #MW_TPMS]
        mov     r1, #500
        DIVU    r2, r0, r1
        str     r2, [r11, #MW_TP2MS]
        mov     r1, #50
        DIVU    r2, r0, r1
        str     r2, [r11, #MW_TP2CS]
        mov     r1, #100
        DIVU    r2, r0, r1
        str     r2, [r11, #MW_TPCS]
        movw    r1, #(SERVE_OVH & 0xFFFF)
        movt    r1, #(SERVE_OVH >> 16)
        DIVU    r2, r0, r1
        str     r2, [r11, #MW_TOVH]
        mov     r1, #(10000 / SERVE_PCT)
        DIVU    r2, r0, r1
        str     r2, [r11, #MW_TBUD]
        movw    r1, #(1000000 & 0xFFFF)
        movt    r1, #(1000000 >> 16)
        DIVU    r2, r0, r1
        cmp     r2, #0
        moveq   r2, #1
        str     r2, [r11, #MW_TPUS]
        mvn     r0, #0                    @ 2^32 / ticks a µs, rounded up (a
        DIVU    r3, r0, r2                @ multiply by it, top word, is the
        cmp     r2, #1                    @ division)
        addne   r3, r3, #1
        str     r3, [r11, #MW_RUS]
        pop     {r0-r3, pc}
