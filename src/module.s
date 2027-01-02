@ MWC, module.s: the module header, its SWI names, *Commands and their help, the error blocks, and which Pi this is.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

@ =========================================================================
@ Module header
mod_base:
        .word   0                         @ (0.47b: the Wimp task is held back, b57)
        .word   mod_init - mod_base
        .word   mod_final - mod_base
        .word   mod_service - mod_base
        .word   mod_title - mod_base
        .word   mod_help - mod_base
        .word   mod_cmds - mod_base
        .word   SWIBASE
        .word   mod_swi - mod_base
        .word   mod_swinames - mod_base
        .word   0
        .word   0
        .word   mod_flags - mod_base
mod_flags:
        .word   1                         @ 32-bit compatible
mod_title:
        .asciz  "MWC"
mod_help:
        VER_HELP
mod_swinames:
        .asciz  "MWC"
        .asciz  "Info"
        .asciz  "ThreadCreate"
        .asciz  "ThreadExit"
        .asciz  "FutexWait"
        .asciz  "FutexWake"
        .asciz  "Yield"
        .asciz  "ThreadInfo"
        .asciz  "ThreadFree"
        .asciz  "Kill"
        .asciz  "Park"
        .asciz  "Resume"
        .asciz  "TaskExit"
        .asciz  "Refresh"
        .asciz  "SetFaultWord"
        .asciz  "ReadCounter"
        .asciz  "ReadStats"
        .asciz  "EnumThreads"
        .asciz  "SetThreadName"
        .asciz  "ReadThread"
        .asciz  "ReadCore0"
        .asciz  "CacheOp"
        .asciz  "Core0Wait"
        .asciz  "ThreadSuspend"
        .asciz  "ThreadResume"
        .asciz  "SetForwardWord"
        .asciz  "CurrentCore"
        .asciz  "SetFaultEntry"
        .asciz  "ResumeContext"
        .asciz  "SetPriority"
        .byte   0
        .balign 4
mod_cmds:
        .ifdef PLAT_TI
        .asciz  "MWCReset"
        .balign 4
        .word   ti_reset_command - mod_base
        .word   0
        .word   ti_reset_syntax - mod_base
        .word   ti_reset_help - mod_base
        .endif
        .asciz  "MWCInfo"
        .balign 4
        .word   cmd_info - mod_base
        .word   0x00010000
        .word   syn_info - mod_base
        .word   help_info - mod_base
        .asciz  "MWCKill"
        .balign 4
        .word   cmd_kill - mod_base
        .word   0x00010001
        .word   syn_kill - mod_base
        .word   help_kill - mod_base
        .asciz  "MWCWatchdog"
        .balign 4
        .word   cmd_wdog - mod_base
        .word   0x00020000
        .word   syn_wdog - mod_base
        .word   help_wdog - mod_base
        .asciz  "MWCProbe"
        .balign 4
        .word   cmd_prb - mod_base
        .word   0x00010000
        .word   syn_prb - mod_base
        .word   help_prb - mod_base
        .asciz  "MWCHist"
        .balign 4
        .word   cmd_hist - mod_base
        .word   0x00020000
        .word   syn_hist - mod_base
        .word   help_hist - mod_base
        .asciz  "MWCWatch"
        .balign 4
        .word   cmd_watch - mod_base
        .word   0x00020000
        .word   syn_watch - mod_base
        .word   help_watch - mod_base
        .asciz  "MWCDoorbell"
        .balign 4
        .word   cmd_db - mod_base
        .word   0x00010000
        .word   syn_db - mod_base
        .word   help_db - mod_base
        .asciz  "MWCClockHold"
        .balign 4
        .word   cmd_ch - mod_base
        .word   0x00010000
        .word   syn_ch - mod_base
        .word   help_ch - mod_base
        .asciz  "MWCVoltage"
        .balign 4
        .word   cmd_volt - mod_base
        .word   0x00010000
        .word   syn_volt - mod_base
        .word   help_volt - mod_base
        .asciz  "MWCClockCap"
        .balign 4
        .word   cmd_cap - mod_base
        .word   0x00010000
        .word   syn_cap - mod_base
        .word   help_cap - mod_base
        .asciz  "MWCL2Prefetch"
        .balign 4
        .word   cmd_l2pf - mod_base
        .word   0x00010000
        .word   syn_l2pf - mod_base
        .word   help_l2pf - mod_base
        .word   0
help_l2pf:
        .asciz  "*MWCL2Prefetch shows the i.MX6's L2C-310 Prefetch Control register (&F60) and AUX_CTRL. *MWCL2Prefetch <hex> sets it (a test aid): bits 28/29 data and instruction prefetch, 0-4 the prefetch offset. Double linefill (bits 30, 23) is always left off (erratum 752271 on the i.MX6Q's r3p1). Linux uses 3000000F. 0 is the ROM's setting.\r"
syn_l2pf:
        .asciz  "Syntax: *MWCL2Prefetch [<hex>]"
        .balign 4
help_hist:
        .asciz  "*MWCHist shows the newest entries of core 0's interrupt history: for every centisecond timer interrupt and every MWC doorbell, the address core 0 returns to, the mode it came from, and MWC's 2 cs tick. *MWCHist freeze stops recording until *MWCHist on (for a program's fault handler to keep the moments before a fault) and sets MWC$HistFrozen to the tick, so the handler can check it arrived; *MWCHist on records again and sets it to 0; *MWCHist find <address> lists entries within 16 bytes of an address; *MWCHist <n> shows n entries.\r"
syn_hist:
        .asciz  "Syntax: *MWCHist [<n> | freeze | on | find <address>]"
        .balign 4
help_watch:
        .asciz  "*MWCWatch <address> <length> (hex) keeps a sum of each 4 KB page there and checks 16 pages every 2 cs; a page that changes is counted and the first 4 such are copied (as they are now) for *MWCWatch save. For finding writes into code (a shared library's text). *MWCWatch off stops; *MWCWatch alone shows the counts.\r"
syn_watch:
        .asciz  "Syntax: *MWCWatch [<address> <length> | off | save <file>]"
        .balign 4
help_db:
        .asciz  "*MWCDoorbell off stops core 0 taking the worker cores' doorbell interrupt: threads' SWIs for core 0 are then served from the centisecond ticker instead (slower). For tests of the interrupt path. *MWCDoorbell on puts it back (the default).\r"
syn_db:
        .asciz  "Syntax: *MWCDoorbell [on | off]"
        .balign 4
help_cap:
        .asciz  "*MWCClockCap <MHz> (648-996, in 12 MHz steps) caps the i.MX6's CPU clock while MWC's worker cores have work: core 0 lowers the clock (then the regulator, to the HAL's level for that speed) before any worker starts a thread, and gives the full speed back (regulator first) once no MWC thread has been alive for 1 s. Single-core work keeps the full speed. While it's on, Portable's slow speed is held at its fast speed, so only MWC changes the clock. *MWCClockCap off puts it all back (with no MWC threads live). With no argument it shows the state. i.MX6 (A9 build) only.\r"
syn_cap:
        .asciz  "Syntax: *MWCClockCap [<MHz> | off]"
        .balign 4
help_volt:
        .asciz  "*MWCVoltage shows the i.MX6's CPU clock (PLL_ARM), the ARM and SoC regulator targets the HAL has set (PMU_REG_CORE) and the regulators' brownout flags (MISC2), sampled every 2 cs from then on. *MWCVoltage +<mV> (25, 50 or 75) keeps both targets that much above whatever the HAL sets, put back within 2 cs of each HAL speed change, never above 1300 mV; *MWCVoltage off gives the HAL's own value back. A test aid for the ARMX6's faults: the HAL's voltage table is the proper fix. i.MX6 (A9 build) only.\r"
syn_volt:
        .asciz  "Syntax: *MWCVoltage [+<mV> | off]"
        .balign 4
help_ch:
        .asciz  "*MWCClockHold off stops MWC changing the CPU speed: on the ARMX6 MWC normally holds the 'slow' speed at 'fast' while its worker cores have work (Portable_Speed2 8), and puts the user's 'slow' back 1 s after they have none. Off puts the user's 'slow' back now and leaves the speeds alone after. *MWCClockHold on is the default. *MWCHist shows MWC's last speed changes with their ticks.\r"
syn_ch:
        .asciz  "Syntax: *MWCClockHold [on | off]"
        .balign 4
help_desktop:
        .asciz  "*Desktop_MWC starts MWC's own small Wimp task. The desktop starts it; don't use it yourself.\r"
syn_desktop:
        .asciz  "Syntax: *Desktop_MWC"
        .balign 4
help_prb:
        .asciz  "*MWCProbe on lets MWC try a worker thread's V3DRender GPU wait (WAIT_BO, SYNCOBJ_WAIT) with timeout 0 at each 2 cs tick, whatever task is paged in, when all its memory is outside the application slot. A wait that is done is answered at once instead of at its task's next turn on core 0. Off by default. Auto: on while V3DRender 0.59 or later is loaded (older ones aren't safe for programs that import memory from their application slot). With no argument, shows the counts.\r"
syn_prb:
        .asciz  "Syntax: *MWCProbe [on | off | auto]"
        .balign 4
help_wdog:
        .asciz  "*MWCWatchdog on has a worker core watch core 0. If core 0's ticker stops for the given time (default 2 s: interrupts dead, as in a hard lock), the worker writes a record straight onto the screen: where core 0 was at its last ticks, the SWI MWC was serving, the last served inside GPU waits. Photograph it before restarting. *MWCWatchdog test draws the record now. Off by default.\r"
syn_wdog:
        .asciz  "Syntax: *MWCWatchdog [on [<seconds>] | off | test]"
        .balign 4
help_info:
        .asciz  "*MWCInfo shows MWC's worker cores, tasks and threads, and which SWIs worker threads sent to core 0 most (by total wait plus core-0 time). *MWCInfo reset clears that SWI table.\r"
syn_info:
        .asciz  "Syntax: *MWCInfo [reset]"
help_kill:
        .asciz  "*MWCKill stops an MWC thread (by its handle, in hex) or all of them.\r"
syn_kill:
        .asciz  "Syntax: *MWCKill <handle> | all"
        .balign 4

@ ---- Errors
        .macro ERR name, num, text
\name:  .word   ERRBASE + \num
        .asciz  "\text"
        .balign 4
        .endm
        ERR e_smp, 0, "MWC can't run beside the SMP module"
        ERR e_nocores, 1, "MWC needs a machine with more than one core"
        ERR e_notimer, 2, "MWC needs a CPU with the ARM generic timer (Cortex-A7, A15, A53, A72); this one has none (a Cortex-A9 needs MWC's A9 build)"
        ERR e_nota9, 28, "This is MWC's Cortex-A9 build: this CPU isn't a Cortex-A9 (use the standard build)"
        ERR e_gtrate, 29, "MWC couldn't measure its timers (are interrupts off?)"
        ERR e_ttbcr, 3, "MWC needs short-descriptor page tables"
        ERR e_onrol, 35, "This is MWC's native build: on RISC OS on Linux, load MWC's ROL build (LoadMWC does it for you)"
        ERR e_notimx6, 36, "MWC's Cortex-A9 build is only for the i.MX6 Quad, Dual, DualLite and Solo (e.g. the ARMX6): this machine isn't one"
        ERR e_old, 4, "The worker cores run a different MWC: restart the machine to load this one"
        ERR e_start, 5, "MWC: a worker core didn't start"
        ERR e_layout, 6, "MWC: unlucky memory layout: try again"
        ERR e_noapp, 7, "MWC: no application is running"
        ERR e_badth, 8, "MWC: no such thread"
        ERR e_notpi, 38, "MWC: this build is only for the Raspberry Pi 2, 3, 4 and their relatives: this machine isn't one"
        .ifndef PLAT_A9
        .ifndef PI3TEST
        ERR e_pi23, 39, "MWC: the Raspberry Pi 2, 3 and Zero 2 aren't supported yet: this build is for the Pi 4, 400 and CM4"
        .endif
        .endif
        .ifndef PLAT_A9
        ERR e_counter, 41, "MWC: this machine's timer isn't running, or not at the rate it gives"
        .endif
        ERR e_badprio, 37, "MWC: a priority must be -16 to 15"
        ERR e_running, 9, "MWC: that thread hasn't finished"
        ERR e_toomany, 10, "MWC: too many threads"
        ERR e_notaux, 11, "MWC: this SWI is only for threads on worker cores"
        ERR e_nodb, 12, "MWC: no doorbell device"
        ERR e_bigapp, 13, "MWC: the application space is too big"
        ERR e_gates, 14, "The PiMWC gate programs have used the worker cores: restart the machine first"
        ERR e_badswi, 15, "MWC: unknown SWI"
        ERR e_stuck, 16, "MWC: a worker core didn't stop its threads"
        ERR e_kept, 40, "MWC: this program's threads are stopped: RISC OS broke off while moving its memory"
        ERR e_fromaux, 17, "MWC: a thread can't end its own task"
        ERR e_noinit, 19, "MWC isn't initialised"
        ERR e_inuse, 18, "MWC is in use: a task that has used it is still running (quit it first)"
        ERR e_ended, 23, "MWC: that thread has ended"
        ERR e_self, 24, "MWC: a thread can't suspend itself"
        ERR e_fwdw, 25, "MWC: the forward word must be in the RMA (a word the OS can write in any task)"
        ERR e_notimx, 30, "MWC: *MWCVoltage is only for the i.MX6 Quad/DualLite (A9 build)"
        ERR e_vbypass, 31, "MWC: the i.MX6's ARM or SoC regulator is off or bypassed: MWC won't set it"
        ERR e_capbad, 32, "MWC: the cap must be 648 to 996 MHz, and the clock must come straight from the ARM PLL"
        ERR e_caplive, 33, "MWC: MWC threads are live: end the program using them, then turn the cap off"
        ERR e_caplock, 34, "MWC: the ARM PLL didn't lock at the cap: the cap is off"

str_smp:     .asciz "SMP"
str_ixs:     .asciz "IXSupport"           @ (b116) RISC OS on Linux
str_usbd:    .asciz "USBDriver"           @ (b118) usb_find
str_var:     .asciz "MWC$Workers"
str_vver:    .asciz "MWC$Version"         @ (0.47) for !Run files, launchers, BASIC
str_vval:    VER_VAL
str_vlev:    .asciz "MWC$Level"
        .equ LEVEL,      17                @ interface level: MWC_Info r8, MWC$Level (one place, b120)
str_vlevv:   .byte   '0' + LEVEL / 10, '0' + LEVEL % 10, 0
str_vcor:    .asciz "MWC$Cores"
        .balign 4
str_gatevar: .asciz "PiMWC$G5Core1"
str_rama:    .asciz "PCI_RAMAlloc"
str_ramf:    .asciz "PCI_RAMFree"
str_freg:    .asciz "Filter_RegisterPostFilter"
str_fdereg:  .asciz "Filter_DeRegisterPostFilter"
str_pfreg:   .asciz "Filter_RegisterPreFilter"
str_pfdereg: .asciz "Filter_DeRegisterPreFilter"
str_fname:   .asciz "MWC"
        .balign 4

        .ifndef PLAT_A9
@ (b119) -> r0: 1 a Cortex-A72, 2 a Cortex-A53, 3 a Cortex-A7, 0 anything
@ else, from the MIDR (Z as for a comparison with nothing). Only r0 changes.
pi_kind:
        push    {r1, r2, lr}
        mrc     p15, 0, r1, c0, c0, 0
        ubfx    r1, r1, #4, #12
        mov     r0, #0
        movw    r2, #0xD08
        cmp     r1, r2
        moveq   r0, #1
        movw    r2, #0xD03
        cmp     r1, r2
        moveq   r0, #2
        movw    r2, #0xC07
        cmp     r1, r2
        moveq   r0, #3
        pop     {r1, r2, pc}

@ (b136) On a Pi 2 or 3: does the counter run at the rate CNTFRQ gives? The
@ Pi's boot code sets CNTFRQ, but leaves the counter's own clock divider as
@ it finds it, and MWC's time limits all count on it. Measured against
@ OS_ReadMonotonicTime over 4 cs: between half and twice the rate will do.
@ If that clock doesn't move (interrupts off), it has only to be running.
@ r11 = MW. V set and r0 -> the error if it isn't right. Else keeps r4-r12.
pi_counter:
        push    {r4-r9, lr}
        bl      pi_kind
        cmp     r0, #1
        beq     8f
        mov     r8, #0x400000             @ (tries: a second or more)
        swi     0x20042                   @ XOS_ReadMonotonicTime
        mov     r4, r0
        RDCNT   r5, r6                    @ (in case it never moves)
1:      subs    r8, r8, #1
        beq     5f
        swi     0x20042
        cmp     r0, r4
        beq     1b
        mov     r4, r0                    @ a tick has just come
        RDCNT   r5, r6
2:      subs    r8, r8, #1
        beq     5f
        swi     0x20042
        sub     r1, r0, r4
        cmp     r1, #4
        blt     2b
        RDCNT   r7, r6
        sub     r7, r7, r5                @ counted in r1 cs
        ldr     r2, [r11, #MW_FREQ]
        mov     r3, #100
        udiv    r2, r2, r3
        mul     r2, r2, r1                @ expected
        cmp     r7, r2, lsr #1
        blo     6f
        cmp     r7, r2, lsl #1
        bhi     6f
        b       8f
5:      RDCNT   r7, r6
        cmp     r7, r5
        bne     8f
6:      adrl    r0, e_counter
        SETV
        pop     {r4-r9, pc}
8:      CLRV
        pop     {r4-r9, pc}
        .endif
