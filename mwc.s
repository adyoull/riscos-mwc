@ MWC (MultiWorkerCores) 1.35 (build 135, 30 Dec 2026), interface level 17:
@ user-mode threads on the other cores of a multicore RISC OS machine, as a
@ relocatable module on the stock ROM. Native builds for the Raspberry Pi 4
@ (generic timer, GIC PPIs numbered by the BCM2711 HAL) and, with
@ --defsym PLAT_A9=1, the i.MX6 Quad/Dual/DualLite/Solo (Cortex-A9); see
@ build.sh. The version is the build number, BUILD below (since 1.05).
@ Begun 2026-11-30 (0.01, from the PiMWC gate prototypes). Assemble with GNU
@ as; link at 0; binary.
@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
        .syntax unified
@ (b61) Two builds from this source: the default is the Raspberry Pi 4 one
@ (Cortex-A72, the ARM generic timer). --defsym PLAT_A9=1 builds the
@ Cortex-A9 one (i.MX6, e.g. the ARMX6): no generic timer (the global timer
@ is the counter, each core's private timer the slice), no hardware divide,
@ no Hyp mode. Same name, SWIs, version and interface.
        .ifdef  PLAT_A9
        .arch   armv7-a
        .fpu    neon
        .else
        .arch   armv7ve
        .fpu    neon-vfpv4
        .endif
        .arm

@ ---- (b61) the platform layer. Each keeps every register but its outputs,
@ and the flags. The A9 forms call routines in the worker image (a9_*), which
@ both core 0 and the workers run (pc-relative, so in either copy).
        .macro  RDCNT lo, hi              @ the 64-bit counter
        .ifdef  PLAT_A9
        sub     sp, sp, #8
        push    {r0-r3, r12, lr}
        bl      a9_rdcnt
        str     r0, [sp, #24]
        str     r1, [sp, #28]
        pop     {r0-r3, r12, lr}
        ldr     \lo, [sp], #4
        ldr     \hi, [sp], #4
        .else
        mrrc    p15, 1, \lo, \hi, c14
        .endif
        .endm
        .macro  DIVU rd, rn, rm           @ rd = rn / rm (0 if rm is 0)
        .ifdef  PLAT_A9
        sub     sp, sp, #4
        push    {r0-r3, r12, lr}
        str     \rm, [sp, #-4]!
        str     \rn, [sp, #-4]!
        ldr     r0, [sp], #4
        ldr     r1, [sp], #4
        bl      a9_udiv
        str     r0, [sp, #24]
        pop     {r0-r3, r12, lr}
        ldr     \rd, [sp], #4
        .else
        udiv    \rd, \rn, \rm
        .endif
        .endm
        .macro  DIVUNE rd, rn, rm
        .ifdef  PLAT_A9
        beq     .Lud\@
        DIVU    \rd, \rn, \rm
.Lud\@:
        .else
        udivne  \rd, \rn, \rm
        .endif
        .endm
        .macro  T2US rd, rs, rt, mw       @ rd = rs counter ticks in µs (rt corrupted)
        .ifdef  PLAT_A9
        ldr     \rt, [\mw, #MW_RUS]       @ 2^32 / (ticks a µs): a multiply,
        umull   \rt, \rd, \rs, \rt          @ not a software divide
        .else
        ldr     \rt, [\mw, #MW_TPUS]
        udiv    \rd, \rs, \rt
        .endif
        .endm
        .macro  TMRCTL r                  @ this core's slice timer: r = 1 on, 0 off
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptctl
        pop     {r0-r3, r12, lr}
        .else
        mcr     p15, 0, \r, c14, c2, 1
        .endif
        .endm
        .macro  TMRVAL r                  @ ... r ticks from now
        .ifdef  PLAT_A9
        push    {r0-r3, r12, lr}
        mov     r0, \r
        bl      a9_ptval
        pop     {r0-r3, r12, lr}
        .else
        mcr     p15, 0, \r, c14, c2, 0
        .endif
        .endm
        .macro  SPIRQ rd                  @ rd = the IRQ mode's sp
        .ifdef  PLAT_A9
        sub     sp, sp, #4
        push    {r0, r1}
        mrs     r0, cpsr
        orr     r1, r0, #0xC0             @ (I and F masked while in IRQ mode)
        bic     r1, r1, #0x1F
        orr     r1, r1, #0x12
        msr     cpsr_c, r1
        mov     r1, sp
        msr     cpsr_c, r0
        str     r1, [sp, #8]
        pop     {r0, r1}
        ldr     \rd, [sp], #4
        .else
        mrs     \rd, sp_irq
        .endif
        .endm

        .equ BUILD,      135               @ test build number (worker image)
        .equ VERSION,    BUILD            @ the version is the build: 105 = 1.05 (MWC_Info r0)
        .include "build/version.inc"   @ (made by build.sh from BUILD: the strings below)
        .equ SWIBASE,    0x5B140          @ allocated by ROOL, 17 Dec 2026 (was the placeholder &5E700)
        .equ ERRBASE,    0x824400         @ allocated by ROOL, 17 Dec 2026 (was the placeholder &81A500)
        .equ MAXLIVE,    255              @ (0.33; 63 before) live threads in all, all tasks

@ ---- SWI numbers used (X forms)
        .equ XOS_WriteC,        0x20000
        .equ XOS_Write0,        0x20002
        .equ XOS_SWINumberToString, 0x20038
        .equ XOS_NewLine,       0x20003
        .equ XOS_GetEnv,        0x20010
        .equ XOS_Module,        0x2001E
        .equ XOS_ReadUnsigned,  0x20021
        .equ XOS_File,  0x20008
        .equ XOS_ReadVarVal,    0x20023
        .equ XOS_SetVarVal,     0x20024
        .equ XOS_SWINumberFromString, 0x20039
        .equ XOS_ReadMonotonicTime, 0x20042
        .equ XOS_ReadVduVariables, 0x20031
        .equ XOS_ClaimDeviceVector, 0x2004B
        .equ XOS_ReleaseDeviceVector, 0x2004C
        .equ XOS_AddCallBack,   0x20054
        .equ XOS_ReadSysInfo,   0x20058
        .equ XOS_ReadDynamicArea, 0x2005C
        .equ XOS_RemoveCallBack, 0x2005F
        .equ XOS_SynchroniseCodeAreas, 0x2006E
        .equ XOS_AMBControl,    0x20070
        .equ XOS_CallASWIR12,   0x20071
        .equ XOS_Hardware,      0x2007A
        .equ XOS_ConvertHex8,   0x200D4
        .equ XOS_ConvertCardinal4, 0x200D8
        .equ XWimp_ReadSysInfo, 0x600F2
        .equ XOS_ChangeEnvironment, 0x20040
        .equ XOS_CallAfter,     0x2003B
        .equ XOS_CallEvery,     0x2003C
        .equ XOS_Claim,         0x2001F
        .equ XOS_Release,       0x20020
        .equ XOS_RemoveTickerEvent, 0x2003D

@ ---- Module workspace (MW)
        .equ MW_WB,      0
        .equ MW_SC,      4
        .equ MW_IMG,     8
        .equ MW_NW,      12
        .equ MW_L1PT,    16
        .equ MW_L2PT,    20
        .equ MW_DB,      24
        .equ MW_DEV0,    28
        .equ MW_HALSB,   32
        .equ MW_IRQCLR,  36
        .equ MW_CBPEND,  40
        .equ MW_CBRUNS,  44
        .equ MW_IRQS,    48
        .equ MW_SERVED,  52
        .equ MW_TASKS,   56
        .equ MW_THREADS, 60
        .equ MW_FREQ,    64
        .equ MW_ALO,     68
        .equ MW_AHI,     72
        .equ MW_ACS,     76
        .equ MW_LAZY,    80
        .equ MW_FILTER,  84
        .equ MW_CLAIMED, 88
        .equ MW_OSTTBR,  92
        .equ MW_SWIRAMA, 96
        .equ MW_SWIRAMF, 100
        .equ MW_SWIFREG, 104
        .equ MW_SWIFDEREG, 108
        .equ MW_IRQEN,   112
        .equ MW_IRQSRC,  116
        .equ MW_CREATED, 120
        .equ MW_IRQDIS,  124
        .equ MW_BUF,     128              @ 64 bytes
        .equ MW_REUSED,  192
        .equ MW_SERVING, 196              @ TCB whose SWI core 0 is running now
        .equ MW_INREF,   200
        .equ MW_UNSAFE,  204              @ Service_PagesUnsafe seen
        .equ MW_SAFE,    208              @ Service_PagesSafe seen
        .equ MW_PATCHED, 212              @ private table entries moved
        .equ MW_FREED,   216              @ tasks ended by a service call
        .equ MW_PSRAW,   220              @ first PagesSafe entry, before and after (6 words)
        .equ MW_LOGN,    244              @ service log: count (8 entries of r1, r0, r2, cur_id)
        .equ MW_LOG,     256
        .equ MW_RECHAINS,248              @ exit handler chained again (Resume, Refresh)
        .equ MW_CAPTURES,252              @ application-space tables captured
        .equ MW_C0,      384              @ core 0's time by Wimp task (level 4)
        .equ MW_SWIPREG, 1440             @ Filter_RegisterPreFilter
        .equ MW_SWIPDEREG,1444
        .equ MW_PFILTER, 1448             @ our pre-filter is registered
        .equ MW_DEFER,   1452             @ (level 8) serving paused: a ticker event will resume it
        .equ MW_DEFERS,  1456             @ times serving stopped at the limit
        .equ MW_SRVST,   1460             @ counter (low word) when this callback's serving began
        .equ MW_WINST,   1464             @ counter (low word) when this 10 ms window began
        .equ MW_WINUSE,  1468             @ core 0's serving time in this window (ticks)
        .equ MW_IRQTOP,  1472             @ (0.13) sp_irq at init: the IRQ stack's top
        .equ MW_C0CLOSED,1476             @ (0.13) core 0's task has called Wimp_CloseDown
        .equ MW_SMPN,    1480             @ (0.13) user-mode pc samples taken
        .equ MW_HOLD,    1484             @ (0.13) the Wimp task core 0 was last given to (0: the Wimp)
        .equ MW_SLOTSV,  1488             @ (0.15) tables refreshed straight after a served slot SWI
        .equ MW_RFLT,    1492             @ (0.15) translation faults sent to core 0 for a refresh
        .equ MW_RFLTN,   1496             @ (0.15) ... of which a refresh was made
        .equ MW_LATN,    1500             @ (0.16) forwarded SWIs (and fault refreshes) served
        .equ MW_LATSUM,  1504             @ ... total µs from being sent to core 0 to being served
        .equ MW_LATMAX,  1508             @ ... the longest (µs)
        .equ MW_LATB0,   1512             @ ... under 10 µs
        .equ MW_LATB1,   1516             @ ... under 100 µs
        .equ MW_LATB2,   1520             @ ... under 1 ms
        .equ MW_LATB3,   1524             @ ... under 10 ms
        .equ MW_LATB4,   1528             @ ... longer
        .equ MW_SRVSUM,  1532             @ ... total µs core 0 spent running them
        .equ MW_SRVMAX,  1536             @ ... the longest (µs)
        .equ MW_DBUSR,   1540             @ doorbells taken with core 0 in user mode, IRQs on
        .equ MW_DBOTH,   1544             @ ... in any other mode (a SWI, handler, IRQs off)
        .equ MW_LATMAXN, 1548             @ the SWI that waited longest
        .equ MW_SRVMAXN, 1552             @ the SWI that ran longest
        .equ MW_SVT0,    1556             @ counter when the current SWI began
        .equ MW_WSN,     1560             @ (0.16b) samples of core 0 while a forwarded SWI waited over 1 ms
        .equ MW_C0WCB,   1564             @ (0.17) MWC_Core0Waits that didn't sleep: a callback was pending
        .equ MW_UPCV,    1568             @ (0.19) 1: on UpCallV
        .equ MW_INUPC,   1572             @ ... in its handler now
        .equ MW_UPCN,    1576             @ ... V3DRender's marked UpCall 6s seen
        .equ MW_UPCSRV,  1580             @ ... forwarded SWIs served inside them
        .equ MW_WSMP,    1728             @ ... the last 4: pc, SPSR, µs waited so far, the waiting SWI
        .equ MW_HOLDLO,  1584             @ when (counter)
        .equ MW_HOLDHI,  1588
        .equ MW_SMPTK,   1592             @ the sampler's ticks
        .equ MW_SMPWHY,  1596             @ why the last tick took nothing (1-4), or 0
        .equ MW_SMP,     1600             @ (0.14) 8 x 16: pc, lr_usr (0 if not user mode), counter lo, SPSR
        .equ MW_NOBLK,   1792             @ (0.20) serving inside a GPU wait: leave GPU waits
        .equ MW_UPCSKIP, 1796             @ ... forwarded GPU waits left for later
        .equ MW_PRBON,   1800             @ (0.21) this serve is a probe (timeout 0)
        .equ MW_PRBOK,   1804             @ ... isblk: the wait can be probed
        .equ MW_PRBT,    1808             @ ... the request's own timeout (2 words)
        .equ MW_PRBR,    1816             @ ... the thread's r0-r9 and PSR (11 words)
        .equ MW_SRVGEN,  1860             @ serve calls (a probe once each)
        .equ MW_PRBN,    1864             @ probes that found the wait done (served)
        .equ MW_PRBD,    1868             @ ... that didn't (left for later)
        .equ MW_SKIPR,   1872             @ (0.23) left for later: a sync-file wait or RESERVE
        .equ MW_SKIPA,   1876             @ ... its structure not readable and writable now
        .equ MW_SKIPT,   1888             @ (0.24) left for later: a GPU close (BO, sync object, sync file, file)
        .equ MW_INLOGN,  1892             @ ... SWIs served inside GPU waits, logged
        .equ MW_INLOG,   1896             @ ... the last 8: SWI, r1 (8 x 8 bytes)
        .equ MW_WDFIRED, 1984             @ (0.25) the watchdog: 1 once it has drawn its record
        .equ MW_WDFORCE, 1988             @ ... *MWCWatchdog test: draw now
        .equ MW_WDSEEN,  1992             @ ... MW_SMPTK when a worker last saw it move
        .equ MW_WDT0,    1996             @ ... counter (low word) then
        .equ MW_WDLIM,   2000             @ ... counter ticks of silence before it fires
        .equ MW_WDSCR,   2004             @ ... the screen: start, line length, log2 bpp, width, height
        .equ MW_WDLL,    2008
        .equ MW_WDBPP,   2012
        .equ MW_WDW,     2016
        .equ MW_WDH,     2020
        .equ MW_WDPCI,   2024             @ ... core 0's interrupted pc and PSR at its last 4 ticks
        .equ MW_WDPC,    2028             @ (4 x 8)
        .equ MW_WDON,    2060
        .equ MW_WDSIL,   2064             @ ... how long core 0 had been silent (ticks)
        .equ MW_WDBUF,   2068             @ ... a line of text (160 bytes)
        .equ MW_WDLAST,  2228             @ (0.26) when the record was last drawn
        .equ MW_WDGAP,   2232             @ ... the longest gap between a worker's looks
        .equ MW_WDY,     2236             @ ... y of the copy being drawn
        .equ MW_SVCTOP,  2240             @ (0.27) the SVC stack's top (page end)
        .equ MW_WDFRN,   2244             @ ... SWI frames found on it
        .equ MW_WDFR,    2248             @ ... up to 10: SWI, return address (80)
        .equ MW_ANYPRB,  2336             @ (0.28) *MWCProbe on: probe other tasks' GPU waits
        .equ MW_PRBANY,  2340             @ ... this probe is one of those
        .equ MW_ANYOK,   2344             @ ... answered (done) that way
        .equ MW_ANYN,    2348             @ ... not done yet
        .equ MW_TTBDROP, 2352             @ (0.28) idle workers sent back to the OS's table
        .equ MW_GICD,    2368             @ (0.30) the GIC distributor, mapped (0: not)
        .equ MW_WDDRAWS, 2372             @ ... records drawn since on
        .equ MW_V3DOK,   2384             @ (0.31) V3DRender 0.59+ is loaded
        .equ MW_V3DCHK,  2388             @ ... MW_SMPTK when last looked (+1)
        .equ MW_INSRV,   2400             @ (0.35) serve is running (no nesting)
        .equ MW_CBAGAIN, 2404             @ ... a callback came while it was: again after
        .equ MW_CBSTALL, 2408             @ ... ticks with a callback pending but none run
        .equ MW_CBLAST,  2412             @ ... MW_CBRUNS when last looked
        .equ MW_CBHEAL,  2416             @ ... times a stuck pending callback was cleared
        .equ MW_STABO,   2432             @ (0.40) forwarded SWIs not in the table: 16 bytes
        .equ MW_LASTW,   2448             @ ... the last forwarded SWI's wait (µs)
        .equ MW_STAB,    2464             @ ... 32 x {SWI, count, wait µs, core-0 µs}
        .equ MW_KCTL0,   2976             @ (0.41) core 0's CNTKCTL before we set it
        .equ MW_HOLDN,   2980             @ (0.43) workers held for page moves: times
        .equ MW_HOLDT,   2984             @ ... total counter ticks held
        .equ MW_HOLDMAX, 2988             @ ... longest, ticks
        .equ MW_HOLDT0,  2992             @ ... CNTVCT (low) when this hold began
        .equ MW_HPAGES,  2996             @ ... pages in the Unsafe blocks
        .equ MW_HLOW,    3000             @ ... of which mapped below 512 MB
        .equ MW_HNONE,   3004             @ ... of which not mapped (logical -1)
        .equ MW_PFAST,   3008             @ (0.44) page moves needing no private-table patch
        .equ MW_LKT0,    3016             @ (0.45) core 0 waiting for the scheduler lock since (0: not)
        .equ MW_LKN,     3020             @ (0.45) times core 0 took it from a holder stuck 125 ms
        .equ MW_LKOWN,   3024             @ (0.45) ... the last holder (core + 1)
        .equ MW_LKFLT,   3028             @ (0.45) ... its D2_FAULT, F_LR, DFAR, F_SPSR
        .equ MW_LKLR,    3032
        .equ MW_LKFAR,   3036
        .equ MW_LKSPSR,  3040
        .equ MW_ANYT,    3012             @ (0.44) forwarded SWIs served in another task's turn
        .equ MW_FHOK,    3072             @ (0.46) 256 bits: file handles on a local disc, checked this serve
        .equ MW_FHREQ,   3104             @ (0.46) 256 bits: handles a forwarded file SWI asked about
        .equ MW_FSOK,    3136             @ (0.46) 256 bytes: filing system n a local disc? 0 not asked, 1 yes, 2 no
        .equ MW_LATMAXPC, 3392            @ (0.46a) the longest-waiting SWI's caller: pc after the SWI
        .equ MW_LATMAXLR, 3396            @ (0.46a) ... and its lr
        .equ MW_SLONG,   3456             @ (0.46b) per MW_STAB entry {longest wait µs, caller pc, lr}: 32 x 12
        .equ MW_WITO,    3840             @ (0.47) refresh: a worker still on the task after 125 ms (old table kept, not freed)
        .equ MW_UNSTO,   3844             @ (0.47) page move: a worker not idle after 125 ms
        .equ MW_PSB,     3848             @ (0.47) pages_safe: the "before" block (no RMA for pairs)
        .equ MW_PSA,     3852             @ ... the "after" block
        .equ MW_PSNORMA, 3856             @ ... moves patched without the pairs block (no RMA)
        .equ MW_TASK,    3860             @ (0.47b) MWC's own Wimp task: handle, -1 starting, 0 none
        .equ MW_PWORD,   3864             @ ... its priority poll word (set by the doorbell)
        .equ MW_TWAKES,  3868             @ ... times the poll word woke it
        .equ MW_CLREND,  3860             @ *MWCInfo reset clears up to here
        .equ MW_TPMS,    3872             @ (b61) counter ticks a ms (worked out once, at init)
        .equ MW_TP2MS,   3876             @ ... 2 ms
        .equ MW_TP2CS,   3880             @ ... 2 cs
        .equ MW_TPCS,    3884             @ ... 1 cs
        .equ MW_TOVH,    3888             @ ... a callback's overhead (1 / SERVE_OVH s)
        .equ MW_TBUD,    3892             @ ... the serve budget (SERVE_PCT % of 10 ms)
        .equ MW_TPUS,    3896             @ ... a µs (at least 1)
        .equ MW_RUS,     3900             @ ... 2^32 / MW_TPUS, for a multiply instead (A9)
        .equ MW_GTPHYS,  3904             @ (A9) the private memory region's physical base (CBAR)
        .equ MW_PTFREQ,  3908             @ (A9) the private timers' rate at load (Hz)
        .equ MW_CXSEQ,   3920             @ (A9) the counter's extension: seqlock count,
        .equ MW_CXHI,    3924             @ ... top word,
        .equ MW_CXLAST,  3928             @ ... the bottom word when last looked at
        .equ MW_ERRN,    3932             @ (b70) MWC SWIs that returned an error
        .equ MW_ERRSWI,  3936             @ ... the last one's SWI offset
        .equ MW_ERRNUM,  3940             @ ... and its error number
        .equ MW_TPRO0,   3944             @ (b71, A9) core 0's TPIDRURO as MWC found it
        .equ MW_C0WT,    3952             @ (b77) counter (low word) when MWC_Core0Wait last returned
        .equ MW_SRVFREE, 3956             @ ... this serve came straight from one: no limit
        .equ MW_FREEN,   3960             @ ... serves like that (for *MWCInfo)
        .equ MW_BOOSTOK, 3964             @ (b78) Portable_Speed2 is there: hold the clock up
        .equ MW_BWANT,   3968             @ ... 1: workers busy, want 'slow' = 'fast'
        .equ MW_BPEND,   3972             @ ... boost_cb asked for
        .equ MW_BOOSTED, 3976             @ ... 'slow' is held at 'fast' now
        .equ MW_BSLOW,   3980             @ ... the 'slow' speed index to put back
        .equ MW_BLAST,   3984             @ ... MW_SMPTK when a worker last had work
        .equ MW_BOOSTN,  3988             @ ... times held (for *MWCInfo)
        .equ MW_FHNEED,  3996             @ (b82) serves left that check handles (another task's file SWI asked)
        .equ MW_KEPTCD,  4008             @ (b88) tasks kept past Wimp_CloseDown till their exit
        .equ MW_MOVEDP,  4004             @ (b85) Service_MemoryMoved seen: serve_body checks the slot
        .equ MW_NOMAP,   4000             @ (b85) cur_id found &8000 unmapped (lazy swapping) and touched it
        .equ MW_C0WID,   3992             @ (b81) the task paged in at the last MWC_Core0Wait
        .equ MW_TICKV,   3948             @ (b73) TickerV claimed: it resumes paused serving
        .equ MW_TBLK,    4096             @ ... its Wimp_Poll block (256 bytes; add, not ldr)
        .equ MW_TSTK,    5120             @ ... its user stack top (MW_TBLK+256 up)
        .equ MW_CBF,     5120             @ (b90) the 15 words above hub_cb's frame, as found
        .equ CBF_N,      60               @ (from MW_CBF) callbacks checked
        .equ CBF_BAD,    64               @ ... found changed (and put back)
        .equ CBF_W,      68               @ ... last: word index
        .equ CBF_OLD,    72               @ ... its value as found
        .equ CBF_NEW,    76               @ ... the value it had been changed to
        .equ CBF_SWI,    80               @ ... the last SWI served before the check
        .equ CBF_PSR,    84               @ ... the last frame's word 9 (process_callbacks' r12: a PSR)
        .equ ICB,        96               @ (b91, from MW_CBF) the user registers as
                                          @ hub_irq found them (r0-r12, pc, psr)
        .equ ICB_OK,     156              @ ... 1: taken, not yet compared
        .equ ICB_N,      160              @ ... compared at the callback
        .equ ICB_BAD,    164              @ ... found different
        .equ ICB_REG,    168              @ ... last: register
        .equ ICB_CAP,    172              @ ... its value at the interrupt
        .equ ICB_FND,    176              @ ... its value at the callback
        .equ ICB_PC,     180              @ ... the program's pc
        .equ ICB_SEEN,   184              @ ... callbacks with no capture to match
        .equ ICB_RN,     188              @ ... differences by register (13 words)
        .equ MW_RISKN,   4032             @ (b92) forwarded SWIs that act on core 0's
        .equ MW_RISKS,   4036             @ ... program, not the thread: count, last
        .equ MW_DIAG,    4044             @ (b95, A9) the diagnostic register: core n's before,
                                          @ after at +8n, +8n+4 (cores 0-3: 32 bytes)
        .equ MW_HIST,    4080             @ (b97) the exception history block (0: none)
        .equ MW_NOHOLD,  4092             @ (b100) *MWCClockHold off: MWC never changes the CPU speed
        .equ MW_SCUD,    4084             @ (b99, A9) the SCU diagnostic register (+&30): before, after
        .equ MW_WBLK,    4076             @ (b96) *MWCWatch: its RMA block (0: off)
        .equ MW_NODB,    4040             @ (b94) *MWCDoorbell off: core 0's doorbell IRQ disabled
        .equ WB_BASE,    0                @ (b96) *MWCWatch block: first page watched
        .equ WB_NP,      4                @ ... pages
        .equ WB_NEXT,    8                @ ... the next page to check
        .equ WB_BAD,     12               @ ... pages found changed
        .equ WB_LADDR,   16               @ ... the last: its address
        .equ WB_LTIME,   20               @ ... OS_ReadMonotonicTime
        .equ WB_FADDR,   24               @ ... the first
        .equ WB_FTIME,   28
        .equ WB_NCAP,    32               @ ... pages captured (at most 4)
        .equ WB_SWEEPS,  36               @ ... whole sweeps done
        .equ WB_SKIP,    40               @ ... checks skipped (page not mapped)
        .equ WB_CAPA,    44               @ ... the captured pages' addresses (4)
        .equ WB_CAP,     64               @ ... the captured pages (4 x 4 KB)
        .equ WB_SUMS,    0x4100           @ ... a sum a page
        .equ HB_IDX,     0                @ (b97) exception history: the last entry written
        .equ HB_TOTAL,   4                @ ... entries written in all
        .equ HB_TICK,    8                @ ... MWC's 2 cs tick (kept by smp_tick)
        .equ HB_FROZEN,  12               @ ... non-zero: not recording
        .equ HB_MAGIC,   16               @ ... "HIST"
        .equ HB_FRZTK,   20               @ (b99) MWC's tick at the last freeze (0: never)
        .equ HB_CMDS,    24               @ (b99) *MWCHist commands seen
        .equ HB_FRZN,    28               @ (b99) freezes asked for
        .equ HB_SPIDX,   36               @ (b100) CPU speed changes MWC made: count
        .equ HB_SPLOG,   64               @ ... the last 16: tick, then 1 up/2 back | MHz<<8
        .equ HB_VANA,    256              @ (b102, A9) ANATOP mapped (0: not yet)
        .equ HB_VSTEP,   260              @ ... *MWCVoltage: 25 mV steps over the HAL's (0: off)
        .equ HB_VBASE,   264              @ ... PMU_REG_CORE as the HAL last set it
        .equ HB_VMINE,   268              @ ... what MWC wrote
        .equ HB_VFIX,    272              @ ... times MWC put its raise back
        .equ HB_VBO,     276              @ ... ticks with a brownout status bit set
        .equ HB_VTK,     280              @ ... ticks looked at
        .equ HB_VBOOR,   284              @ ... brownout status bits seen (OR)
        .equ ANA_PHYS,   0x020C8000       @ i.MX6 CCM_ANALOG/PMU
        .equ CCM_PHYS,   0x020C4000       @ i.MX6 CCM
        .equ HB_CCM,     288              @ (b103, A9) CCM mapped (0: not yet)
        .equ HB_CAPMHZ,  292              @ ... *MWCClockCap: the cap (0: off)
        .equ HB_CAPDIV,  296              @ ... its PLL_ARM DIV_SELECT (MHz / 12)
        .equ HB_CAPSEL,  300              @ ... its regulator step (lowered to, never raised)
        .equ HB_HIPLL,   304              @ ... PLL_ARM before the cap went on
        .equ HB_HIREG,   308              @ ... PMU_REG_CORE before the cap went on
        .equ HB_CAPN,    312              @ ... times capped
        .equ HB_UNCAPN,  316              @ ... times given back
        .equ HB_CAPIDLE, 320              @ ... ticks the workers have been idle while capped
        .equ HB_CAPFAIL, 324              @ ... PLL didn't lock (the cap then turns itself off)
        .equ HB_SAVSLOW, 328              @ ... Portable's slow and fast indices before
        .equ HB_SAVFAST, 332
        .equ HB_CAPLONG, 336              @ ... longest switch (counter ticks)
        .equ HB_CAPRE,   340              @ ... re-capped after something else changed the PLL
        .equ HB_CAPBUSY, 344              @ ... uncaps put off: the scheduler lock was held
        .equ HB_UNCAPFAIL, 348            @ (b112) give-backs whose PLL didn't lock (left at the cap's clock)
        .equ HB_VBOCAP,  352              @ (b128) of HB_VBO's ticks, those with the clock capped
        .equ HB_VTKCAP,  356              @ ... of HB_VTK's, the same
        .equ HB_VBOLAST, 360              @ ... HB_VTK at the last dip
        .equ HB_VBOMHZ,  364              @ ... and the clock then (MHz; 0: none yet)
        .equ HB_RING,    1024             @ ... 4096 entries: return pc, then PSR(low 8) | type<<8 | tick<<16
        .equ HB_SIZE,    1024+32768
        .equ MW_TASKNEW, 4020             @ (b130) a program has started in memory MWC couldn't name: (1): free_dead looks
        .equ MW_ANYDEAD, 4024             @ ... a record may have TK_DEAD set: pfilt looks for a sign of life
        .equ MW_LSWI,    4028             @ (b90) the SWI serve_body ran last
        .equ MW_MONO,    3912             @ (b107) OS_ReadSysInfo 6 item 77: the kernel's MetroGnome (0: none)
        .equ MW_HDEPTH,  3916             @ (b107) Service_PagesUnsafe outstanding (nesting)
        .equ MW_HKIND,   4012             @ ... the outermost one's hold: 0 all workers, 1 tasks, 2 none
        .equ MW_HNARR,   3400             @ ... holds of only the tasks that map the pages (*MWCInfo reset clears)
        .equ MW_HSKIP,   3404             @ ... holds not needed (no worker can reach the pages)
        .equ MW_HESC,    3408             @ ... narrowed holds made whole (a new private table meanwhile)
        .equ MW_ORPHAN,  4016             @ (b107) a table may be in use that no task lists (a refresh or
                                          @ table drop timed out, or a refresh failed): hold every worker
        .equ MW_EXT,     5376             @ (b107) more words (add first: past ldr's reach)
        .equ EX_FPNODE,  0                @ ... the kernel's free pool area node (0: unknown)
        .equ EX_CAMP,    4                @ ... where the CAM's address is kept (OS_ReadSysInfo 6 item 0)
        .equ EX_CAMMAX,  8                @ ... where its last page number is kept (item 1)
        .equ EX_K0ORPH,  12               @ ... page moves holding every worker: MW_ORPHAN,
        .equ EX_K0TTB,   16               @ ... a worker on a table no task lists,
        .equ EX_K0HIGH,  20               @ ... a page the kernel maps from 512 MB up,
        .equ EX_K0ENT,   24               @ ... a section or 64K entry in a slot table,
        .equ EX_K0CAM,   28               @ ... a page neither in a table nor the free pool,
        .equ EX_K0MOVED, 32               @ ... a slot change not checked yet (MW_MOVEDP),
        .equ EX_K0NOFP,  36               @ ... the free pool not found at load,
        .equ EX_K0BIG,   40               @ ... more than 4 pages, or inside another move
        .equ EX_SCR,     48               @ (b108) a 4K page of ours (RMA) to map a moving page at, cacheable
        .equ EX_SCRRAW,  52               @ ... its RMA block
        .equ EX_CLN,     56               @ ... moving pages cleaned out of the caches
        .equ EX_CLNOW,   60               @ ... of which at 'Nowhere' (not mapped on core 0: the kernel copies those uncached, no clean)
        .equ EX_CLFAIL,  64               @ ... not cleaned: no scratch page, or it isn't a 4K page entry
        .equ EX_CLSAFE,  68               @ ... cleaned again at Service_PagesSafe (lines a held worker may have fetched)
        .equ EX_CLEXIT,  72               @ ... pages of a threaded task's slot cleaned as its threads went (free_task)
        .equ EX_FMASK,   76               @ (b109) this move's pages a private table maps (pmv_class), bit each; -1 all
        .equ EX_CLSKIP,  80               @ ... moving pages not cleaned: no private table maps them (narrowed)
        .equ EX_TCLU,    84               @ ... µs cleaning at Service_PagesUnsafe
        .equ EX_TCLS,    88               @ ... µs cleaning again at Service_PagesSafe
        .equ EX_TNH0,    92               @ ... counter (low) when this narrowed hold began
        .equ EX_TNH,     96               @ ... µs in narrowed holds (Unsafe to Safe), in all
        .equ EX_TNHMAX,  100              @ ... the longest one
        .equ EX_TEXIT,   104              @ ... µs cleaning slots as threads ended
        .equ EX_NEXIT,   108              @ ... times
        .equ EX_TCLASS,  112              @ ... µs in pmv_class (Unsafe: which tasks map the pages)
        .equ EX_TWAIT,   116              @ ... µs waiting for the marked tasks' threads to stop (narrowed)
        .equ EX_TPSAFE,  120              @ ... µs in pages_safe (patching the private tables)
        .equ EX_DBHOLD,  124              @ ... doorbells rung to stop threads at once for a hold (wait_idle)
        .equ EX_PLN,     128              @ ... private-table entries pmv_class found mapping this move's pages (> PLMAX: too many)
        .equ EX_PFAST,   132              @ ... narrowed moves patched from that list (no table walk, no bump_gen)
        .equ EX_PL,      136              @ ... the list: {entry address, page index, task} x PLMAX
        .equ PLMAX,      16
        .equ EX_GPTCR,   336              @ (b110, A9) the GPT's GPT_CR at load: before, after (WAITEN set)
        .equ EX_CCMVA,   344              @ (b111, A9) the CCM, mapped at load (0: not)
        .equ EX_ANAVA,   348              @ ... CCM_ANALOG (PLL_ARM), mapped at load (0: not)
        .equ EX_SLICE,   352              @ ... private-timer ticks a ms now in the workers' D2_SLICE (0: load's)
        .equ EX_SLICEP,  356              @ ... the last tick's figure (applied when two ticks agree)
        .equ EX_SLICEN,  360              @ ... times the slice was changed
        .equ EX_ARMKHZ,  364              @ ... the CPU clock (kHz) worked out from the CCM
        .equ EX_PMIN,    368              @ (b112) pmv_class: the moving pages' lowest physical address
        .equ EX_PMAX,    372              @ ... highest
        .equ EX_PPA,     376              @ ... each (4 words; page-aligned)
        .equ EX_CLWAY,   392              @ (b112, A9) task_clean: L2 cleaned by way (times)
        .equ EX_TWAYMAX, 396              @ ... its longest (us, IRQs off)
        .equ EX_L2PF0,   400              @ (b115, A9) the L2C-310's Prefetch Control as found at load
        .equ EX_L2PF1,   404              @ ... as MWC left it
        .equ EX_USBLO,   408              @ (b118) USBDriver's code: from
        .equ EX_USBHI,   412              @ ... to (0: not found)
        .equ EX_USBT,    416              @ ... the 2 cs tick it was last looked up
        .equ EX_USBN,    420              @ ... 1 while MWC's callback runs inside USBDriver's wait
        .equ EX_USBHELD, 424              @ ... 1: a file SWI was left for the next tick
        .equ EX_USBHC,   428              @ ... times one was left
        .equ EX_RESTT,   432              @ (b119) counter (low) when serving last paused: core 0's rest began
        .equ EX_RESTN,   436              @ ... the least it lasts (ticks): a quarter of the serving, 2.5-10 ms
        .equ EX_RTASK,   440              @ ... the first task back from Wimp_Poll in this rest (0: none yet)
        .equ EX_RTIME,   444              @ ... counter (low) when it last came back
        .equ EX_RIDLE,   448              @ ... rests ended early, the tasks having nothing to do
        .equ EX_L1SEQ,   452              @ (b120) MWC_CacheOp 4: the last SC_L1REQ used
        .equ EX_L1N,     456              @ ... times done
        .equ EX_L1MAX,   460              @ ... the longest (us)
        .equ EX_L1BAD,   464              @ ... times a worker didn't answer
        .equ EX_PRT,     468              @ (b122) the kernel's table of RAM (OS_ReadSysInfo 6 item 3; 0: unknown)
        .equ EX_LZP,     472              @ ... while a table is captured: the slot's page pool (0: touch its pages),
        .equ EX_LZL,     476              @ ... its list of page numbers,
        .equ EX_LZT,     480              @ ... a page entry's attributes there,
        .equ EX_LZN,     484              @ ... its pages
        .equ EX_LZC,     488              @ ... pages not mapped in, taken from the list
        .equ EX_LZF,     492              @ ... pages mapped in by touching them
        .equ EX_LZB0,    496              @ ... (LZCHECK) entries that differed from the kernel's: how many,
        .equ EX_LZB1,    500              @ ... the last: ours,
        .equ EX_LZB2,    504              @ ... the kernel's
        .equ EX_LZW,     508              @ ... which of lazy_set's checks failed last (1 to 9; 0: none has),
        .equ EX_LZWN,    512              @ ... and how often
        .equ EX_LATER,   516              @ ... tables not made during a slot's growth (s_moved)
        .equ EX_LZSV,    520              @ ... in a service call: touch nothing the kernel hasn't mapped
        .equ EX_LZPT,    524              @ ... the last table has pages left out (refresh: check it again)
        .equ EX_LTK,     528              @ (b126) a page move that never ends: centiseconds since the outermost Unsafe,
        .equ EX_LSP,     532              @ ... sp_svc in Unsafe's handler (moves inside one another: the highest),
        .equ EX_LN,      536              @ ... its pages (over 4: any table may map them),
        .equ EX_LPA,     540              @ ... their physical addresses (4 words),
        .equ EX_LLA,     556              @ ... the first one's logical address,
        .equ EX_LPEND,   560              @ ... lost_cb is asked for
        .equ EX_LKEPT,   564              @ ... a task may be kept off the cores (TK_HOLD bit 3)
        .equ EX_LOSTN,   568              @ ... moves given up on (for *MWCInfo),
        .equ EX_LOSTT,   572              @ ... the last: cs held,
        .equ EX_LOSTP,   576              @ ... its pages,
        .equ EX_LOSTL,   580              @ ... its first page's logical address,
        .equ EX_LOSTK,   584              @ ... tasks kept off the cores for their tables, in all
        .equ EX_LOSTR,   588              @ ... and given a new table since
        .equ EX_LWAIT,   592              @ ... a new table was refused: ticks before trying again
        .equ EX_CBPN,    596              @ (b127) callback frames whose PSR isn't user mode's: how many,
        .equ EX_CBPV,    600              @ ... the last one's PSR as found, before we serve
        .equ EX_CBPA,    604              @ ... its PSR after
        .equ EX_CBPC,    608              @ ... its pc
        .equ EX_ORPHN,   612              @ (b130) threads ended whose SWI on core 0 never came back
        .equ EX_BM,      616              @ (b132) the page map: a bit for each 4K page below 4 GB that a
                                          @ listed private table may map (0: none, every table is searched)
        .equ EX_BMD,     620              @ ... 1: a table or page has gone since it was made: bits may be left over
        .equ EX_BMODD,   624              @ ... 1: a table has an entry that isn't a 4K page: don't use the map
        .equ EX_BMN,     628              @ ... moves it answered (no table searched),
        .equ EX_BMR,     632              @ ... times it was made again,
        .equ EX_GROWN,   636              @ ... moves searched as usual with a slot grown since (TK_STALE 2)
        .equ EX_UNCL,    640              @ (b133) this move passed over a table whose pages may be in a worker's cache
        .equ EX_SHED,    644              @ ... ended programs' tables given back (tk_shed; *MWCInfo)
        .equ EX_ASK,     648              @ (b134) 1: a table was left marked in a service call: the next tick asks for a check
        .equ EX_END,     652
        .equ BM_SIZE,    0x20000          @ (2^20 pages / 8)
        .equ LOST_CS,    300              @ (b126) give a page move up after this long
        .equ EX_PHMODE,  44               @ (b107) 1: narrowed page-move holds (MWC$PageHold "narrow" at load); 0: every worker
        .equ MW_SIZE,    6144             @ (an ARM immediate; b109: the patch list)
@ (b112) Layout checks: the blocks' fields stay inside them.
        .if     (EX_PL + PLMAX * 12) > EX_GPTCR
        .error  "MW_EXT: the patch list runs into EX_GPTCR"
        .endif
        .if     (MW_EXT + EX_END) > MW_SIZE
        .error  "MW_EXT runs past MW_SIZE"
        .endif
        .if     (MW_NOHOLD + 4) > MW_TBLK
        .error  "MW fields run into MW_TBLK"
        .endif
        .equ SERVE_PCT,  40               @ serve forwarded SWIs for at most this % of each 10 ms
        .equ SERVE_OVH,  400000           @ each callback also costs 1/this s (IRQ, callback)
@ ---- Core 0's time (at MW_C0): between a task's return from Wimp_Poll
@ (post-filter) and its next Wimp_Poll (pre-filter) the time is that task's;
@ the rest is the Wimp's and idle.
        .equ C0_CUR,     0                @ Wimp task handle running now (0: in the Wimp)
        .equ C0_STLO,    4                @ counter when that began (0: not yet)
        .equ C0_STHI,    8
        .equ C0_IDLELO,  12               @ the Wimp and idle
        .equ C0_IDLEHI,  16
        .equ C0_N,       20               @ entries in use
        .equ C0_NEXT,    24               @ the one to reuse when full
        .equ C0_E,       32               @ 64 x (handle, time lo, hi, polls)
        .equ C0_MAX,     64

@ ---- Worker block header (permanent, in the RMA; found again through MWC$Workers)
        .equ WH_MAGIC,   0
        .equ WH_BUILD,   4
        .equ WH_NW,      8
        .equ WH_SC,      12
        .equ WH_D2,      16               @ +4*core
        .equ WH_IMG,     32
        .equ WH_RAW,     36
        .equ WH_SIZE,    256
        .equ MAGIC,      0x5743574D       @ "MWCW"

@ ---- Scheduler block (shared by every core)
        .equ SC_LOCK,    0
        .equ SC_HEAD,    4
        .equ SC_TAIL,    8
        .equ SC_MASK,    12
        .equ SC_DONE,    16
        .equ SC_PUSHES,  20
        .equ SC_WAITS,   24
        .equ SC_WAKES,   28
        .equ SC_FWDS,    32
        .equ SC_FWDHEAD, 36
        .equ SC_FWDTAIL, 40
        .equ SC_WAITHEAD,44
        .equ SC_HOLD,    48               @ non-zero: no thread may start (pages moving)
        .equ SC_LIVE,    52
        .equ SC_FAULTS,  56
        .equ SC_KILLS,   60
        .equ SC_BUSY,    64               @ +4*core: 1 while running a thread
        .equ SC_CUR,     80               @ +4*core: the thread it's running
        .equ SC_GEN,     96               @ bumped when private tables change
        .equ SC_REL,     100              @ bumped when core 0 releases a hold
        .equ SC_MOVETO,  104              @ a newer worker block: idle cores move to it
        .equ SC_NDLLO,   108              @ earliest futex deadline (0: none), loosely kept
        .equ SC_NDLHI,   112
        .equ SC_TIMEOUTS,116
        .equ SC_C0WADDR, 120              @ the word core 0 waits on (MWC_Core0Wait), or 0
        .equ SC_C0WOKE,  124              @ set by a worker's FutexWake on that word
        .equ SC_Q,       128              @ 256 slots (0.33; 64 before): MAXLIVE + 1
        .equ SC_FLOGN,   1152             @ thread faults logged (0.10), kept after the task ends
        .equ SC_FLOGI,   1156             @ the entry to write next (0-2)
        .equ SC_FREGS,   1168             @ (b86) the last fault's r0-r12, sp, lr, pc, cpsr (17 words)
        .equ SC_FREGT,   1240             @ ... and its TCB
        .equ SC_FLOG,    1280             @ 3 x 40: TCB, Wimp task, kind, FSR, FAR, pc, lr, sp, counter lo, hi
        .equ SC_FWNE,    1400             @ (0.37) futex waits not slept: the word had changed
        .equ SC_FWPAST,  1404             @ ... the deadline had passed
        .equ SC_FWBAD,   1408             @ ... the word couldn't be read
        .equ SC_SYNCR,   1412             @ (0.39) OS_SynchroniseCodeAreas on workers: by address
        .equ SC_SYNCW,   1416             @ ... whole form asked for
        .equ SC_SYNCX,   1420             @ ... a range done with the whole I-cache (too big, or unreadable)
        .equ SC_WFIB,    1424             @ (b65, A9) a byte a core: 1 while that worker sleeps in WFI
                                          @ (bytes 1-3 for cores 1-3; byte 0 stays 0, so one
                                          @ word load sees whether any worker sleeps)
        .equ SC_RSTPARK, 1428             @ (b72, A9) the machine is restarting: workers stop for good
        .equ SC_DBDEV,   1432             @ (b75) the HAL doorbell device (Ring: cores as a bit mask)
        .equ SC_QW,      1440             @ (b74) +16*core: starts while a core was idle: count,
                                          @ wait sum (64-bit counter ticks), longest
        .equ SC_PRIOS,   1440             @ (b118) a thread's priority has been set (until none lives);
                                          @ (SC_QW's core 0 entry: core 0 runs no threads)
        .equ SC_PREN,    1444             @ ... low threads stopped for higher ones
        .equ SC_PREB,    1448             @ ... +core: a byte, 1 while that core is asked to choose again
        .equ SC_NWK,     1452             @ (b118) the number of worker cores
        .equ SC_L1REQ,   1504             @ (b120) not 0: every worker cleans its L1 data cache now, then waits for 0
        .equ SC_L1ACK,   1504             @ ... +4*core: the last SC_L1REQ that core has done
        .equ SC_NODB,    1520             @ (b94) *MWCDoorbell off: workers don't ring core 0
        .equ SC_CAPMODE, 1524             @ (b103, A9) *MWCClockCap on: workers run only while capped
        .equ SC_CAPPED,  1528             @ ... 1 while core 0 has the clock at the cap
        .equ SC_CAPREQ,  1532             @ ... a worker has work and asks core 0 for the cap
        .equ SC_SIZE,    1536

@ ---- Per-core data (D2); TPIDRPRW points at it on each worker
        .equ D2_READY,   0
        .equ D2_OSTTBR,  4
        .equ D2_STK_SVC, 8
        .equ D2_STK_ABT, 12
        .equ D2_STK_UND, 16
        .equ D2_STK_IRQ, 20
        .equ D2_STK_FIQ, 24
        .equ D2_SCTLR,   28
        .equ D2_TTBR0,   32
        .equ D2_MPIDR,   36
        .equ D2_CPSR,    40
        .equ D2_SCHED,   44
        .equ D2_CORE,    48
        .equ D2_SLICE,   52
        .equ D2_CUR,     56
        .equ D2_CURTTB,  60
        .equ D2_STATE,   64
        .equ D2_FAULT,   68
        .equ D2_F_LR,    72
        .equ D2_F_SPSR,  76
        .equ D2_DFSR,    80
        .equ D2_DFAR,    84
        .equ D2_IFSR,    88
        .equ D2_IFAR,    92
        .equ D2_FPEXC,   96
        .equ D2_PROGLOG, 100
        .equ D2_GEN,     104
        .equ D2_DBELL,   108
        .equ D2_HALSB,   112
        .equ D2_IRQSRC,  116
        .equ D2_IRQCLR,  120
        .equ D2_SWIBASE, 124
        .equ D2_TIMERDEV,128
        .equ D2_IRQEN,   132
        .equ D2_TICKS,   136
        .equ D2_SPUR,    140
        .equ D2_OTHER,   144
        .equ D2_RUNS,    148
        .equ D2_WFES,    152
        .equ D2_ENRES,   156
        .equ D2_OTHERDEV,160
        .equ D2_TFAULTS, 164
        .equ D2_FWDS,    168
        .equ D2_SEENP,   172              @ SC_PUSHES and SC_REL at this core's last look
        .equ D2_SEENR,   176
        .equ D2_POPS,    180              @ looks at the run queue (lock taken)
        .equ D2_RUNSTLO, 184              @ counter when the current thread started (0: none)
        .equ D2_RUNSTHI, 188
        .equ D2_BUSYLO,  192              @ time spent running threads (counter ticks)
        .equ D2_BUSYHI,  196
        .equ D2_WDMW,    200              @ (0.25) the MW whose watchdog is on (0: off)
        .equ D2_WDLC,    204              @ (0.26) when this worker last looked
        .equ D2_TTBDROP, 208              @ (0.28) set by core 0: leave the private table
        .equ D2_FDELIV,  212              @ (0.45) faults handed to the thread's own handler
        .equ D2_FASTT,   216              @ (0.47b) ticks that let the thread run on (nothing else to run)
        .equ D2_FREQ,    220              @ (b61) counter Hz, for MWC_ReadCounter here
        .equ D2_EMPTY,   224              @ (b61, A9) WFE wakes in a row that found nothing
        .equ D2_WAKEW,   228              @ (b64, A9) WFI returns while idle
        .equ D2_DBDEV,   232              @ (b65, A9) this core's doorbell interrupt (SGI 0)
        .equ D2_DBW,     236              @ (b65, A9) doorbells taken (woken from WFI by new work)
        .equ D2_CNTEMU,  240              @ (b69, A9) counter reads (MRRC CNTVCT) answered here
        .equ D2_PARKED,  244              @ (b72, A9) 1: stopped for the restart, caches written out
        .equ D2_MONO,    248              @ (b107) address of the kernel's MetroGnome, or 0
        .equ D2_MONON,   252              @ (b107) OS_ReadMonotonicTime answered here
        .equ D2_LAST,    256              @ (b121) the last thread to run here: WHO (24 bytes): its TCB,
                                          @ Wimp task, name (kept after they've gone)
        .equ D2_PREV,    280              @ ... and the one before it (WHO)
        .equ D2_LAGOT,   304              @ ... late aborts (asynchronous external aborts) found waiting
                                          @ before a thread started: the FSR as one is taken
        .equ D2_LAN,     308              @ ... how many
        .equ D2_LAFSR,   312              @ ... the last: FSR,
        .equ D2_LALO,    316              @ ... counter,
        .equ D2_LAHI,    320
        .equ D2_LAWHO,   324              @ ... the last thread before it (WHO)
        .equ D2_LTN,     348              @ ... those that stopped a running thread: how many
        .equ D2_LTFSR,   352              @ ... the last: FSR,
        .equ D2_LTLO,    356              @ ... counter,
        .equ D2_LTHI,    360
        .equ D2_LTSL,    364              @ ... its slices so far (1: it had only just started),
        .equ D2_LTWHO,   368              @ ... the thread (WHO) and
        .equ D2_LTPREV,  392              @ ... the one before it here (WHO)
        .equ D2_LLN,     416              @ ... those found as a thread left the core (most likely its own
        .equ D2_LLFSR,   420              @ access): how many; the last: FSR,
        .equ D2_LLLO,    424              @ ... counter,
        .equ D2_LLHI,    428
        .equ D2_LLWHO,   432              @ ... the thread (WHO)
        .equ D2_SHIFT,   9
        .equ D2_SIZE,    512              @ 1 << D2_SHIFT: pop and sc_push find a core's D2 with it
        .if     (1 << D2_SHIFT) != D2_SIZE
        .error  "D2_SIZE must be 1 << D2_SHIFT"
        .endif
        .if     (D2_LAFSR - D2_LAN) != (D2_LLFSR - D2_LLN) || (D2_LAWHO - D2_LAN) != (D2_LLWHO - D2_LLN) || (D2_LALO - D2_LAN) != 8
        .error  "D2_LA and D2_LL must be laid out alike (late_take)"
        .endif
        .equ STK_SIZE,   8192             @ per core: FIQ 1K, IRQ 1K, UND 1K, ABT 1K, SVC 4K

@ ---- Thread control block (RMA)
        .equ T_STATE,    0      @ 0 queued, 1 running, 2 futex wait, 3 finished,
                                @ 4 killed, 5 faulted, 6 waiting for core 0, 7 core 0 running its SWI
        .equ T_RESULT,   4
        .equ T_TTB,      8
        .equ T_LAST,     12
        .equ T_MIGR,     16
        .equ T_SLICES,   20
        .equ T_CORES,    24
        .equ T_SKIP,     28
        .equ T_CTX,      32     @ r0-r12, sp, lr, pc, spsr, fpscr; D0-D31 at +80
        .equ T_WADDR,    368
        .equ T_NEXT,     372
        .equ T_TASK,     376
        .equ T_TP,       380
        .equ T_FKIND,    384    @ 1 undefined, 3 prefetch abort, 4 data abort, 6 SWI from Thumb
        .equ T_FSR,      388
        .equ T_FAR,      392
        .equ T_FPC,      396
        .equ T_SWI,      400
        .equ T_FLAGS,    404    @ bit 0: kill requested
        .equ T_MAGIC,    408
        .equ T_LINK,     412
        .equ T_DLLO,     416    @ futex wait deadline (CNTVCT), 0 = none
        .equ T_DLHI,     420
        .equ T_TPRW,     424    @ the thread's TPIDRURW (user-writable: saved per thread)
        .equ T_TIMELO,   428    @ time on a core (counter ticks)
        .equ T_TIMEHI,   432
        .equ T_CRES,     436    @ MWC_CacheOp stopped part way: where it goes on
        .equ T_CEND,     440    @ and the end of that range (0: none)
        .equ T_SUSP,     444    @ MWC_ThreadSuspend count (level 6): >0 = not to run
        .equ T_CTIME,    448    @ time on each worker core (core 1 first; 4 x 2 words)
        .equ T_PARENT,   480    @ the aux thread that made it (0: made on core 0)
        .equ T_PTAG,     484    @ the creator's core-0 identity, as the client gave it (0: none)
        .equ T_BORNLO,   488    @ counter when it was made
        .equ T_BORNHI,   492
        .equ T_NAME,     496    @ 16 bytes, NUL-terminated
        .equ T_RTRY,     512    @ (0.15) address of a translation fault retried after a refresh (0: none)
        .equ T_FWDT,     516    @ (0.16) counter (low word) when the thread was sent to core 0
        .equ T_PRBG,     520    @ (0.21) MW_SRVGEN when its GPU wait was last probed
        .equ T_ANYG,     524    @ (0.28) MW_SMPTK when probed while another task was paged in
        .equ T_PUSHT,    528    @ (b74) counter (low word) when queued; bit 0: a worker was idle then
        .equ T_PRIO,     532    @ (b117, level 16) priority, -16 to 15: 0 normal, higher first
        .equ T_COP,      536    @ (b124) what T_CRES belongs to: the operation + 1,
        .equ T_CSTA,     540    @ ... the range's start
        .equ T_CPC,      544    @ ... and the SWI's return address
        .equ T_ENEXT,    552    @ (b129) the next of the thread's own error blocks to use (0 to 3)
        .equ T_EBUF,     576    @ ... the four blocks: a forwarded SWI's error is copied here
        .equ T_EN,       4      @ (a power of two)
        .equ T_ESIZE,    256
        .equ T_SIZE,     T_EBUF + T_EN*T_ESIZE    @ (b129: 552 before) (b124: 536 before) (b117: 532 before) (b74: 528 before) (0.21: 512 before; 0.15-0.20 had T_RTRY/T_FWDT on top of T_NAME)
        .equ TMAGIC,     0x5443574D       @ "MWCT"
        .equ FB_SIZE,    344    @ (0.45) a fault block: kind, FSR, FAR, pc, r0-r15, CPSR, FPSCR, D0-D31

@ ---- Task record (RMA): one per application space with threads
        .equ TK_NEXT,    0
        .equ TK_ID,      4      @ physical page at &8000: which task is paged in
        .equ TK_WIMP,    8
        .equ TK_HOLD,    12     @ bit 0 parked (MWC_Park), bit 1 table being replaced, 2 its pages moving, 3 (b126) a move that never ended may have moved them
        .equ TK_TTB,     16
        .equ TK_BLOCK,   20
        .equ TK_L1,      24
        .equ TK_NMB,     28
        .equ TK_LIMIT,   32
        .equ TK_THREADS, 36
        .equ TK_OLDEXIT, 40     @ the exit handler MWC chained onto (and its r12)
        .equ TK_OLDR12,  44
        .equ TK_EXITSET, 48
        .equ TK_FAULTW,  52     @ word in the task's memory: MWC writes a faulted thread's handle
        .equ TK_FWDW,    56     @ RMA word set non-zero when a thread forwards a SWI or faults (level 7)
        .equ TK_FENTRY,  60     @ (0.45, level 14) user-mode fault entry (0: threads end at a fault)
        .equ TK_STALE,   64     @ (b107) 1: a slot change seen while its &8000 wasn't mapped: unchecked
                                @ (b132) 2: the slot has only grown since its table was made
        .equ TK_PART,    68     @ (b122) the slot's end when its table was made: TK_LIMIT, but
                                @ kept when that is 0 (pages left out: check it again)
        .equ TK_NEW,     72     @ (b130) a program has started in memory MWC couldn't name since: this record
                                @ may be an ended program's (1; 2: its table made afresh since, not looked at yet)
        .equ TK_PLAIN,   76     @ ... 1: no Wimp handle when the record was made (not in a TaskWindow either)
        .equ TK_DEAD,    80     @ ... 1: a SWI served for it never came back (orphans): perhaps it ended there
        .equ TK_SIZE,    84
@ (b112) Layout checks: each block's last field inside it.
        .if     (D2_LLWHO + 24) > D2_SIZE
        .error  "D2 fields run past D2_SIZE"
        .endif
        .if     (T_CPC + 4) > T_ENEXT || (T_ENEXT + 4) > T_EBUF
        .error  "T fields run past T_SIZE"
        .endif
        .if     (HB_UNCAPFAIL + 4) > HB_RING
        .error  "HB fields run into HB_RING"
        .endif
        .if     (SC_CAPREQ + 4) > SC_SIZE
        .error  "SC fields run past SC_SIZE"
        .endif
        .if     (MW_CBF + ICB_RN + 52) > MW_EXT
        .error  "MW_CBF's block runs into MW_EXT"
        .endif
        .if     (TK_DEAD + 4) > TK_SIZE
        .error  "TK fields run past TK_SIZE"
        .endif

@ ---- Worker image entry table (offsets of the words at its start)
        .equ IMG_ENTRY,  0
        .equ IMG_VTAB,   4
        .equ IMG_EXIT,   8
        .equ IMG_LOCK,   12
        .equ IMG_UNLOCK, 16
        .equ IMG_PUSH,   20
        .equ IMG_WAKE,   24
        .equ IMG_REAP,   28
        .equ IMG_QREM,   32
        .equ IMG_UWAIT,  36
        .equ IMG_UFWD,   40
        .equ IMG_ADOPT,  44

@ ---- Stage 1 data, at bootstrap+&200
        .equ D1_PROG,   0
        .equ D1_CPSR,   4
        .equ D1_DACR,   8
        .equ D1_PRRR,   12
        .equ D1_NMRR,   16
        .equ D1_VBAR,   20
        .equ D1_TTTBR,  24
        .equ D1_SCTLR,  28
        .equ D1_STAGE2, 32
        .equ D1_LOGDATA,36
        .equ D1_ECTLR,  40
        .equ D1_ECTLRH, 44
        .equ D1_ACTLR,  48
        .equ D1_ECTLR2, 52
        .equ D1_STEP,   56
        .equ D1_D2,     60
        .equ D1_OSTTBR2,64
        .equ D1_DIAGSET,68                @ (b95, A9) diagnostic register bits to set (errata)
        .equ D1_DIAGB,  72                @ ... as the core came up
        .equ D1_DIAGA,  76                @ ... after

@ Call a routine in the worker image (shared by core 0 and the workers).
@ Uses r12 and lr; r11 = MW.
        .macro WCALL idx
        ldr     r12, [r11, #MW_IMG]
        ldr     lr, [r12, #\idx]
        add     r12, r12, lr
        blx     r12
        .endm
        .macro PS s
        bl      pinl
        .asciz  "\s"
        .balign 4
        .endm
        .macro SETV
        msr     cpsr_f, #0x10000000
        .endm
        .macro CLRV
        msr     cpsr_f, #0
        .endm

@ (b121) On a worker, in MWC's code (r12 = D2): take a late abort that is
@ waiting (ISR.A; see late_take), and count it at rec, D2_LAN or D2_LLN.
@ The dsb first gives a write on its way the time to report. Corrupts r1-r3.
        .macro LATEABT rec
        dsb
        mrc     p15, 0, r1, c12, c1, 0    @ ISR
        tst     r1, #0x100
        movwne  r1, #\rec
        blne    late_take
        .endm

@ (b111) Ring the doorbells: r0 = the doorbell device, r1 = a mask of
@ cores. Corrupts r0-r3, r12 and lr, as the HAL's DBellRing. The A9 build
@ writes GICD_SGIR itself (a9_ring); the Pi calls the HAL.
        .macro DBRING
        .ifdef  PLAT_A9
        bl      a9_ring
        .else
        ldr     r2, [r0, #68]             @ HALDevice_DBellRing (cores mask)
        blx     r2
        .endif
        .endm

        .text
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
        .endif

@ =========================================================================
@ Initialisation
mod_init:
        push    {r7-r12, lr}              @ r12 = the private word pointer
        @ SMP module? We don't run beside it.
        mov     r0, #18
        adr     r1, str_smp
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
        str     r0, [r11, #MW_FREQ]
        .endif
        bl      mk_div                    @ (b61) the divisions by it, once
        .ifdef  PLAT_A9
        @ (b71) Core 0's TPIDRURO: UnixLib takes a non-zero value as "this
        @ is a thread on a worker" (the Pi's firmware leaves it 0; RISC OS
        @ doesn't use it). A Cortex-A9 comes out of reset with it unknown,
        @ and the ARMX6 had it set: UnixLib then took core 0 for an aux
        @ thread and spun for ever on the big lock. Cleared (noted for
        @ *MWCInfo).
        mrc     p15, 0, r0, c13, c0, 3
        str     r0, [r11, #MW_TPRO0]
        mov     r0, #0
        mcr     p15, 0, r0, c13, c0, 3
        .endif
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
1:      str     r3, [r11, #MW_GICD]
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

        .ifdef  PLAT_A9
@ (b61, A9) The timers. The ARMX6's CPU clock changes as it runs, and the
@ Cortex-A9's global and private timers run at half of it, so neither can
@ be the counter. The counter is the i.MX6's EPIT2 (HAL timer 2, found
@ stopped: the HAL has GPT as its centisecond timer) on ipg_clk, which
@ doesn't follow the CPU clock: a 32-bit down-counter, made 64-bit by
@ a9_cntupd every 2 cs (MW_CX*). The private timers (CBAR+&600) still
@ time slices; their rate is measured here, at load, for D2_SLICE (a
@ slice is longer while the CPU runs slower). r11 = MW. V set, r0 an
@ error, if it can't.
        .equ    EPIT2_PHYS, 0x020D4000
a9_tminit:
        push    {r0-r7, r12, lr}
        mrc     p15, 4, r1, c15, c0, 0    @ CBAR: the private memory region
        lsr     r1, r1, #13
        lsl     r1, r1, #13
        str     r1, [r11, #MW_GTPHYS]
        mov     r0, #13
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        bvs     9f
        add     r3, r3, #0x200
        adrl    r0, a9_gtva
        str     r3, [r0]
        mov     r0, #13
        movw    r1, #(EPIT2_PHYS & 0xFFFF)
        movt    r1, #(EPIT2_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        bvs     9f
        adrl    r0, a9_epva
        str     r3, [r0]
        ldr     r1, [r11, #MW_GTPHYS]     @ (b65) the GIC distributor
        add     r1, r1, #0x1000
        mov     r0, #13
        mov     r2, #0x1000
        swi     0x20068
        bvs     9f
        adrl    r0, a9_gicdva
        str     r3, [r0]
        ldr     r1, [r11, #MW_GTPHYS]     @ (b65) the L2C-310
        add     r1, r1, #0x2000
        mov     r0, #13
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0                    @ (none: CacheOp stays L1 only)
        adrl    r0, a9_l2va
        str     r3, [r0]
        mov     r0, #13                   @ (b72) the SRC (i.MX6: &020D8000),
        movw    r1, #0x8000               @ to hold the workers in reset at
        movt    r1, #0x020D               @ a restart
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0
        adrl    r0, a9_srcva
        str     r3, [r0]
        bl      a9_emuinit                @ (b69) the extension's block, and
        bvs     9f                        @ core 0's counter reads
        @ EPIT2: free running from &FFFFFFFF (set-and-forget, reload),
        @ ipg_clk, no interrupt. Left alone if a reload of MWC set it so.
        adrl    r3, a9_epva               @ (b67: the mappings above use r3)
        ldr     r3, [r3]
        ldr     r0, [r3, #0]              @ CR
        movw    r1, #0x000F
        movt    r1, #0x0300
        and     r2, r0, r1                @ EN ENMOD OCIEN RLD, CLKSRC
        movw    r1, #0x000B
        movt    r1, #0x0100               @ EN, ENMOD, RLD, CLKSRC = ipg_clk
        cmp     r2, r1
        ldreq   r2, [r3, #8]
        cmneq   r2, #1                    @ LR = &FFFFFFFF?
        beq     1f
        mov     r0, #0
        str     r0, [r3, #0]              @ stopped
        mvn     r0, #0
        str     r0, [r3, #8]              @ LR
        mov     r0, #1
        str     r0, [r3, #4]              @ SR: compare flag cleared
        movw    r0, #0x000A               @ ENMOD, RLD; prescaler 0; ipg_clk;
        movt    r0, #0x010C               @ counting in WAIT and DOZE modes too
        str     r0, [r3, #0]
        orr     r0, r0, #1                @ EN
        str     r0, [r3, #0]
1:      bl      a9_cntupd                 @ (the block keeps its words over a reload)
        @ (b110) The GPT (HAL timer 0: the centisecond tick, the monotonic
        @ time and the clock) keeps counting in WAIT mode. The HAL leaves
        @ GPT_CR's WAITEN (bit 3) clear and CCM_CLPCR's LPM at its reset
        @ value, WAIT, so whenever every core is in WFI the SoC enters WAIT
        @ and the GPT stops: RISC OS's clock loses the time the machine was
        @ idle (ROOL ticket #526). Linux sets WAITEN for this. Done with
        @ IRQs off, as the HAL's tick handler rewrites GPT_CR too. Kept at
        @ unload (it's a fix). A failed mapping leaves the GPT alone.
        mov     r0, #13
        movw    r1, #0x8000               @ GPT: &02098000
        movt    r1, #0x0209
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13: map in IO
        bvs     4f
        mrs     r4, cpsr
        orr     r0, r4, #0x80             @ IRQs off
        msr     cpsr_c, r0
        add     r1, r11, #MW_EXT
        ldr     r0, [r3, #0]              @ GPT_CR
        str     r0, [r1, #EX_GPTCR]
        orr     r0, r0, #8                @ WAITEN
        str     r0, [r3, #0]
        ldr     r0, [r3, #0]
        str     r0, [r1, #EX_GPTCR+4]
        msr     cpsr_c, r4
4:      mov     r0, #13                   @ (b111) the CCM and CCM_ANALOG, for
        movw    r1, #(CCM_PHYS & 0xFFFF)  @ slice_track (none: slices stay as
        movt    r1, #(CCM_PHYS >> 16)     @ measured here)
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0
        add     r1, r11, #MW_EXT
        str     r3, [r1, #EX_CCMVA]
        mov     r0, #13
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        movvs   r3, #0
        add     r1, r11, #MW_EXT
        str     r3, [r1, #EX_ANAVA]
        bl      l2pf_load                 @ (b115) the L2's data prefetch on
        CLRV
        @ core 0's private timer, briefly, for the private timers' rate
        adrl    r7, a9_gtva
        ldr     r7, [r7]
        add     r7, r7, #0x400
        mov     r0, #0
        str     r0, [r7, #8]              @ off
        mvn     r0, #0
        str     r0, [r7, #0]              @ load &FFFFFFFF
        mov     r0, #1
        str     r0, [r7, #12]
        str     r0, [r7, #8]              @ on, no IRQ, no reload
        @ both rates over 20 cs
        mov     r6, #0x8000000            @ (a bound: interrupts off would
        swi     XOS_ReadMonotonicTime     @ stop the clock)
        mov     r4, r0
2:      subs    r6, r6, #1
        beq     8f
        swi     XOS_ReadMonotonicTime
        cmp     r0, r4
        beq     2b
        mov     r4, r0
        bl      a9_rdcnt
        mov     r5, r0
        ldr     r2, [r7, #4]
        push    {r2}
3:      subs    r6, r6, #1
        beq     7f
        swi     XOS_ReadMonotonicTime
        sub     r0, r0, r4
        cmp     r0, #20
        blo     3b
        bl      a9_rdcnt
        ldr     r3, [r7, #4]              @ private timer: counted down
        pop     {r2}
        sub     r2, r2, r3                @ private timer ticks in 20 cs
        mov     r1, #0
        str     r1, [r7, #8]              @ core 0's private timer off again
        str     r1, [r7, #12]
        mov     r1, #1
        str     r1, [r7, #12]
        sub     r0, r0, r5                @ counter ticks in 20 cs
        bl      a9_rate
        str     r0, [r11, #MW_FREQ]
        mov     r0, r2
        bl      a9_rate
        str     r0, [r11, #MW_PTFREQ]
        ldr     r0, [r11, #MW_FREQ]
        cmp     r0, #0
        beq     8f
        CLRV
        pop     {r0-r7, r12, pc}
7:      pop     {r2}
8:      adrl    r0, e_gtrate
9:      str     r0, [sp]
        SETV
        pop     {r0-r7, r12, pc}


@ (b69, A9) Core 0's half of the counter read: a copy of this block in the
@ RMA, kept for good (MWC$A9Emu names it, and a reload of MWC uses it again),
@ on the undefined instruction vector (OS_ClaimProcessorVector). A user mode
@ MRRC p15, 1, Rt, Rt2, c14 (CNTVCT) is answered with the counter; anything
@ else goes on to the handler before it. It stays after MWC goes (as the
@ Pi's counter access does), so a program that has decided to read the
@ counter doesn't trap then. Its first words are the counter's 64-bit
@ extension (a9_cxblk points here): the seqlock count, top word and last
@ bottom word, kept by a9_cntupd every 2 cs while MWC is loaded and by
@ each read here.
        .balign 4
a9e_start:
        .word   0                         @ +0 seq
        .word   0                         @ +4 top word
        .word   0                         @ +8 last bottom word
        .word   0                         @ +12 EPIT2's logical address
a9e_prev: .word 0                         @ +16 the handler before this one
        .word   0x45435745                @ +20 "EWCE"
        .word   0                         @ +24 reads answered
a9e_h:  push    {r0-r12, lr}
        mrs     r0, spsr                  @ (b70) any mode but UND and FIQ (whose
        and     r1, r0, #0x1F             @ r8-r12 aren't these): the Pi lets
        cmp     r1, #0x1B                 @ privileged code read CNTVCT too, and
        cmpne   r1, #0x11                 @ UnixLib may in a callback
        beq     .Le_no
        movw    r1, #0xFC00
        movt    r1, #0x0600
        tst     r0, r1
        bne     .Le_no
        tst     r0, #0x20
        bne     .Le_t
        ldr     r2, [lr, #-4]             @ ARM: MRRC p15, 1, Rt, Rt2, c14
        movw    r3, #0x0FFF
        movt    r3, #0x0FF0
        and     r3, r2, r3
        movw    r1, #0x0F1E
        movt    r1, #0x0C50
        cmp     r3, r1
        bne     .Le_no
        lsr     r7, r2, #28               @ (b80) its condition: AL, or
        cmp     r7, #0xE                  @ tested against the caller's flags
        beq     .Lec_go                 @ (a conditional MRRC that fails
        cmp     r7, #0xF                  @ may still trap: then it does
        beq     .Le_no                  @ nothing). &F: not this instruction
        mov     r9, #0
        msr     cpsr_f, r0
        adr     r8, .Lec_tab
        add     pc, r8, r7, lsl #3
.Lec_tab:
        moveq   r9, #1
        b       .Lec_chk
        movne   r9, #1
        b       .Lec_chk
        movhs   r9, #1
        b       .Lec_chk
        movlo   r9, #1
        b       .Lec_chk
        movmi   r9, #1
        b       .Lec_chk
        movpl   r9, #1
        b       .Lec_chk
        movvs   r9, #1
        b       .Lec_chk
        movvc   r9, #1
        b       .Lec_chk
        movhi   r9, #1
        b       .Lec_chk
        movls   r9, #1
        b       .Lec_chk
        movge   r9, #1
        b       .Lec_chk
        movlt   r9, #1
        b       .Lec_chk
        movgt   r9, #1
        b       .Lec_chk
        movle   r9, #1
        b       .Lec_chk
.Lec_chk:
        cmp     r9, #0
        ldmfdeq sp!, {r0-r12, pc}^      @ condition failed: on to the next
.Lec_go:
        ubfx    r4, r2, #12, #4
        ubfx    r5, r2, #16, #4
        mov     r6, #0
        b       .Le_go
.Le_t:    ldrh    r2, [lr, #-2]             @ Thumb-2: EC5x xF1E
        ldrh    r3, [lr]
        bic     r1, r2, #0xF
        movw    r7, #0xEC50
        cmp     r1, r7
        bne     .Le_no
        movw    r1, #0x0FFF
        and     r1, r3, r1
        movw    r7, #0x0F1E
        cmp     r1, r7
        bne     .Le_no
        and     r5, r2, #0xF
        ubfx    r4, r3, #12, #4
        mov     r6, #2
.Le_go:   cmp     r4, #13                   @ r0-r12 only, two different ones
        bhs     .Le_no
        cmp     r5, #13
        bhs     .Le_no
        cmp     r4, r5
        beq     .Le_no
        adr     r7, a9e_start
        ldr     r3, [r7, #12]
        ldr     r0, [r3, #16]             @ EPITCNR
        mvn     r0, r0
        ldr     r1, [r7, #4]
        ldr     r2, [r7, #8]
        cmp     r0, r2
        addlo   r1, r1, #1                @ it wrapped since the last look
        ldr     r8, [r7, #0]              @ (a writer, as a9_cntupd: IRQs are
        add     r8, r8, #1                @ off here, so not inside it)
        str     r8, [r7, #0]
        dmb
        str     r1, [r7, #4]
        str     r0, [r7, #8]
        dmb
        add     r8, r8, #1
        str     r8, [r7, #0]
        ldr     r8, [r7, #24]
        add     r8, r8, #1
        str     r8, [r7, #24]
        str     r0, [sp, r4, lsl #2]
        str     r1, [sp, r5, lsl #2]
        ldr     lr, [sp, #52]
        add     lr, lr, r6
        str     lr, [sp, #52]
        ldmfd   sp!, {r0-r12, pc}^
.Le_no: pop     {r0-r12, lr}
        ldr     pc, a9e_prev
        .balign 4
a9e_end:
        .equ    A9E_SIZE, a9e_end - a9e_start
        .equ    A9E_H, a9e_h - a9e_start
        .equ    A9E_ROOM, 512             @ (b70) the block's size: later code fits

@ (b95) The Cortex-A9 errata workarounds Linux sets in the diagnostic
@ register on every core (r2p* parts, as the i.MX6's r2p10): 743622 (bit 6,
@ store buffer data corruption), 751472 (bit 11), 761320 (bit 21, full-line
@ writes from two cores: SCU deadlock), 794072 (bit 4), 845369 (bit 22).
@ The ARMX6's boot loader set only bits 11 and 22, and on core 0 only.
@ Sets them on core 0 now (IRQs off) and returns them in r0 for the workers'
@ stage 1. Not an r2 Cortex-A9: r0 = 0, nothing changed. Keeps r1-r12.
a9_errata:
        push    {r1-r3, lr}
        mov     r0, #0
        mrc     p15, 0, r1, c0, c0, 0     @ MIDR: ARM, Cortex-A9, variant 2
        movw    r2, #0xFFF0
        movt    r2, #0xFFF0
        and     r1, r1, r2
        movw    r2, #0xC090
        movt    r2, #0x4120
        cmp     r1, r2
        bne     9f
        mrs     r3, cpsr
        cpsid   i
        mrc     p15, 0, r1, c15, c0, 1
        str     r1, [r11, #MW_DIAG]
        movw    r0, #0x0850               @ bits 4, 6, 11
        movt    r0, #0x0060               @ bits 21, 22
        orr     r1, r1, r0
        dsb
        mcr     p15, 0, r1, c15, c0, 1
        isb
        mrc     p15, 0, r1, c15, c0, 1
        str     r1, [r11, #MW_DIAG+4]
        adrl    r2, a9_gtva               @ (b99) erratum 764369 (i.MX6
        ldr     r2, [r2]                  @ ERR004325): bit 0 of the SCU's
        cmp     r2, #0                    @ diagnostic register (PERIPHBASE
        beq     8f                        @ +&30), as Linux sets it. The
        sub     r2, r2, #0x200            @ mapping is CBAR's 4 KB page
        ldr     r1, [r2, #0x30]
        str     r1, [r11, #MW_SCUD]
        orr     r1, r1, #1
        dsb
        str     r1, [r2, #0x30]
        dsb
        ldr     r1, [r2, #0x30]
        str     r1, [r11, #MW_SCUD+4]
8:      msr     cpsr_c, r3
9:      pop     {r1-r3, pc}

str_a9e: .asciz "MWC$A9Emu"
        .balign 4

@ (b69) The block above: found again (MWC$A9Emu, its marker) or made and
@ put on the undefined instruction vector. r11 = MW. -> a9_cxblk set.
@ V set, r0 an error, if it can't.
a9_emuinit:
        push    {r0-r6, lr}
        mov     r5, #0                    @ (b70) an older block to take words from
        sub     sp, sp, #16
        adrl    r0, str_a9e
        mov     r1, sp
        mov     r2, #15
        mov     r3, #0
        mov     r4, #3                    @ expanded
        swi     XOS_ReadVarVal
        bvs     2f
        mov     r0, #0
        strb    r0, [sp, r2]
        mov     r0, #16
        mov     r1, sp
        swi     XOS_ReadUnsigned
        bvs     2f
        tst     r2, #3
        bne     2f
        mov     r6, r2
        mov     r5, #0
        ldr     r0, [r6, #20]             @ (the variable is ours, set this boot)
        movw    r1, #0x5745
        movt    r1, #0x4543
        cmp     r0, r1
        bne     2f
        ldr     r0, [r6, #-4]             @ (b70) the heap block's size: room
        sub     r0, r0, #4                @ for this MWC's code? If not, a new
        cmp     r0, #A9E_SIZE             @ block in front of it (the old one
        movlo   r5, r6                    @ stays on the vector behind ours,
        blo     2f                        @ its words copied)
        adrl    r1, a9e_start             @ (b70) found, still on the vector:
        mov     r3, #A9E_H                @ this MWC's code in it (IRQs off:
        mrs     r4, cpsr                  @ the words above it stay)
        cpsid   i
4:      ldr     r0, [r1, r3]
        str     r0, [r6, r3]
        add     r3, r3, #4
        cmp     r3, #A9E_SIZE
        blo     4b
        msr     cpsr_c, r4
        mov     r0, #1
        mov     r1, r6
        add     r2, r6, #A9E_SIZE
        sub     r2, r2, #4
        swi     XOS_SynchroniseCodeAreas
        b       5f
2:      mov     r0, #6                    @ make it
        mov     r3, #A9E_ROOM
        swi     XOS_Module
        bvs     9f
        mov     r6, r2
        adrl    r1, a9e_start
        mov     r3, #0
3:      ldr     r0, [r1, r3]
        str     r0, [r6, r3]
        add     r3, r3, #4
        cmp     r3, #A9E_SIZE
        blo     3b
        adrl    r0, a9_epva
        ldr     r0, [r0]
        str     r0, [r6, #12]
        cmp     r5, #0                    @ (b70) an older block: its extension
        ldrne   r0, [r5, #4]              @ words, so the counter goes on
        strne   r0, [r6, #4]
        ldrne   r0, [r5, #8]
        strne   r0, [r6, #8]
        mov     r0, #1
        mov     r1, r6
        add     r2, r6, #A9E_SIZE
        sub     r2, r2, #4
        swi     XOS_SynchroniseCodeAreas
        mov     r0, #0x101                @ claim: undefined instruction
        add     r1, r6, #A9E_H
        swi     0x20069                   @ XOS_ClaimProcessorVector
        bvs     8f
        str     r1, [r6, #16]             @ the handler before ours
        mov     r0, r6                    @ MWC$A9Emu
        add     r1, sp, #0
        mov     r2, #16
        swi     XOS_ConvertHex8
        adrl    r0, str_a9e
        add     r1, sp, #0
        mov     r2, #8
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
5:      adrl    r0, a9_epva
        ldr     r0, [r0]
        str     r0, [r6, #12]             @ (the same mapping on a reload)
        adrl    r1, a9_cxblk
        str     r6, [r1]
        add     sp, sp, #16
        CLRV
        pop     {r0-r6, pc}
8:      mov     r1, r0
        mov     r0, #7
        mov     r2, r6
        swi     XOS_Module                @ (not on the vector: free it)
        mov     r0, r1
9:      add     sp, sp, #16
        str     r0, [sp]
        SETV
        pop     {r0-r6, pc}

@ r0 ticks in 20 cs -> r0 Hz, to the nearest 100 kHz. Keeps r1-r12.
a9_rate:
        push    {r1, lr}
        add     r0, r0, r0, lsl #2        @ a second
        movw    r1, #(50000 & 0xFFFF)
        movt    r1, #(50000 >> 16)
        add     r0, r0, r1
        add     r1, r1, r1                @ 100 kHz
        DIVU    r0, r0, r1
        mul     r0, r0, r1
        pop     {r1, pc}
        .endif

@ Is there a worker block from an earlier load? r0 = 1 if so (reused), 0 if not.
find_workers:
        push    {r4-r10, lr}
        adrl    r0, str_var
        add     r1, r11, #MW_BUF
        mov     r2, #60
        mov     r3, #0
        mov     r4, #0
        swi     XOS_ReadVarVal
        bvs     8f
        add     r1, r11, #MW_BUF
        mov     r0, #0
        strb    r0, [r1, r2]
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     8f
        mov     r4, r2
        ldr     r0, [r4, #WH_MAGIC]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        bne     7f
        ldr     r0, [r4, #WH_NW]
        ldr     r1, [r11, #MW_NW]
        cmp     r0, r1
        bne     7f
        ldr     r1, [r4, #WH_BUILD]
        cmp     r1, #2                    @ (b126) nothing holds the workers as a
        ldrhs   r1, [r4, #WH_SC]          @ module loads: a count left up is an
        movhs   r0, #0                    @ older MWC's, from a page move that
        strhs   r0, [r1, #SC_HOLD]        @ never ended
        ldr     r0, [r4, #WH_BUILD]
        cmp     r0, #BUILD
        beq     6f
        cmp     r0, #2                    @ build 2 on can move to a new block
        blo     7f
        bl      upgrade
        bvs     9f
        mov     r0, #1
        CLRV
        pop     {r4-r10, pc}
6:
        str     r4, [r11, #MW_WB]
        ldr     r0, [r4, #WH_SC]
        str     r0, [r11, #MW_SC]
        ldr     r0, [r4, #WH_IMG]
        str     r0, [r11, #MW_IMG]
        .ifdef  PLAT_A9
        bl      a9_errata                 @ (b99) core 0's bits and the SCU's
        .endif                            @ on a reload too
        mov     r0, #1
        str     r0, [r11, #MW_REUSED]
        ldr     r1, [r11, #MW_NW]         @ (b107, review) this load's view of
        ldr     r2, [r11, #MW_MONO]       @ OS_ReadMonotonicTime's word, for
        add     r3, r4, #WH_D2            @ the reused workers too
61:     cmp     r1, #0
        beq     62f
        ldr     r0, [r3, r1, lsl #2]
        str     r2, [r0, #D2_MONO]
        sub     r1, r1, #1
        b       61b
62:     dsb
        ldr     r10, [r11, #MW_SC]        @ tidy what an earlier instance left
        ldr     r0, [r10, #SC_HOLD]
        add     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        mov     r0, #0
        bl      wait_idle
        mov     r0, #0
        str     r0, [r10, #SC_HEAD]
        str     r0, [r10, #SC_TAIL]
        str     r0, [r10, #SC_FWDHEAD]
        str     r0, [r10, #SC_FWDTAIL]
        str     r0, [r10, #SC_WAITHEAD]
        str     r0, [r10, #SC_LIVE]
        str     r0, [r10, #SC_PRIOS]      @ (b118)
        str     r0, [r10, #SC_PREB]
        str     r0, [r10, #SC_L1REQ]      @ (b121, review) this load's cleans of
        str     r0, [r10, #SC_L1ACK+4]    @ the L1s are counted from 1 again:
        str     r0, [r10, #SC_L1ACK+8]    @ the last load's answers aren't its
        str     r0, [r10, #SC_L1ACK+12]
        str     r0, [r10, #SC_NODB]       @ *MWCDoorbell off was the last load's
        ldr     r0, [r10, #SC_GEN]        @ and no worker takes a new table for
        add     r0, r0, #1                @ an old one at the same address
        str     r0, [r10, #SC_GEN]
        ldr     r0, [r10, #SC_HOLD]
        sub     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        bl      bump_rel
        mov     r0, #1
        CLRV
        pop     {r4-r10, pc}
7:      adrl    r0, e_old
9:      SETV
        pop     {r4-r10, pc}

8:      mov     r0, #0
        CLRV
        pop     {r4-r10, pc}

@ The cores run an older worker block (r4, build 2 or later) with no threads:
@ make a new block and move them to it. Then free the old one.
upgrade:
        push    {r4-r10, lr}
        mov     r9, r4                    @ old block
        ldr     r10, [r9, #WH_SC]
        str     r10, [r11, #MW_SC]        @ (wait_idle looks at MW_SC)
        ldr     r0, [r10, #SC_HOLD]       @ hold it, and wait for idle cores
        add     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        mov     r0, #0
        bl      wait_idle
        ldr     r1, [r10, #SC_LIVE]
        orr     r0, r0, r1
        cmp     r0, #0
        bne     8f                        @ threads still there: can't move
        bl      build_block               @ MW_WB, MW_SC, MW_IMG = the new one
        bvs     10f
        ldr     r8, [r11, #MW_WB]
        str     r8, [r10, #SC_MOVETO]     @ move, cores
        dsb
        sev
        RDCNT    r4, r5
        mov     r7, #1
1:      add     r1, r8, #WH_D2
        ldr     r1, [r1, r7, lsl #2]
        dmb
        ldr     r0, [r1, #D2_READY]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        beq     2f
        RDCNT    r0, r1
        sub     r0, r0, r4
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1
        blo     1b
        b       5f                        @ (b90) didn't move: undo, or refuse later loads
2:      add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     1b
        mov     r0, #7                    @ every core has moved: free the old block
        ldr     r2, [r9, #WH_RAW]
        swi     XOS_Module
        mov     r0, r8                    @ MWC$Workers = the new block
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertHex8
        adrl    r0, str_var
        add     r1, r11, #MW_BUF
        mov     r2, #8
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
        .ifdef  PLAT_A9
        bl      a9_errata                 @ (b99) core 0's bits and the SCU's
        .endif
        mov     r0, #2
        str     r0, [r11, #MW_REUSED]
        CLRV
        pop     {r4-r10, pc}
8:      ldr     r0, [r10, #SC_HOLD]
        sub     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb                               @ (0.33)
        sev
        adrl    r0, e_old
9:      SETV
        pop     {r4-r10, pc}
10:     ldr     r1, [r10, #SC_HOLD]       @ (b124) no memory for it: the hold off
        sub     r1, r1, #1                @ (it stayed, and the old block's next
        str     r1, [r10, #SC_HOLD]       @ load ran no threads). r0 = the error
        dsb
        sev
        b       9b
@ (b90) Core r7 didn't move within a second. Before b90 the old block
@ kept SC_MOVETO and SC_HOLD set, so a later load reused it with every
@ idle core leaving for the abandoned block: no threads ran. Now: take
@ the move back; if no core had moved (and none has by now), the old
@ block works as before and the new one is freed; if some had, the
@ cores are split, so mark the old block unusable (a later load then
@ says "restart the machine") and leave the new block alone.
5:      mov     r0, #0
        str     r0, [r10, #SC_MOVETO]
        dsb
        mov     r6, #1                    @ any core on the new block now?
        ldr     r5, [r11, #MW_NW]
51:     add     r1, r8, #WH_D2
        ldr     r1, [r1, r6, lsl #2]
        dmb
        ldr     r0, [r1, #D2_READY]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        beq     52f
        add     r6, r6, #1
        cmp     r6, r5
        bls     51b
        ldr     r0, [r10, #SC_HOLD]       @ none: the old block as it was
        sub     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        sev
        mov     r0, #7
        ldr     r2, [r8, #WH_RAW]
        swi     XOS_Module
        b       53f
52:     mov     r0, #0                    @ split: no load may use the old block
        str     r0, [r9, #WH_MAGIC]
        dsb
53:     ldr     r0, [r9, #WH_SC]          @ MW_WB/MW_SC back to the old block
        str     r9, [r11, #MW_WB]
        str     r0, [r11, #MW_SC]
        ldr     r0, [r9, #WH_IMG]
        str     r0, [r11, #MW_IMG]
        adrl    r0, e_start
        SETV
        pop     {r4-r10, pc}

@ Make a new worker block (header, image, scheduler, per-core data, stacks):
@ MW_WB, MW_SC, MW_IMG point at it. Frame: +20 D2 base, +24 stacks, +28 image size
build_block:
        push    {r4-r10, lr}
        sub     sp, sp, #64
        adrl    r0, wk_start
        adrl    r1, wk_end
        sub     r0, r1, r0
        add     r0, r0, #63
        bic     r0, r0, #63
        str     r0, [sp, #28]
        ldr     r7, [r11, #MW_NW]
        mov     r1, #(D2_SIZE + STK_SIZE)
        mul     r3, r7, r1
        add     r3, r3, r0
        add     r3, r3, #(WH_SIZE + SC_SIZE)
        mov     r6, r3                    @ bytes used
        add     r3, r3, #4096
        mov     r0, #6
        swi     XOS_Module
        bvs     99f
        mov     r5, r2                    @ raw block
        add     r10, r2, #4096
        sub     r10, r10, #1
        lsr     r10, r10, #12
        lsl     r10, r10, #12             @ WB
        mov     r0, #0                    @ zero it
        mov     r1, #0
1:      str     r0, [r10, r1]
        add     r1, r1, #4
        cmp     r1, r6
        blo     1b
        movw    r0, #(MAGIC & 0xFFFF)
        movt    r0, #(MAGIC >> 16)
        str     r0, [r10, #WH_MAGIC]
        mov     r0, #BUILD
        str     r0, [r10, #WH_BUILD]
        str     r7, [r10, #WH_NW]
        str     r5, [r10, #WH_RAW]
        add     r4, r10, #WH_SIZE         @ the image
        str     r4, [r10, #WH_IMG]
        adrl    r1, wk_start
        ldr     r2, [sp, #28]
        mov     r3, #0
2:      ldr     r0, [r1, r3]
        str     r0, [r4, r3]
        add     r3, r3, #4
        cmp     r3, r2
        blo     2b
        add     r9, r4, r2                @ SC
        str     r9, [r10, #WH_SC]
        mov     r0, #255                  @ (0.33) the run queue's mask: 256 slots
        str     r0, [r9, #SC_MASK]
        str     r7, [r9, #SC_NWK]         @ (b118)
        str     r10, [r11, #MW_WB]
        str     r9, [r11, #MW_SC]
        str     r4, [r11, #MW_IMG]
        ldr     r0, [r11, #MW_DB]         @ (b75) for sc_push's doorbells
        str     r0, [r9, #SC_DBDEV]
        add     r8, r9, #SC_SIZE          @ D2 base
        str     r8, [sp, #20]
        mov     r0, #D2_SIZE
        mul     r0, r7, r0
        add     r0, r8, r0
        str     r0, [sp, #24]             @ stacks base
        @ per-core data
        mov     r6, #1
3:      sub     r0, r6, #1
        ldr     r8, [sp, #20]
        mov     r1, #D2_SIZE
        mla     r8, r0, r1, r8
        add     r1, r10, #WH_D2
        str     r8, [r1, r6, lsl #2]
        ldr     r2, [sp, #24]
        mov     r1, #STK_SIZE
        mla     r2, r0, r1, r2
        add     r1, r2, #1024
        str     r1, [r8, #D2_STK_FIQ]
        add     r1, r2, #2048
        str     r1, [r8, #D2_STK_IRQ]
        add     r1, r2, #3072
        str     r1, [r8, #D2_STK_UND]
        add     r1, r2, #4096
        str     r1, [r8, #D2_STK_ABT]
        add     r1, r2, #8192
        str     r1, [r8, #D2_STK_SVC]
        ldr     r1, [r11, #MW_OSTTBR]
        str     r1, [r8, #D2_OSTTBR]
        str     r9, [r8, #D2_SCHED]
        str     r6, [r8, #D2_CORE]
        .ifdef  PLAT_A9                   @ (A9: the private timer's ticks a ms,
        ldr     r1, [r11, #MW_PTFREQ]     @ at load)
        mov     r2, #1000
        DIVU    r1, r1, r2
        add     r2, r11, #MW_EXT          @ (b111) or the CPU clock's now, once
        ldr     r2, [r2, #EX_SLICE]       @ slice_track has one
        cmp     r2, #0
        movne   r1, r2
        .else
        ldr     r1, [r11, #MW_TPMS]       @ (b61) freq / 1000, worked out once
        .endif
        str     r1, [r8, #D2_SLICE]
        ldr     r1, [r11, #MW_FREQ]       @ (b61) for MWC_ReadCounter on a worker
        str     r1, [r8, #D2_FREQ]
        ldr     r1, [r11, #MW_MONO]       @ (b107) OS_ReadMonotonicTime on a worker
        str     r1, [r8, #D2_MONO]
        ldr     r1, [r11, #MW_DB]
        str     r1, [r8, #D2_DBELL]
        ldr     r1, [r11, #MW_HALSB]
        str     r1, [r8, #D2_HALSB]
        ldr     r1, [r11, #MW_IRQSRC]
        str     r1, [r8, #D2_IRQSRC]
        ldr     r1, [r11, #MW_IRQCLR]
        str     r1, [r8, #D2_IRQCLR]
        ldr     r1, [r11, #MW_IRQEN]
        str     r1, [r8, #D2_IRQEN]
        movw    r1, #(SWIBASE & 0xFFFF)
        movt    r1, #(SWIBASE >> 16)
        str     r1, [r8, #D2_SWIBASE]
        .ifdef  PLAT_A9                   @ the private timer, PPI 29: the i.MX6
        mov     r1, #157                  @ HAL numbers core n's (n > 0) own
        add     r1, r1, r6, lsl #5        @ interrupts 128 + 32n + ID (probe6:
        .else                             @ the doorbells, SGI 0, are 160/192/224)
        push    {r0, lr}                  @ (b119) the timer (CNTP, non-secure):
        bl      pi_kind
        cmp     r0, #1
        moveq   r1, #222                  @ Pi 4, GIC: PPI 30, 192 + 32*core + 30
        addeq   r1, r1, r6, lsl #5
        movne   r1, #89                   @ Pi 2/3, BCM2836: iDev_QA7_CNTPNSIRQ +
        addne   r1, r1, r6                @ core, (64 + 21) + 4 + core
        pop     {r0, lr}
        .endif
        str     r1, [r8, #D2_TIMERDEV]
        .ifdef  PLAT_A9
        sub     r1, r1, #29               @ (b65) SGI 0 on this core: the
        str     r1, [r8, #D2_DBDEV]       @ doorbell new work rings
        .else
        push    {r0-r3, r12, lr}          @ (b109) this core's doorbell, as
        ldr     r0, [r11, #MW_DB]         @ the HAL numbers it (GetIRQ): a
        mov     r1, r6                    @ hold rings it to stop a thread now
        ldr     r3, [r0, #64]             @ (8-byte aligned stack: 6 words)
        blx     r3
        cmn     r0, #1                    @ (review) none: 0; else without
        moveq   r0, #0                    @ the flag in bit 31, as MW_DEV0
        bicne   r0, r0, #0x80000000
        str     r0, [r8, #D2_DBDEV]
        pop     {r0-r3, r12, lr}
        .endif
        add     r6, r6, #1
        cmp     r6, r7
        bls     3b
        @ make the code visible to every core
        mov     r0, #0
        swi     XOS_SynchroniseCodeAreas
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        add     sp, sp, #64
        CLRV
        pop     {r4-r10, pc}
99:     add     sp, sp, #64
        SETV
        pop     {r4-r10, pc}

@ Start the worker cores on a new worker block. Frame: [sp] l1log, +4 l1phys,
@ +8 bplog, +12 bpphys, +16 entry, +40 error
start_cores:
        push    {r4-r10, lr}
        sub     sp, sp, #64
        bl      build_block
        bvs     90f
        ldr     r10, [r11, #MW_WB]
        @ bootstrap memory
        ldr     r12, [r11, #MW_SWIRAMA]
        orr     r12, r12, #0x20000
        mov     r0, #17408
        mov     r1, #16384
        mov     r2, #0
        swi     XOS_CallASWIR12
        bvs     90f
        str     r0, [sp, #0]
        str     r1, [sp, #4]
        ldr     r12, [r11, #MW_SWIRAMA]
        orr     r12, r12, #0x20000
        mov     r0, #4096
        mov     r1, #4096
        mov     r2, #0
        swi     XOS_CallASWIR12
        bvs     88f
        str     r0, [sp, #8]
        str     r1, [sp, #12]
        ldr     r4, [r11, #MW_IMG]        @ stage 2 entry, and its megabyte
        ldr     r0, [r4, #IMG_ENTRY]
        add     r4, r4, r0
        str     r4, [sp, #16]
        lsr     r5, r4, #20
        add     r0, r4, #512
        cmp     r5, r0, lsr #20
        bne     86f
        ldr     r0, [sp, #8]
        cmp     r5, r0, lsr #20
        beq     86f
        ldr     r0, [sp, #12]
        cmp     r5, r0, lsr #20
        beq     86f
        @ the temporary table
        ldr     r6, [sp, #0]
        mov     r0, #0
        mov     r1, #0
4:      str     r0, [r6, r1]
        add     r1, r1, #4
        cmp     r1, #17408
        blo     4b
        ldr     r0, [sp, #4]
        add     r0, r0, #16384
        orr     r0, r0, #1                @ L1 entry: the one L2 table
        ldr     r1, [sp, #8]
        lsr     r1, r1, #20
        str     r0, [r6, r1, lsl #2]
        ldr     r1, [sp, #12]
        lsr     r1, r1, #20
        str     r0, [r6, r1, lsl #2]
        add     r2, r6, #16384
        ldr     r3, [sp, #12]
        movw    r0, #0x452
        orr     r0, r3, r0                @ the bootstrap page, at both addresses
        ldr     r1, [sp, #8]
        ubfx    r1, r1, #12, #8
        str     r0, [r2, r1, lsl #2]
        ubfx    r1, r3, #12, #8
        str     r0, [r2, r1, lsl #2]
        ldr     r0, [r11, #MW_L1PT]       @ stage 2's megabyte as the OS maps it
        ldr     r0, [r0, r5, lsl #2]
        str     r0, [r6, r5, lsl #2]
        @ stage 1 code and data
        ldr     r6, [sp, #8]
        adrl    r1, s1_start
        adrl    r2, s1_end
        sub     r2, r2, r1
        mov     r3, #0
5:      ldr     r0, [r1, r3]
        str     r0, [r6, r3]
        add     r3, r3, #4
        cmp     r3, r2
        blo     5b
        add     r6, r6, #0x200
        mrc     p15, 0, r0, c3, c0, 0
        str     r0, [r6, #D1_DACR]
        mrc     p15, 0, r0, c10, c2, 0
        str     r0, [r6, #D1_PRRR]
        mrc     p15, 0, r0, c10, c2, 1
        str     r0, [r6, #D1_NMRR]
        ldr     r0, [r11, #MW_IMG]
        ldr     r1, [r0, #IMG_VTAB]
        add     r0, r0, r1
        str     r0, [r6, #D1_VBAR]
        ldr     r0, [sp, #4]
        ldr     r1, [r11, #MW_OSTTBR]
        and     r1, r1, #0x7F
        orr     r0, r0, r1
        str     r0, [r6, #D1_TTTBR]
        mrc     p15, 0, r0, c1, c0, 0
        bic     r0, r0, #0x2000           @ VBAR, not high vectors
        str     r0, [r6, #D1_SCTLR]
        str     r4, [r6, #D1_STAGE2]
        str     r6, [r6, #D1_LOGDATA]
        ldr     r0, [r11, #MW_OSTTBR]
        str     r0, [r6, #D1_OSTTBR2]
        .ifdef  PLAT_A9
        bl      a9_errata                 @ (b95) -> r0 the bits (core 0's done)
        str     r0, [r6, #D1_DIAGSET]
        .endif
        @ start each core
        mov     r7, #1
6:      mov     r0, #0
        str     r0, [r6, #D1_PROG]
        add     r1, r10, #WH_D2
        ldr     r0, [r1, r7, lsl #2]
        str     r0, [r6, #D1_D2]
        dsb
        mov     r0, r7
        ldr     r1, [sp, #12]
        mov     r8, #0
        mov     r9, #58                   @ HAL_SMPStartup
        swi     XOS_Hardware
        bvs     84f
        RDCNT    r4, r5       @ wait up to a second
7:      dmb
        ldr     r0, [r6, #D1_PROG]
        cmp     r0, #6
        bge     8f
        RDCNT    r0, r1
        sub     r0, r0, r4
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1
        blo     7b
        adrl    r0, e_start
        b       84f
8:      dmb                               @ (b118: READY is stored first)
        add     r1, r10, #WH_D2
        ldr     r0, [r1, r7, lsl #2]
        ldr     r0, [r0, #D2_READY]
        movw    r1, #(MAGIC & 0xFFFF)
        movt    r1, #(MAGIC >> 16)
        cmp     r0, r1
        adrlne  r0, e_start
        bne     84f
        .ifdef  PLAT_A9
        ldr     r0, [r6, #D1_DIAGB]       @ (b95) for *MWCInfo
        add     r1, r11, #4032
        add     r1, r1, #MW_DIAG-4032
        str     r0, [r1, r7, lsl #3]
        add     r1, r1, #4
        ldr     r0, [r6, #D1_DIAGA]
        str     r0, [r1, r7, lsl #3]
        .endif
        add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     6b
        bl      free_boot
        @ MWC$Workers: a reload finds the running cores again
        mov     r0, r10
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertHex8
        adrl    r0, str_var
        add     r1, r11, #MW_BUF
        mov     r2, #8
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
        add     sp, sp, #64
        CLRV
        pop     {r4-r10, pc}
84:     b       90f                       @ error after starting some cores
                                          @ (b118) the bootstrap memory stays
                                          @ claimed: a core that comes late
                                          @ still runs in it and on its table
                                          @ (it's PCI RAM: USB's DMA would have
                                          @ had it next)
86:     bl      free_boot
        adrl    r0, e_layout
        b       90f
88:     str     r0, [sp, #40]
        ldr     r12, [r11, #MW_SWIRAMF]
        orr     r12, r12, #0x20000
        ldr     r0, [sp, #0]
        swi     XOS_CallASWIR12
        ldr     r0, [sp, #40]
90:     add     sp, sp, #64
        SETV
        pop     {r4-r10, pc}

@ Free the bootstrap memory (frame of start_cores, one word deeper: lr pushed)
free_boot:
        push    {r0-r3, lr}
        ldr     r12, [r11, #MW_SWIRAMF]
        orr     r12, r12, #0x20000
        ldr     r0, [sp, #20+0]
        swi     XOS_CallASWIR12
        ldr     r12, [r11, #MW_SWIRAMF]
        orr     r12, r12, #0x20000
        ldr     r0, [sp, #20+8]
        swi     XOS_CallASWIR12
        pop     {r0-r3, pc}

filter_on:
        push    {r0-r4, lr}
        ldr     r12, [r11, #MW_SWIFREG]
        cmp     r12, #0
        beq     9f
        ldr     r0, [r11, #MW_FILTER]
        cmp     r0, #0
        bne     9f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, filt
        mov     r2, r11
        mov     r3, #0
        mov     r4, #0
        swi     XOS_CallASWIR12
        movvc   r0, #1
        strvc   r0, [r11, #MW_FILTER]
9:      ldr     r12, [r11, #MW_SWIPREG]   @ and the pre-filter (core 0's time)
        cmp     r12, #0
        beq     8f
        ldr     r0, [r11, #MW_PFILTER]
        cmp     r0, #0
        bne     8f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, pfilt
        mov     r2, r11
        mov     r3, #0
        swi     XOS_CallASWIR12
        movvc   r0, #1
        strvc   r0, [r11, #MW_PFILTER]
8:      pop     {r0-r4, pc}

filter_off:
        push    {r0-r4, lr}
        ldr     r12, [r11, #MW_SWIFDEREG]
        cmp     r12, #0
        beq     9f
        ldr     r0, [r11, #MW_FILTER]
        cmp     r0, #0
        beq     9f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, filt
        mov     r2, r11
        mov     r3, #0
        mov     r4, #0
        swi     XOS_CallASWIR12
        mov     r0, #0
        str     r0, [r11, #MW_FILTER]
9:      ldr     r12, [r11, #MW_SWIPDEREG]
        cmp     r12, #0
        beq     8f
        ldr     r0, [r11, #MW_PFILTER]
        cmp     r0, #0
        beq     8f
        orr     r12, r12, #0x20000
        adrl    r0, str_fname
        adrl    r1, pfilt
        mov     r2, r11
        mov     r3, #0
        swi     XOS_CallASWIR12
        mov     r0, #0
        str     r0, [r11, #MW_PFILTER]
8:      pop     {r0-r4, pc}

@ The Wimp post-filter: called as any task gets control back from Wimp_Poll.
@ If threads of the task now paged in are waiting for core 0, serve them.
filt:   push    {r0-r3, r11, lr}
        mov     r11, r12
        ldr     r0, [r11, #MW_DEFER]      @ (b119) paused: is everyone idle?
        cmp     r0, #0
        blne    idle_rnd
        bl      addcb
        push    {r4-r6}                   @ core 0's time: task r2 runs from now
        add     r4, r11, #MW_C0
        RDCNT    r0, r1
        bl      c0_close
        ldr     r2, [sp, #20]             @ its handle (r2 at entry)
        str     r2, [r4, #C0_CUR]
        mov     r5, #0
        str     r5, [r11, #MW_C0CLOSED]
        str     r2, [r11, #MW_HOLD]       @ (0.13) for *MWCInfo and the sampler
        str     r0, [r11, #MW_HOLDLO]
        str     r1, [r11, #MW_HOLDHI]
        str     r0, [r4, #C0_STLO]
        str     r1, [r4, #C0_STHI]
        bl      c0_find
        ldr     r0, [r3, #12]
        add     r0, r0, #1
        str     r0, [r3, #12]
        pop     {r4-r6}
        pop     {r0-r3, r11, pc}

@ The Wimp pre-filter: a task (r2) calls Wimp_Poll, so its turn ends.
pfilt:  push    {r0-r6, lr}
        add     r4, r12, #MW_C0
        RDCNT    r0, r1
        bl      c0_close
        mov     r2, #0
        str     r2, [r4, #C0_CUR]
        str     r0, [r4, #C0_STLO]
        str     r1, [r4, #C0_STHI]
        str     r2, [r12, #MW_HOLD]       @ (0.13)
        ldr     r0, [r12, #MW_ANYDEAD]    @ (b130) the task paged in is calling
        cmp     r0, #0                    @ Wimp_Poll: if one of its SWIs crashed,
        beq     1f                        @ it got over it (free_dead)
        push    {r11}
        mov     r11, r12
        bl      env_task
        pop     {r11}
        cmp     r0, #0
        movne   r1, #0
        strne   r1, [r0, #TK_DEAD]
1:      pop     {r0-r6, pc}

@ r4 = C0, r0/r1 = the counter now: add the time since C0_ST to whoever
@ had core 0 (a task, or the Wimp). Corrupts r2, r3, r5, r6.
c0_close:
        push    {lr}
        ldr     r5, [r4, #C0_STLO]
        ldr     r6, [r4, #C0_STHI]
        orrs    r2, r5, r6
        beq     9f
        subs    r5, r0, r5
        sbc     r6, r1, r6
        ldr     r2, [r4, #C0_CUR]
        cmp     r2, #0
        addeq   r3, r4, #C0_IDLELO - 4    @ (so +4/+8 are the idle time)
        blne    c0_find
        ldr     r2, [r3, #4]
        adds    r2, r2, r5
        str     r2, [r3, #4]
        ldr     r2, [r3, #8]
        adc     r2, r2, r6
        str     r2, [r3, #8]
9:      pop     {pc}

@ r4 = C0, r2 = task handle -> r3 = its entry (made if new; when the table
@ is full the oldest slot is reused). Keeps everything else.
c0_find:
        push    {r0, r1, lr}
        ldr     r0, [r4, #C0_N]
        add     r3, r4, #C0_E
        mov     r1, #0
1:      cmp     r1, r0
        bhs     2f
        ldr     lr, [r3]
        cmp     lr, r2
        beq     9f
        add     r3, r3, #16
        add     r1, r1, #1
        b       1b
2:      cmp     r0, #C0_MAX
        addlo   r0, r0, #1
        strlo   r0, [r4, #C0_N]
        blo     3f
        ldr     r1, [r4, #C0_NEXT]
        add     r0, r1, #1
        and     r0, r0, #(C0_MAX - 1)
        str     r0, [r4, #C0_NEXT]
        add     r3, r4, #C0_E
        add     r3, r3, r1, lsl #4
3:      str     r2, [r3]
        mov     r0, #0
        str     r0, [r3, #4]
        str     r0, [r3, #8]
        str     r0, [r3, #12]
9:      pop     {r0, r1, pc}

@ A Wimp task (r2) has ended: forget its core-0 time (handles are reused).
@ Keeps every register.
c0_forget:
        push    {r0-r6, lr}
        add     r4, r11, #MW_C0
        ldr     r0, [r4, #C0_CUR]
        eor     r0, r0, r2
        lsls    r0, r0, #16
        bne     1f
        RDCNT    r0, r1       @ it was on core 0: close its turn
        bl      c0_close
        mov     r2, #0
        str     r2, [r4, #C0_CUR]
        str     r0, [r4, #C0_STLO]
        str     r1, [r4, #C0_STHI]
1:      ldr     r2, [sp, #8]
        ldr     r0, [r4, #C0_N]
        add     r3, r4, #C0_E
        mov     r1, #0
2:      cmp     r1, r0
        bhs     9f
        ldr     r5, [r3]
        eor     r5, r5, r2                @ (same slot: the filters may give
        lsls    r5, r5, #16               @ only the low half of the handle)
        addne   r3, r3, #16
        addne   r1, r1, #1
        bne     2b
        sub     r0, r0, #1                @ the last entry fills the gap
        str     r0, [r4, #C0_N]
        add     r5, r4, #C0_E
        add     r5, r5, r0, lsl #4
        ldmia   r5, {r1, r2, r6, lr}
        stmia   r3, {r1, r2, r6, lr}
        ldr     r1, [r4, #C0_NEXT]        @ (keep the reuse pointer in range)
        cmp     r1, r0
        movhs   r1, #0
        str     r1, [r4, #C0_NEXT]
9:      pop     {r0-r6, pc}

@ MWC_ReadCore0 (level 4): r0 buffer, r1 size -> r0 bytes needed (32 + 16
@ per entry). Words: 0 entries, 1 the task on core 0 now (0: the Wimp), 2/3
@ counter now, 4/5 the Wimp's and idle time, 6/7 when the current turn
@ began; from byte 32, per Wimp task: handle, time lo, hi, polls. Times
@ are counter ticks; add now - begun to the current one. Filled only when
@ big enough. Needs the FilterManager (else entries 0).
swi_core0:
        push    {r4-r6, lr}
        add     r4, r11, #MW_C0
        ldr     r5, [r4, #C0_N]
        mov     r6, #32
        add     r6, r6, r5, lsl #4
        cmp     r1, r6
        blo     8f
        str     r5, [r0, #0]
        ldr     r2, [r4, #C0_CUR]
        str     r2, [r0, #4]
        RDCNT    r2, r3
        str     r2, [r0, #8]
        str     r3, [r0, #12]
        ldr     r2, [r4, #C0_IDLELO]
        str     r2, [r0, #16]
        ldr     r2, [r4, #C0_IDLEHI]
        str     r2, [r0, #20]
        ldr     r2, [r4, #C0_STLO]
        str     r2, [r0, #24]
        ldr     r2, [r4, #C0_STHI]
        str     r2, [r0, #28]
        mov     r1, #0
        add     r3, r4, #C0_E
1:      cmp     r1, r5, lsl #4
        bhs     8f
        ldr     r2, [r3, r1]
        add     lr, r0, #32
        str     r2, [lr, r1]
        add     r1, r1, #4
        b       1b
8:      mov     r0, r6
        CLRV
        pop     {r4-r6, pc}

@ =========================================================================
@ Finalisation
mod_final:
        push    {r7-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     9f
        @ (b118) every reason to refuse comes first, before anything is
        @ undone: a refused RMKill or RMLoad used to leave the clock cap off
        @ with the threads still running.
        ldr     r0, [r11, #MW_TASKS]      @ a task still has our exit handler
        cmp     r0, #0
        beq     1f
        ldr     r0, [sp, #12]
        cmp     r0, #0
        adrleq  r0, e_inuse
        beq     8f
        bl      live_tasks                @ (0.11) fatal too (RMKill, RMLoad over
        cmp     r0, #0                    @ us): a live task's exit handler and
        beq     1f                        @ r12 point into this module and its
        adrl    r0, e_inuse               @ record, so it would crash at its exit
        b       8f
1:      ldr     r10, [r11, #MW_SC]        @ what threads are left (of tasks that
        cmp     r10, #0                   @ have gone): stopped, and off the cores
        beq     12f
        mov     r0, #0
        mov     r1, #0
        bl      kill_some
        mov     r0, #0
        bl      wait_idle
        cmp     r0, #0                    @ (b118) a worker still runs one: refuse,
        adrlne  r0, e_stuck               @ fatal or not, rather than free the
        bne     8f                        @ memory it's using
12:     bl      watch_free                @ (b96)
        ldr     r0, [r11, #MW_HDEPTH]     @ (b126) a move that never ended: let
        cmp     r0, #0                    @ go, or the next MWC finds the hold
        blne    lost_release
        .ifdef  PLAT_A9
        adrl    r0, cap_auto              @ (1.06) not yet run: drop it
        mov     r1, r11
        swi     XOS_RemoveCallBack
        bl      cap_final                 @ (b103) clock and Portable back first
        bl      volt_final                @ (b118) and *MWCVoltage's raise
        .endif
        bl      hist_off                  @ (b97)
        ldr     r0, [r11, #MW_TASK]       @ (0.47b) MWC's own task
        cmp     r0, #0
        ble     11f
        movw    r1, #0x4154
        movt    r1, #0x4B53
        swi     0x600DD                   @ XWimp_CloseDown
        mov     r0, #0
        str     r0, [r11, #MW_TASK]
11:     mov     r0, #0                    @ (0.47) MWC$Version etc. go
        bl      mwc_vars
        bl      wd_off                    @ (0.42) core 0's counter access is
                                          @ left on: a program that decided to
                                          @ read it must not trap after we go                    @ (0.25) before the workers' blocks go
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     5f
        bl      free_all
5:      ldr     r0, [r11, #MW_UPCV]       @ (0.19)
        cmp     r0, #0
        beq     52f
        mov     r0, #0x1D
        adrl    r1, upc_h
        mov     r2, r11
        swi     XOS_Release
        mov     r0, #0
        str     r0, [r11, #MW_UPCV]
52:     ldr     r0, [r11, #MW_TICKV]      @ (b73)
        cmp     r0, #0
        beq     54f
        mov     r0, #0x1C
        adrl    r1, tick_h
        mov     r2, r11
        swi     XOS_Release
        mov     r0, #0
        str     r0, [r11, #MW_TICKV]
54:     adrl    r0, smp_tick              @ (0.13) the pc sampler
        mov     r1, r11
        swi     XOS_RemoveTickerEvent
        mov     r2, #8                    @ (0.35) every one there is, whatever
53:     adrl    r0, hub_after             @ DEFER and CBPEND say (two can be
        mov     r1, r11                   @ queued)
        swi     XOS_RemoveTickerEvent
        subs    r2, r2, #1
        bne     53b
        adrl    r0, lost_cb               @ (b126) (one at most)
        mov     r1, r11
        swi     XOS_RemoveCallBack
        mov     r2, #8
51:     adrl    r0, hub_cb
        mov     r1, r11
        swi     XOS_RemoveCallBack
        bvs     6f
        subs    r2, r2, #1
        bne     51b
6:      bl      boost_off                 @ (b78)
        ldr     r0, [r11, #MW_CLAIMED]
        cmp     r0, #0
        beq     7f
        ldr     r0, [r11, #MW_DEV0]
        bic     r0, r0, #0x80000000
        mov     r8, #0
        mov     r9, #2                    @ HAL_IRQDisable
        swi     XOS_Hardware
        ldr     r0, [r11, #MW_DEV0]
        adrl    r1, hub_irq
        mov     r2, r11
        swi     XOS_ReleaseDeviceVector
7:      bl      filter_off
        mov     r0, #5
        ldr     r1, [r11, #MW_LAZY]
        swi     XOS_AMBControl
        add     r3, r11, #MW_EXT          @ (b108) the scratch page
        mov     r0, #0
        str     r0, [r3, #EX_SCR]
        ldr     r2, [r3, #EX_SCRRAW]
        str     r0, [r3, #EX_SCRRAW]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        add     r3, r11, #MW_EXT          @ (b132) the page map
        mov     r0, #0
        ldr     r2, [r3, #EX_BM]
        str     r0, [r3, #EX_BM]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r11
        swi     XOS_Module
        ldr     r12, [sp, #20]
        mov     r0, #0
        str     r0, [r12]
9:      pop     {r7-r12, lr}
        CLRV
        mov     pc, lr
8:      pop     {r7-r12, lr}
        SETV
        mov     pc, lr

@ (0.11) How many of MWC's task records are for tasks still running: a
@ Wimp task TaskManager still knows, or (no Wimp handle) the program paged
@ in now. Keeps r4-r11.
live_tasks:
        push    {r4, r5, lr}
        ldr     r4, [r11, #MW_TASKS]
        mov     r5, #0
1:      cmp     r4, #0
        beq     8f
        ldr     r0, [r4, #TK_WIMP]
        cmp     r0, #0
        beq     2f
        swi     0x62680                   @ XTaskManager_TaskNameFromHandle
        addvc   r5, r5, #1
        b       3f
2:      bl      cur_id
        ldr     r1, [r4, #TK_ID]
        cmp     r0, r1
        beq     21f
        bl      env_task                  @ (b124) &8000 not mapped
        cmp     r0, r4
21:     addeq   r5, r5, #1
3:      ldr     r4, [r4, #TK_NEXT]
        b       1b
8:      mov     r0, r5
        CLRV
        pop     {r4, r5, pc}

@ Free every thread and task record (no thread may be on a core).
free_all:
        push    {r4, lr}
1:      ldr     r4, [r11, #MW_THREADS]
        cmp     r4, #0
        beq     2f
        mov     r0, r4
        bl      reap_left                 @ (b118)
        ldr     r0, [r4, #T_LINK]
        str     r0, [r11, #MW_THREADS]
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
        b       1b
2:      ldr     r4, [r11, #MW_TASKS]
        cmp     r4, #0
        beq     3f
        ldr     r0, [r4, #TK_NEXT]
        str     r0, [r11, #MW_TASKS]
        ldr     r0, [r4, #TK_TTB]         @ (b118) idle workers off its table
        bl      ttb_drop                  @ before it's freed, as free_task
        ldr     r2, [r4, #TK_BLOCK]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
        b       2b
3:      pop     {r4, pc}

@ =========================================================================
@ Shared helpers (core 0)

@ (0.16b) Print " in <module> +&offset" for address r0, or " (no module)".
@ Keeps every register.
pmod:   push    {r0-r7, lr}
        mov     r6, r0
        mov     r1, #0
        mov     r2, #0
1:      mov     r0, #12
        swi     XOS_Module
        bvs     8f
        ldr     r4, [r3, #-4]
        sub     r5, r6, r3
        cmp     r5, r4
        bhs     1b
        PS      " in "
        ldr     r0, [r3, #16]
        add     r0, r3, r0
        swi     XOS_Write0
        PS      " +&"
        mov     r0, r5
        bl      phex
        pop     {r0-r7, pc}
8:      PS      " (no module)"
        CLRV
        pop     {r0-r7, pc}

@ Print the string after the call. Keeps every register.
pinl:   push    {r0-r3}
        mov     r0, lr
        swi     XOS_Write0
        add     r0, r0, #3
        bic     r0, r0, #3
        mov     lr, r0
        pop     {r0-r3}
        bx      lr
phex:   push    {r0-r3, lr}
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertHex8
        swi     XOS_Write0
        pop     {r0-r3, pc}
pdec:   push    {r0-r3, lr}
        add     r1, r11, #MW_BUF
        mov     r2, #16
        swi     XOS_ConvertCardinal4
        swi     XOS_Write0
        pop     {r0-r3, pc}
pnl:    push    {r0-r3, lr}
        swi     XOS_NewLine
        pop     {r0-r3, pc}

@ The task paged in now: the physical page at &8000, or 0. Corrupts r1.
cur_id: ldr     r1, [r11, #MW_L2PT]
        ldr     r0, [r1, #32]
        tst     r0, #3
        moveq   r0, #0
        lsrne   r0, r0, #12
        lslne   r0, r0, #12
        bx      lr

@ (b85) As cur_id, but if &8000 isn't mapped, map it first. With lazy task
@ swapping (on since b84) the OS maps a task's pages only when touched, so
@ after a task switch this entry is usually empty for a C program: b84 took
@ that as "no task" and stopped serving its threads' SWIs while its main
@ thread waited for them in MWC_Core0Wait (Reel locked the desktop). Only
@ for SWIs a program makes and MWC's callbacks, never service calls: there
@ the slot may be being replaced or freed, and a page mapped then outlives
@ it (the first try did that at Service_NewApplication; a Pi crashed).
cur_idt:
        ldr     r1, [r11, #MW_L2PT]
        ldr     r0, [r1, #32]
        tst     r0, #3
        bne     1f
        push    {r1-r3, lr}
        mvn     r0, #0
        swi     XOS_ReadDynamicArea       @ r1 = the slot's size above &8000
        movvs   r1, #0
        cmp     r1, #0
        movne   r0, #0x8000
        ldrbne  r0, [r0]                  @ (a lazy fix-up, as the kernel's own)
        ldr     r0, [r11, #MW_NOMAP]
        add     r0, r0, #1
        str     r0, [r11, #MW_NOMAP]
        pop     {r1-r3, lr}
        ldr     r0, [r1, #32]
        tst     r0, #3
        moveq   r0, #0
        bxeq    lr
1:      lsr     r0, r0, #12
        lsl     r0, r0, #12
        bx      lr

@ r0 = id -> r0 = task record or 0. Corrupts r1.
find_task:
        ldr     r1, [r11, #MW_TASKS]
1:      cmp     r1, #0
        beq     2f
        push    {r2}
        ldr     r2, [r1, #TK_ID]
        cmp     r2, r0
        pop     {r2}
        beq     2f
        ldr     r1, [r1, #TK_NEXT]
        b       1b
2:      mov     r0, r1
        bx      lr

@ r0 = handle -> r0 = TCB or 0. Corrupts r1.
find_tcb:
        ldr     r1, [r11, #MW_THREADS]
1:      cmp     r1, #0
        beq     2f
        cmp     r1, r0
        beq     2f
        ldr     r1, [r1, #T_LINK]
        b       1b
2:      mov     r0, r1
        bx      lr

@ The end of the current application space -> r0.
app_limit:
        push    {r1-r3, lr}
        swi     XOS_GetEnv
        mov     r3, r1
        mvn     r0, #0
        swi     XOS_ReadDynamicArea
        bvs     1f
        add     r0, r0, r1
        cmp     r0, r3
        movhi   r3, r0
1:      mov     r0, r3
        CLRV
        pop     {r1-r3, pc}

@ Wait until no worker core runs a thread of task r0 (0: any thread; -1:
@ a thread of any task with TK_HOLD bit 2).
@ r0 = 0 when they're off, 1 after about 125 ms. Keeps r9-r11.
wait_idle:
        push    {r4-r8, r10, r12, lr}
        mov     r4, r0
        RDCNT    r5, r6       @ CNTVCT
        ldr     r7, [r11, #MW_FREQ]
        lsr     r7, r7, #3
        ldr     r10, [r11, #MW_SC]
        ldr     r12, [r11, #MW_IMG]       @ (0.35) take and drop the scheduler
        cmp     r12, #0                   @ lock: a worker that read the hold as
        beq     1f                        @ clear under it has now published
        mrs     r8, cpsr                  @ SC_CUR (review: hold/park race).
        cpsid   i                         @ (No image yet while moving cores
        WCALL   IMG_LOCK                  @ from an older MWC at load.)
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        cmp     r4, #0                    @ (b109) every worker (a full hold):
        beq     1f                        @ no doorbells, threads stop at their
                                          @ ticks (ringing every core for every
                                          @ move starved unrelated threads)
        mov     r8, #0                    @ (b109) the cores running a thread
        mov     r1, #1                    @ we wait for: their doorbells, so
61:     ldr     r2, [r11, #MW_NW]         @ it stops now, not at its next
        cmp     r1, r2                    @ tick (up to 1 ms)
        bhi     64f
        add     r3, r10, r1, lsl #2
        ldr     r3, [r3, #SC_CUR]
        cmp     r3, #0
        beq     63f
        cmp     r4, #0
        beq     62f
        ldr     r0, [r3, #T_TASK]
        cmn     r4, #1
        bne     65f
        ldr     r0, [r0, #TK_HOLD]
        tst     r0, #4
        bne     62f
        b       63f
65:     cmp     r0, r4
        bne     63f
62:     mov     r0, #1
        orr     r8, r8, r0, lsl r1
63:     add     r1, r1, #1
        b       61b
64:     cmp     r8, #0
        beq     1f
        ldr     r0, [r11, #MW_DB]
        cmp     r0, #0
        beq     1f
        dsb                               @ the hold is out before the ring
        mov     r1, r8
        DBRING
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_DBHOLD]
        add     r0, r0, #1
        str     r0, [r1, #EX_DBHOLD]
1:      dmb
        mov     r1, #1
2:      ldr     r2, [r11, #MW_NW]
        cmp     r1, r2
        bhi     8f
        add     r3, r10, r1, lsl #2
        ldr     r3, [r3, #SC_CUR]
        cmp     r3, #0
        beq     3f
        ldr     r0, [r11, #MW_WB]         @ (0.45) a core that stopped (an
        cmp     r0, #0                    @ exception in MWC) never goes idle:
        addne   r0, r0, #WH_D2            @ don't wait for it (r3 = SC_CUR,
        ldrne   r0, [r0, r1, lsl #2]      @ read once)
        cmpne   r0, #0
        ldrne   r0, [r0, #D2_FAULT]
        cmpne   r0, #0
        bne     3f
        cmp     r4, #0
        beq     5f
        ldr     r3, [r3, #T_TASK]
        cmn     r4, #1                    @ (b107) -1: any task with TK_HOLD
        bne     31f                       @ bit 2 (pages moving)
        ldr     r3, [r3, #TK_HOLD]
        tst     r3, #4
        bne     5f
        b       3f
31:     cmp     r3, r4
        beq     5f
3:      add     r1, r1, #1
        b       2b
5:      RDCNT    r0, r2
        sub     r0, r0, r5
        cmp     r0, r7
        blo     1b
        mov     r0, #1
        pop     {r4-r8, r10, r12, pc}
8:      mov     r0, #0
        pop     {r4-r8, r10, r12, pc}

@ (b124) Wait until no core runs the one thread r0 (a TCB; wait_idle(0)
@ waited for every core to be idle: 125 ms, and an error, whenever another
@ thread was busy). Rings the core that has it. r0 = 0, or 1 after about
@ 125 ms. Keeps r4-r11.
wait_thr:
        push    {r4-r8, r10, r12, lr}
        mov     r4, r0
        RDCNT   r5, r6
        ldr     r7, [r11, #MW_FREQ]
        lsr     r7, r7, #3
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr                  @ (as wait_idle: a worker that chose it
        cpsid   i                         @ under the lock has said so)
        WCALL   IMG_LOCK
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        mov     r0, r4
        bl      ring_thr
1:      mov     r1, #1
2:      ldr     r2, [r11, #MW_NW]
        cmp     r1, r2
        bhi     8f
        add     r3, r10, r1, lsl #2
        ldr     r3, [r3, #SC_CUR]
        cmp     r3, r4
        bne     3f
        ldr     r0, [r11, #MW_WB]         @ (a core that stopped never lets go)
        cmp     r0, #0
        addne   r0, r0, #WH_D2
        ldrne   r0, [r0, r1, lsl #2]
        cmpne   r0, #0
        ldrne   r0, [r0, #D2_FAULT]
        cmpne   r0, #0
        beq     5f
3:      add     r1, r1, #1
        b       2b
5:      RDCNT   r0, r2
        sub     r0, r0, r5
        cmp     r0, r7
        blo     1b
        mov     r0, #1
        pop     {r4-r8, r10, r12, pc}
8:      dmb
        mov     r0, #0
        pop     {r4-r8, r10, r12, pc}

@ (b124) Ring the core that runs thread r0, if one does: it sees that the
@ thread is suspended or killed now, not at its next tick (up to 1 ms).
@ Not with the scheduler's lock held. Keeps r4-r12.
ring_thr:
        push    {r12, lr}
        mov     r1, #0
        ldr     r2, [r11, #MW_SC]
        ldr     r3, [r2, #SC_CUR+4]
        cmp     r3, r0
        orreq   r1, r1, #2
        ldr     r3, [r2, #SC_CUR+8]
        cmp     r3, r0
        orreq   r1, r1, #4
        ldr     r3, [r2, #SC_CUR+12]
        cmp     r3, r0
        orreq   r1, r1, #8
        ldr     r0, [r11, #MW_DB]
        cmp     r1, #0
        cmpne   r0, #0
        beq     9f
        dsb                               @ what it's to see is out first
        DBRING
9:      pop     {r12, pc}

@ Lock held, r10 = SC: stop TCB r0 (it's reaped here unless a core runs it,
@ which reaps it at its next tick or SWI). Keeps r4-r11.
kill_tcb:
        push    {r4-r6, lr}
        mov     r4, r0
        ldr     r1, [r4, #T_FLAGS]
        orr     r1, r1, #1
        str     r1, [r4, #T_FLAGS]
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #0
        beq     1f
        cmp     r1, #2
        beq     2f
        cmp     r1, #6
        beq     3f
        cmp     r1, #8                    @ suspended: on no core, in no list
        beq     9f
        pop     {r4-r6, pc}
1:      mov     r0, r4
        WCALL   IMG_QREM
        b       9f
2:      mov     r0, r4
        WCALL   IMG_UWAIT
        b       9f
3:      mov     r0, r4
        WCALL   IMG_UFWD
9:      mov     r0, r4
        mov     r1, #4
        WCALL   IMG_REAP
        pop     {r4-r6, pc}

@ Kill threads: r1 = one TCB, or (r1 = 0) all of task r0 (r0 = 0: every
@ thread). r0 = how many were live. Keeps r8-r11.
kill_some:
        push    {r4-r10, lr}
        mov     r5, r0
        mov     r6, r1
        mov     r7, #0
        ldr     r10, [r11, #MW_SC]
        mrs     r9, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r4, [r11, #MW_THREADS]
1:      cmp     r4, #0
        beq     8f
        cmp     r6, #0
        beq     2f
        cmp     r4, r6
        bne     7f
        b       3f
2:      cmp     r5, #0
        beq     3f
        ldr     r0, [r4, #T_TASK]
        cmp     r0, r5
        bne     7f
3:      ldr     r0, [r4, #T_STATE]
        cmp     r0, #3
        blo     5f
        cmp     r0, #6
        blo     7f
5:      mov     r0, r4
        bl      kill_tcb
        add     r7, r7, #1
7:      ldr     r4, [r4, #T_LINK]
        b       1b
8:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r9
        sev
        mov     r0, r7
        pop     {r4-r10, pc}

@ (b118) TCB r0 is about to be freed, on no core and in no list. If nothing
@ has reaped it (core 0 was running its SWI, which never came back: state 7),
@ do it now, or SC_LIVE would count it for ever: the clock cap would never
@ come off and one of the thread slots would be lost. Keeps every register.
reap_left:
        push    {r0-r10, r12, lr}
        ldr     r1, [r0, #T_STATE]
        cmp     r1, #3
        blo     1f
        cmp     r1, #5
        bls     9f                        @ finished, killed or faulted: counted
1:      mov     r9, r0
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     9f
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        mov     r0, r9
        mov     r1, #4
        WCALL   IMG_REAP
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
9:      pop     {r0-r10, r12, pc}

@ (b118) MW_SERVING names the thread whose SWI core 0 is running. If that SWI
@ never came back (the program ended inside it: an exception, OS_Exit), the
@ mark is stale: we're no deeper on the SVC stack than serve was (as serve's
@ own check). Forget it then. SVC mode. Keeps every register.
stale_serve:
        push    {r0, r1, lr}
        ldr     r0, [r11, #MW_SERVING]
        cmp     r0, #0
        beq     9f
        ldr     r1, [r11, #MW_INSRV]
        cmp     r1, #0
        beq     1f
        cmp     sp, r1
        blo     9f                        @ inside it: it's being served now
1:      bl      orphans                   @ (b130)
        bl      serve_over
9:      pop     {r0, r1, pc}
@ The serve is over, and what it had marked: a probe, a GPU wait's handler
@ it was in (upc_h). r11 = MW. Corrupts r0 (= 0).
serve_over:
        mov     r0, #0
        str     r0, [r11, #MW_SERVING]
        str     r0, [r11, #MW_INSRV]
        str     r0, [r11, #MW_PRBON]
        str     r0, [r11, #MW_PRBANY]
        str     r0, [r11, #MW_INUPC]
        str     r0, [r11, #MW_NOBLK]
        bx      lr

@ (b124) The task record whose exit handler is in the environment now, that
@ is the task paged in -> r0, or 0. cur_id can't tell when &8000 isn't mapped
@ (lazy task swapping). Keeps r1-r12.
env_task:
        push    {r1-r4, lr}
        mov     r0, #11
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        swi     XOS_ChangeEnvironment     @ read it
        bvs     8f
        adrl    r0, exit_h
        cmp     r1, r0
        bne     8f
        ldr     r0, [r11, #MW_TASKS]
1:      cmp     r0, #0
        beq     9f
        cmp     r0, r2
        beq     9f
        ldr     r0, [r0, #TK_NEXT]
        b       1b
8:      mov     r0, #0
9:      CLRV
        pop     {r1-r4, pc}

@ Free task r0: kill its threads, wait, free them, its table and the record.
@ Not while core 0 is running a SWI for one of its threads.
free_task:
        push    {r4-r6, lr}
        mov     r4, r0
        ldr     r0, [r11, #MW_SERVING]    @ (0.36) ended while one of its SWIs
        cmp     r0, #0                    @ was being served (it never came
        beq     1f                        @ back): that serve is over
        ldr     r0, [r0, #T_TASK]
        cmp     r0, r4
        bleq    serve_over                @ (b118: all of its marks)
1:      mov     r1, #0                    @ (0.45) its faults end its threads
        str     r1, [r4, #TK_FENTRY]      @ from now on: none handed over
        dmb                               @ while it goes
        mov     r0, r4                    @ (0.45) this task's threads only (r0
        bl      kill_some                 @ was 0 here, or another task: every
                                          @ thread of every task was killed)
        mov     r0, r4
        bl      wait_idle
        cmp     r0, #0                    @ (0.45) a core still runs one of its
        bne     8f                        @ threads after 125 ms: keep its TCBs
                                          @ and table (a leak, not a core running
                                          @ freed memory)
        ldr     r0, [r11, #MW_SERVING]
        cmp     r0, #0
        beq     1f
        ldr     r0, [r0, #T_TASK]
        cmp     r0, r4
        beq     8f                        @ core 0 is running one of its SWIs: leave it
1:      bl      task_clean                @ (b108) its pages out of the caches
        add     r5, r11, #MW_THREADS      @ free its threads
2:      ldr     r6, [r5]
        cmp     r6, #0
        beq     4f
        ldr     r0, [r6, #T_TASK]
        cmp     r0, r4
        addne   r5, r6, #T_LINK
        bne     2b
        mov     r0, r6
        bl      reap_left                 @ (b118)
        ldr     r0, [r6, #T_LINK]
        str     r0, [r5]
        mov     r0, #7
        mov     r2, r6
        swi     XOS_Module
        b       2b
4:      ldr     r0, [r11, #MW_HDEPTH]     @ (b109, review) a move under way:
        cmp     r0, #0                    @ its patch list may name this task's
        addne   r1, r11, #MW_EXT          @ table, freed below, so Safe walks
        movne   r0, #PLMAX+1              @ the tables that remain instead
        strne   r0, [r1, #EX_PLN]
        add     r5, r11, #MW_TASKS        @ unlink the record
5:      ldr     r6, [r5]
        cmp     r6, #0
        beq     6f
        cmp     r6, r4
        addne   r5, r6, #TK_NEXT
        bne     5b
        ldr     r0, [r4, #TK_NEXT]
        str     r0, [r5]
        add     r1, r11, #MW_EXT          @ (b132) its pages' bits are left over
        mov     r0, #1
        str     r0, [r1, #EX_BMD]
6:      ldr     r0, [r4, #TK_EXITSET]     @ our exit handler still in place? Put
        cmp     r0, #0                    @ the old one back (only possible while
        beq     65f                       @ the task is paged in: then it's this
        mov     r0, #11                   @ record's. b124: not by cur_id, 0 if
                                          @ &8000 isn't mapped: the handler was
                                          @ left, with its record freed)
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        swi     XOS_ChangeEnvironment
        bvs     65f
        adrl    r0, exit_h
        cmp     r1, r0
        cmpeq   r2, r4
        bne     65f
        mov     r0, #11
        ldr     r1, [r4, #TK_OLDEXIT]
        ldr     r2, [r4, #TK_OLDR12]
        mov     r3, #0
        swi     XOS_ChangeEnvironment
65:     ldr     r0, [r4, #TK_TTB]         @ (0.28) idle workers may still have
        bl      ttb_drop                  @ its table in TTBR0: off it first
        ldr     r2, [r4, #TK_BLOCK]
        cmp     r2, #0
        movne   r0, #7
        swine   XOS_Module
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
8:      pop     {r4-r6, pc}

@ (0.28) Any worker whose TTBR0 is r0 (a task's private table, about to be
@ freed) goes back to the OS's table: it's idle (the task's threads are
@ gone), and its idle loop does that when asked. Wait for it up to 2 ms.
ttb_drop:
        push    {r0-r7, lr}
        mov     r7, r0
        cmp     r7, #0
        beq     9f
        ldr     r4, [r11, #MW_WB]
        cmp     r4, #0
        beq     9f
        mov     r6, #0                    @ asked
        .ifdef  PLAT_A9
        mov     r2, #0
        .endif
        ldr     r5, [r11, #MW_NW]
        mov     r3, #1
1:      cmp     r3, r5
        bhi     2f
        add     r0, r4, #WH_D2
        ldr     r0, [r0, r3, lsl #2]
        ldr     r1, [r0, #D2_CURTTB]
        cmp     r1, r7
        moveq   r1, #1
        streq   r1, [r0, #D2_TTBDROP]
        addeq   r6, r6, #1
        .ifdef  PLAT_A9
        moveq   r1, #1
        orreq   r2, r2, r1, lsl r3
        .endif
        add     r3, r3, #1
        b       1b
2:      cmp     r6, #0
        beq     9f
        ldr     r0, [r11, #MW_TTBDROP]
        add     r0, r0, r6
        str     r0, [r11, #MW_TTBDROP]
        dsb
        sev
        .ifdef  PLAT_A9                   @ (b118) asleep in WFI for up to 10 ms:
        mov     r1, r2                    @ their doorbells
        DBRING
        .endif
        RDCNT    r6, r1
        ldr     r2, [r11, #MW_TP2MS]      @ 2 ms
3:      mov     r3, #1                    @ all done?
4:      cmp     r3, r5
        bhi     9f
        add     r0, r4, #WH_D2
        ldr     r0, [r0, r3, lsl #2]
        ldr     r1, [r0, #D2_CURTTB]      @ (b124: not D2_TTBDROP, which a core
        cmp     r1, r7                    @ that took a thread didn't clear)
        beq     5f
        add     r3, r3, #1
        b       4b
5:      RDCNT    r0, r1
        sub     r0, r0, r6
        cmp     r0, r2
        blo     3b                        @ (b124: MW_ORPHAN was set here, for
                                          @ good; pmv_class sees for itself a
                                          @ worker on a table no task lists)
9:      pop     {r0-r7, pc}

@ Chain onto the current exit handler for task r0 (paged in now), unless
@ MWC's own handler is already the current one. A client's handler switching
@ (UnixLib's around vfork/system) can undo the chain; MWC_Resume and
@ MWC_Refresh redo it. Keeps r4-r11.
chain_exit:
        push    {r4, lr}
        mov     r4, r0
        mov     r0, #11
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        swi     XOS_ChangeEnvironment     @ read it
        bvs     9f
        adrl    r0, exit_h
        cmp     r1, r0
        cmpeq   r2, r4
        beq     9f                        @ already ours
        mov     r0, #11
        adrl    r1, exit_h
        mov     r2, r4
        mov     r3, #0
        swi     XOS_ChangeEnvironment
        strvc   r1, [r4, #TK_OLDEXIT]
        strvc   r2, [r4, #TK_OLDR12]
        movvc   r0, #1
        strvc   r0, [r4, #TK_EXITSET]
        ldrvc   r0, [r11, #MW_RECHAINS]
        addvc   r0, r0, #1
        strvc   r0, [r11, #MW_RECHAINS]
9:      CLRV
        pop     {r4, pc}

@ The exit handler MWC chains onto (user mode, r12 = the task record): stop
@ the task's threads, then go on to the handler it replaced.
exit_h: ldr     r4, [r12, #TK_OLDEXIT]
        ldr     r5, [r12, #TK_OLDR12]
        swi     (SWIBASE + 0x20000 + 11)  @ XMWC_TaskExit (puts the old handler back)
        mov     r12, r5
        mov     pc, r4

@ SC_REL++: a hold was released (idle cores look at the queue again). Corrupts r0, r1.
bump_rel:
        push    {r2, r3, r8, r10, r12, lr}
        ldr     r10, [r11, #MW_SC]
        dmb                               @ (0.35) the hold's clearing first,
        mrs     r8, cpsr                  @ and the count under the lock: pop
        cpsid   i                         @ bumps it too (review)
        ldr     r12, [r11, #MW_IMG]
        cmp     r12, #0
        beq     1f
        WCALL   IMG_LOCK
        ldr     r1, [r10, #SC_REL]
        add     r1, r1, #1
        str     r1, [r10, #SC_REL]
        WCALL   IMG_UNLOCK
        b       2f
1:      ldr     r1, [r10, #SC_REL]
        add     r1, r1, #1
        str     r1, [r10, #SC_REL]
2:      msr     cpsr_c, r8
        dsb
        sev
        pop     {r2, r3, r8, r10, r12, pc}

@ SC_GEN++ and invalidate every core's TLB (private tables changed).
bump_gen:
        ldr     r0, [r11, #MW_SC]
        ldr     r1, [r0, #SC_GEN]
        add     r1, r1, #1
        str     r1, [r0, #SC_GEN]
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        dsb
        isb
        bx      lr

@ Where L2 table i goes in a private table block whose L1 is at r1 -> r0.
@ Page 0: L1 (2K) and tables 0, 1; later pages hold four each.
l2loc:  cmp     r0, #2
        addlo   r0, r1, r0, lsl #10
        addlo   r0, r0, #2048
        bxlo    lr
        sub     r0, r0, #2
        push    {r2}
        and     r2, r0, #3
        lsr     r0, r0, #2
        add     r0, r0, #1
        add     r0, r1, r0, lsl #12
        add     r0, r0, r2, lsl #10
        pop     {r2}
        bx      lr

@ Physical address of logical r0 (a mapped RMA address) -> r0. Corrupts r1, r2.
l2phys: ldr     r1, [r11, #MW_L2PT]
        lsr     r2, r0, #12
        ldr     r1, [r1, r2, lsl #2]
        lsr     r1, r1, #12
        lsl     r1, r1, #12
        ubfx    r0, r0, #0, #12
        orr     r0, r0, r1
        bx      lr

@ (b122) EQ if the slot paged in belongs to a task with a table, and has only
@ grown since (or not changed further, since a table that waits already): the table is still right for the pages it has. The kernel may
@ be in the middle of growing it (Service_MemoryMoved comes from inside that),
@ its lists half done, so the new table waits: a thread that touches a new
@ page asks for it (tfchk), and serve_body looks again. Corrupts r0-r3.
grown_only:
        push    {r4, lr}
        bl      cur_id
        cmp     r0, #0
        beq     1f
        bl      find_task
        cmp     r0, #0
        beq     1f
        mov     r4, r0
        bl      app_limit
        ldr     r1, [r4, #TK_PART]        @ (review: not TK_LIMIT, 0 if pages
        cmp     r0, r1                    @ were left out: a second shrink
        blo     3f                        @ would look like growth)
        bhi     2f
        ldr     r1, [r4, #TK_LIMIT]       @ no further change, pages left out:
        cmp     r1, #0                    @ one shrink brings this call many
        bne     1f                        @ times, so that waits as well
2:      ldr     r0, [r4, #TK_STALE]       @ (b132) 2: the table is right for the
        cmp     r0, #1                    @ pages it has, so pmv_class searches
        movne   r0, #2                    @ it as usual for a page move. (It held
        str     r0, [r4, #TK_STALE]       @ every worker: 1 ms a page on a Pi 4,
                                          @ 22 s for 64 MB of GPU memory, Strada.)
                                          @ A change not checked before stays 1
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_LATER]
        add     r0, r0, #1
        str     r0, [r1, #EX_LATER]
        cmp     r0, r0
        pop     {r4, pc}
3:      mov     r0, #1                    @ (b132) it has given pages up that the
        str     r0, [r4, #TK_STALE]       @ table maps: unchecked till it's looked
                                          @ at (at once, unless a table is being made)
1:      movs    r0, #1                    @ NE
        pop     {r4, pc}

@ (b122) Can the pages of the slot paged in be read from the kernel's lists?
@ The page at &8000 (mapped in by touching it) gives its page number, so its
@ CAM entry, and that the slot's pool (a DANode) and its list. Everything must
@ agree, or EX_LZP is 0 and capture touches the pages. Keeps every register.
lazy_set:
        push    {r0-r7, r12, lr}
        add     r7, r11, #MW_EXT
        mov     r0, #0
        str     r0, [r7, #EX_LZP]
        str     r0, [r7, #EX_LZPT]
        mov     lr, #1                    @ (which check, for *MWCInfo)
        ldr     r3, [r7, #EX_PRT]
        ldr     r4, [r7, #EX_CAMP]
        ldr     r5, [r7, #EX_CAMMAX]
        cmp     r3, #0
        cmpne   r4, #0
        cmpne   r5, #0
        beq     9f
        mvn     r0, #0
        swi     XOS_ReadDynamicArea       @ r0 = &8000, r1 = size
        mov     lr, #2
        bvs     9f
        cmp     r0, #0x8000
        bne     9f
        lsrs    r6, r1, #12               @ pages in it
        beq     9f
        ldr     r1, [r7, #EX_LZSV]        @ (review: not in a service call)
        cmp     r1, #0
        ldrbeq  r1, [r0]
        dsb
        mov     lr, #3
        ldr     r1, [r11, #MW_L2PT]
        ldr     r1, [r1, #32]             @ the entry for &8000: a 4K page
        tst     r1, #2
        beq     9f
        ubfx    r0, r1, #0, #12
        str     r0, [r7, #EX_LZT]
        lsr     r1, r1, #12
        mov     lr, #4
        mov     r2, #0                    @ its page number, from the RAM table
1:      ldmia   r3!, {r0, r12}            @ (address / 4096, size + flags)
        lsrs    r12, r12, #12
        beq     9f
        sub     r0, r1, r0
        cmp     r0, r12
        addhs   r2, r2, r12
        bhs     1b
        add     r2, r2, r0
        ldr     r5, [r5]
        cmp     r2, r5
        bhi     9f
        ldr     r4, [r4]
        add     r4, r4, r2, lsl #4
        mov     lr, #5
        ldmia   r4, {r0, r1, r3, r4}      @ logical address, flags, pool, index
        cmp     r0, #0x8000
        cmpeq   r4, #0
        bne     9f
        mov     lr, #6
        cmp     r3, #0
        beq     9f
        ldr     r0, [r3, #12]             @ DANode_Flags: a PMP
        tst     r0, #0x100000
        beq     9f
        mov     lr, #7
        ldr     r0, [r3, #48]             @ DANode_PMP
        cmp     r0, #0
        beq     9f
        ldr     r1, [r0]
        cmp     r1, r2
        bne     9f
        str     r0, [r7, #EX_LZL]
        ldr     r1, [r3, #52]             @ DANode_PMPSize (each page is checked)
        cmp     r1, r6
        movhi   r1, r6
        str     r1, [r7, #EX_LZN]
        bhs     7f
        mov     r1, #1                    @ (review) shorter than the slot: it's
        str     r1, [r7, #EX_LZPT]        @ being shrunk, its size not yet set.
        mov     r1, #8                    @ The pages past the list have gone, so
        str     r1, [r7, #EX_LZW]         @ touching them is a real abort (1.21
        ldr     r1, [r7, #EX_LZWN]        @ ended the program so on a Pi 4): left
        add     r1, r1, #1                @ out, and looked at again
        str     r1, [r7, #EX_LZWN]
7:
        str     r3, [r7, #EX_LZP]
        b       8f
9:      str     lr, [r7, #EX_LZW]
        ldr     r0, [r7, #EX_LZWN]
        add     r0, r0, #1
        str     r0, [r7, #EX_LZWN]
8:      CLRV
        pop     {r0-r7, r12, pc}

@ (b122) The entry for a page of the slot that isn't mapped in: megabyte r6,
@ offset r2 in its table -> r0 (0: nothing there). If the CAM doesn't agree
@ with the list, the page is touched. Keeps r1-r11.
lazy_pte:
        push    {r1-r8, lr}
        add     r7, r11, #MW_EXT
        ldr     r4, [r7, #EX_LZP]
        cmp     r4, #0
        beq     8f
        lsl     r5, r6, #8
        add     r5, r5, r2, lsr #2
        subs    r5, r5, #8                @ its place in the slot
        blo     8f
        ldr     r1, [r7, #EX_LZN]
        cmp     r5, r1
        bhs     8f
        ldr     r1, [r7, #EX_LZL]
        ldr     r2, [r1, r5, lsl #2]      @ its page number
        cmn     r2, #1
        beq     8f                        @ (a hole)
        ldr     r1, [r7, #EX_CAMMAX]
        ldr     r1, [r1]
        cmp     r2, r1
        bhi     5f
        ldr     r1, [r7, #EX_CAMP]
        ldr     r1, [r1]
        add     r1, r1, r2, lsl #4
        ldr     r3, [r1, #8]              @ CAM_PMP
        cmp     r3, r4
        bne     5f
        ldr     r3, [r1, #12]             @ CAM_PMPIndex
        cmp     r3, r5
        bne     5f
        ldr     r3, [r7, #EX_PRT]
1:      ldmia   r3!, {r0, r8}
        lsrs    r8, r8, #12
        beq     5f
        cmp     r2, r8
        subhs   r2, r2, r8
        bhs     1b
        add     r0, r0, r2
        lsrs    r1, r0, #20               @ (above 4 GB: not in these tables)
        bne     5f
        ldr     r1, [r7, #EX_LZT]
        orr     r0, r1, r0, lsl #12
        ldr     r1, [r7, #EX_LZC]
        add     r1, r1, #1
        str     r1, [r7, #EX_LZC]
        .ifdef  LZCHECK                   @ (a checking build) touch it all the
        mov     r3, r0                    @ same, use the kernel's entry, and
        add     r5, r5, #8                @ count those that differ
        lsl     r0, r5, #12
        ldrb    r0, [r0]
        dsb
        ldr     r1, [r11, #MW_L2PT]
        ldr     r0, [r1, r5, lsl #2]
        cmp     r0, r3
        beq     3f
        ldr     r1, [r7, #EX_LZB0]
        add     r1, r1, #1
        str     r1, [r7, #EX_LZB0]
        str     r3, [r7, #EX_LZB1]
        str     r0, [r7, #EX_LZB2]
3:
        .endif
        pop     {r1-r8, pc}
5:      ldr     r1, [r7, #EX_LZSV]        @ in a service call the kernel may be
        cmp     r1, #0                    @ half way through a change: leave it
        movne   r1, #1                    @ out, and say so (refresh: the next
        strne   r1, [r7, #EX_LZPT]        @ check makes the table again)
        bne     8f
        ldr     r1, [r7, #EX_LZF]
        add     r1, r1, #1
        str     r1, [r7, #EX_LZF]
        add     r5, r5, #8
        lsl     r0, r5, #12
        ldrb    r0, [r0]
        dsb
        ldr     r1, [r11, #MW_L2PT]
        ldr     r0, [r1, r5, lsl #2]
        pop     {r1-r8, pc}
8:      mov     r0, #0
        pop     {r1-r8, pc}

@ Capture the current application space into a new private table:
@ r0 = block, r1 = L1 (logical), r2 = megabytes, r3 = TTBR0 value, r4 = limit.
capture:
        push    {r5-r10, lr}
        bl      pmv_whole                 @ (b107)
        ldr     r5, [r11, #MW_CAPTURES]
        add     r5, r5, #1
        str     r5, [r11, #MW_CAPTURES]
        bl      app_limit
        mov     r4, r0
        movw    r5, #0xFFFF
        movt    r5, #0xF
        add     r5, r4, r5
        lsr     r5, r5, #20               @ megabytes
        cmp     r5, #512
        adrlhi  r0, e_bigapp
        bhi     9f
        cmp     r5, #1
        movlo   r5, #1
        subs    r6, r5, #2
        movmi   r6, #0
        add     r6, r6, #3
        lsr     r6, r6, #2
        add     r6, r6, #1                @ pages
        lsl     r3, r6, #12
        add     r3, r3, #4096
        mov     r0, #6
        swi     XOS_Module
        bvs     9f
        mov     r7, r2                    @ block
        add     r8, r2, #4096
        sub     r8, r8, #1
        lsr     r8, r8, #12
        lsl     r8, r8, #12               @ L1
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r8, r1]
        add     r1, r1, #4
        cmp     r1, #2048
        blo     1b
        @ (b85) lazy task swapping: a page not used since the task was paged
        @ in has no entry. b85 mapped the whole slot in by touching each one,
        @ as the kernel's AMB_MakeFullyHonest does. (b122, from Strada) But
        @ then the kernel has them all to map out at the task's next
        @ Wimp_Poll, cleaning the caches a page at a time: 36 ms a megabyte
        @ on the i.MX6 with busy workers, each time the slot grew. So those
        @ pages come from the kernel's own list now (lazy_pte), each checked
        @ in the CAM; the slot is touched only if that can't be done.
        bl      lazy_set
        add     r0, r11, #MW_EXT
        ldr     r1, [r0, #EX_LZP]
        cmp     r1, #0
        bne     6f
        ldr     r1, [r0, #EX_LZSV]        @ (review) nor touched in a service
        cmp     r1, #0                    @ call: left out, and the table made
        movne   r1, #1                    @ again at the next check, as lazy_pte
        strne   r1, [r0, #EX_LZPT]
        bne     6f
        push    {r0-r3}
        mvn     r0, #0
        swi     XOS_ReadDynamicArea       @ r0 = &8000, r1 = size
        movvs   r1, #0
        add     r2, r11, #MW_EXT
        ldr     r3, [r2, #EX_LZF]
        add     r3, r3, r1, lsr #12
        str     r3, [r2, #EX_LZF]
        add     r1, r0, r1
5:      cmp     r0, r1
        ldrblo  r2, [r0]
        addlo   r0, r0, #4096
        blo     5b
        pop     {r0-r3}
6:
        ldr     r9, [r11, #MW_L1PT]
        mov     r6, #0
2:      ldr     r10, [r9, r6, lsl #2]     @ the OS's L1 entry for this megabyte
        and     r0, r10, #3
        cmp     r0, #1
        strne   r10, [r8, r6, lsl #2]     @ not a page table: as it is
        bne     4f
        mov     r0, r6
        mov     r1, r8
        bl      l2loc
        mov     r3, r0
        ldr     r1, [r11, #MW_L2PT]
        add     r1, r1, r6, lsl #10
        mov     r2, #0
3:      ldr     r0, [r1, r2]
        tst     r0, #3
        bleq    lazy_pte                  @ (b122)
        str     r0, [r3, r2]
        add     r2, r2, #4
        cmp     r2, #1024
        blo     3b
        mov     r0, r3
        bl      l2phys
        ubfx    r1, r10, #0, #10
        orr     r0, r0, r1
        str     r0, [r8, r6, lsl #2]
4:      add     r6, r6, #1
        cmp     r6, r5
        blo     2b
        dsb
        mov     r0, r8
        bl      l2phys
        ldr     r1, [r11, #MW_OSTTBR]
        and     r1, r1, #0x7F
        orr     r3, r0, r1
        mov     r0, r7
        mov     r1, r8
        mov     r2, r5
        CLRV
        pop     {r5-r10, pc}
9:      SETV
        pop     {r5-r10, pc}

@ Give task r0 a fresh private table of the current application space; its
@ threads are held off the cores while the table is swapped.
refresh:
        push    {r4-r10, lr}
        mov     r9, r0
        ldr     r0, [r9, #TK_HOLD]        @ (b126) kept after a page move that
        tst     r0, #8                    @ never ended: only from its own slot
        beq     3f                        @ (its page at &8000 may be another
        bl      kept_here                 @ task's now)
        beq     3f
        adrl    r0, e_kept
        SETV
        pop     {r4-r10, pc}
3:
        mov     r0, #1
        str     r0, [r11, #MW_INREF]
        bl      capture
        bvs     9f
        mov     r5, r0
        mov     r6, r1
        mov     r7, r2
        mov     r8, r3
        mov     r10, r4
        ldr     r1, [r9, #TK_HOLD]
        orr     r1, r1, #2
        str     r1, [r9, #TK_HOLD]
        dsb
        mov     r0, r9
        bl      wait_idle
        mov     r4, r0                    @ (0.47) 1: a worker still on it
        cmp     r4, #0
        ldrne   r0, [r11, #MW_WITO]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_WITO]
                                          @ (b124: no MW_ORPHAN, as ttb_drop)
        ldr     r1, [r11, #MW_THREADS]
1:      cmp     r1, #0
        beq     2f
        ldr     r2, [r1, #T_TASK]
        cmp     r2, r9
        streq   r8, [r1, #T_TTB]
        moveq   r2, #0                    @ (b122) a fault where one was put
        streq   r2, [r1, #T_RTRY]         @ right before may be put right again
        ldr     r1, [r1, #T_LINK]
        b       1b
2:      ldr     r0, [r9, #TK_TTB]         @ (0.35) idle workers off the old
        bl      ttb_drop                  @ table before it's freed (review)
        cmp     r4, #0                    @ (b124) pages the slot has lost: out of
        moveq   r0, r9                    @ the caches, as task_clean does for a
        moveq   r1, r6                    @ task's last ones
        moveq   r2, r7
        bleq    lost_clean
        mov     r0, r6                    @ (b132) its pages in the page map
        mov     r1, r7                    @ before the table is anyone's (no SWI
        bl      bm_add                    @ from here till then)
        ldr     r2, [r9, #TK_BLOCK]
        cmp     r2, #0                    @ and the old one's may be left over
        addne   r0, r11, #MW_EXT
        movne   r1, #1
        strne   r1, [r0, #EX_BMD]
        str     r5, [r9, #TK_BLOCK]
        str     r6, [r9, #TK_L1]
        str     r7, [r9, #TK_NMB]
        str     r8, [r9, #TK_TTB]
        add     r0, r11, #MW_EXT          @ (b122) pages left out: not the
        ldr     r0, [r0, #EX_LZPT]        @ slot's table yet, whatever its end
        cmp     r0, #0
        str     r10, [r9, #TK_PART]
        movne   r10, #0
        str     r10, [r9, #TK_LIMIT]
        mov     r0, #0                    @ (b132, review) right for the slot now
        str     r0, [r9, #TK_STALE]       @ (capture's own claim of RMA marks it)
        cmp     r4, #0                    @ (0.47) a worker may still walk the
        movne   r2, #0                    @ old table: keep it (a small leak,
        cmp     r2, #0                    @ counted) rather than free it
        movne   r0, #7
        swine   XOS_Module
        bl      bump_gen
        ldr     r1, [r9, #TK_HOLD]
        tst     r1, #8                    @ (b126) kept after a page move that
        addne   r2, r11, #MW_EXT          @ never ended: this table is right
        ldrne   r0, [r2, #EX_LOSTR]
        addne   r0, r0, #1
        strne   r0, [r2, #EX_LOSTR]
        bic     r1, r1, #10
        str     r1, [r9, #TK_HOLD]
        bl      bump_rel
        mov     r0, #0
        str     r0, [r11, #MW_INREF]
        CLRV
        pop     {r4-r10, pc}
9:      mov     r1, #0
        str     r1, [r11, #MW_INREF]
        ldr     r1, [r9, #TK_BLOCK]       @ (b107) an old table stays: it may
        cmp     r1, #0                    @ not match the slot now, so
        movne   r1, #1                    @ pmv_class holds every worker till
        strne   r1, [r9, #TK_STALE]       @ one is made (b124: at the next
        movne   r1, #0                    @ check. MW_ORPHAN was for good)
        strne   r1, [r9, #TK_LIMIT]
        SETV
        pop     {r4-r10, pc}

@ (b124) Task r0 gets a new table (r1 = its L1, r2 = megabytes) and no core
@ is on the old one, which goes next: clean every page the old one maps and
@ the new one doesn't, at the same place. (The kernel cleans a page it takes
@ from a slot only if core 0 has it mapped in; a worker's lines of it could be
@ written over its next owner's data.) The entries they share are cleared in
@ the old table, and task_clean does the rest. Keeps r4-r12.
lost_clean:
        push    {r4-r10, lr}
        mov     r9, r0
        mov     r8, r1
        mov     r7, r2
        ldr     r0, [r9, #TK_L1]
        cmp     r0, #0
        beq     9f
        mov     r10, #0                   @ pages lost
        mov     r5, #0                    @ megabyte
1:      ldr     r0, [r9, #TK_NMB]
        cmp     r5, r0
        bhs     6f
        ldr     r1, [r9, #TK_L1]
        ldr     r0, [r1, r5, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     5f
        mov     r0, r5
        bl      l2loc
        mov     r6, r0                    @ the old one's table
        mov     r4, #0                    @ the new one's, if it has one
        cmp     r5, r7
        bhs     2f
        ldr     r0, [r8, r5, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     2f
        mov     r0, r5
        mov     r1, r8
        bl      l2loc
        mov     r4, r0
2:      mov     r3, #0
3:      ldr     r0, [r6, r3, lsl #2]
        tst     r0, #2
        beq     4f
        cmp     r4, #0
        moveq   r1, #0
        ldrne   r1, [r4, r3, lsl #2]
        tst     r1, #2
        addeq   r10, r10, #1
        beq     4f
        eor     r1, r1, r0
        lsrs    r1, r1, #12
        streq   r1, [r6, r3, lsl #2]      @ the same page: not lost
        addne   r10, r10, #1
4:      add     r3, r3, #1
        cmp     r3, #256
        blo     3b
5:      add     r5, r5, #1
        b       1b
6:      cmp     r10, #0
        movne   r4, r9
        blne    task_clean                @ (keeps every register)
9:      pop     {r4-r10, pc}

@ If the task paged in now has threads and its slot has changed, refresh it.
refresh_if_changed:
        push    {r4, lr}
        ldr     r0, [r11, #MW_INREF]
        cmp     r0, #0
        bne     9f
        bl      cur_id
        cmp     r0, #0
        beq     9f
        bl      find_task
        cmp     r0, #0
        beq     9f
        mov     r4, r0
        ldr     r2, [r4, #TK_STALE]       @ (b132, review) unchecked: a new table
        mov     r0, #0                    @ whatever the size, which may be back
        str     r0, [r4, #TK_STALE]       @ to what it was, with other pages
        cmp     r2, #1
        beq     2f                        @ (b107) else checked now
        add     r1, r11, #MW_EXT          @ (b130) perhaps another program now, and
        ldr     r1, [r1, #EX_LZSV]        @ no larger or smaller: afresh, once
        ldr     r0, [r4, #TK_NEW]         @ (not inside the kernel's own change
        cmp     r0, #1                    @ of the slot)
        cmpeq   r1, #0
        moveq   r0, #2
        streq   r0, [r4, #TK_NEW]
        beq     1f
        bl      app_limit
        ldr     r1, [r4, #TK_LIMIT]
        cmp     r0, r1
        beq     9f
1:      mov     r0, r4
        bl      refresh
        b       9f
2:      add     r1, r11, #MW_EXT          @ (b134, review) inside Service_MemoryMoved
        ldr     r1, [r1, #EX_LZSV]        @ with its size as it was: some other area
        cmp     r1, #0                    @ is changing (the RMA, the heap, *Copy's),
        beq     1b                        @ no place to claim and free memory. It
        bl      app_limit                 @ stays marked, and the next check does it.
        ldr     r1, [r4, #TK_LIMIT]
        cmp     r0, r1
        bne     1b
        mov     r0, #1
        str     r0, [r4, #TK_STALE]
        add     r1, r11, #MW_EXT          @ (its threads may only compute, and ask
        str     r0, [r1, #EX_ASK]         @ for nothing: the ticker asks for them)
9:      CLRV
        pop     {r4, pc}

@ The task paged in now -> r0 = its record (made if new, refreshed if its
@ slot changed), or V set.
get_task:
        push    {r4-r6, lr}
        bl      cur_idt
        cmp     r0, #0
        adrleq  r0, e_noapp
        beq     9f
        mov     r4, r0
        bl      find_task
        cmp     r0, #0
        bne     5f
2:      mov     r0, #6
        mov     r3, #TK_SIZE
        swi     XOS_Module
        bvs     9f
        mov     r5, r2
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r5, r1]
        add     r1, r1, #4
        cmp     r1, #TK_SIZE
        blo     1b
        str     r4, [r5, #TK_ID]
        mov     r0, #5
        swi     XWimp_ReadSysInfo
        movvs   r0, #0
        str     r0, [r5, #TK_WIMP]
        cmp     r0, #0                    @ (b130)
        moveq   r0, #1
        streq   r0, [r5, #TK_PLAIN]
        mov     r0, r5
        bl      refresh
        bvs     8f
        ldr     r0, [r11, #MW_TASKS]
        str     r0, [r5, #TK_NEXT]
        str     r5, [r11, #MW_TASKS]
        mov     r0, r5                    @ chain onto the exit handler, so that a
        bl      chain_exit                @ program ending without MWC_TaskExit
        mov     r0, r5                    @ still stops its threads first
        CLRV
        pop     {r4-r6, pc}
5:      mov     r5, r0
        ldr     r3, [r5, #TK_STALE]       @ (b132, review) 1: a new table whatever
        cmp     r3, #1                    @ the size (TK_LIMIT 0 asks for one)
        moveq   r3, #0
        streq   r3, [r5, #TK_LIMIT]
        mov     r0, #0                    @ (b107) checked now
        str     r0, [r5, #TK_STALE]
        ldr     r1, [r5, #TK_NEW]         @ (b130) an ended program's, whose first
        ldr     r2, [r5, #TK_DEAD]
        mov     r6, r1
        orrs    r1, r1, r2                @ page this one has been given? It could
        bne     7f                        @ be the same size, and then its threads
4:      bl      app_limit                 @ ran with the old one's table
        ldr     r1, [r5, #TK_LIMIT]
        cmp     r0, r1
        beq     6f
3:      mov     r0, r5
        bl      refresh
        bvs     9f
6:      mov     r0, r5
        CLRV
        pop     {r4-r6, pc}
7:      str     r0, [r5, #TK_NEW]         @ (looked at now)
        bl      stale_serve               @ It's this program's own if its exit
        ldr     r0, [r11, #MW_SERVING]    @ handler is MWC's. If not, and it has no
        cmp     r0, #0                    @ thread left alive, a new record: what
        bne     3b                        @ the old program asked for (its fault
        bl      env_task                  @ entry, its forward word) goes with it.
        cmp     r0, r5                    @ Otherwise only a new table.
        moveq   r0, #0                    @ (it got over a SWI that crashed)
        streq   r0, [r5, #TK_DEAD]
        beq     3b
        cmp     r6, #0                    @ (no program has started since: its own)
        beq     3b
        ldr     r0, [r5, #TK_DEAD]        @ known to have ended: its threads too
        cmp     r0, #0
        bne     71f
        ldr     r0, [r5, #TK_THREADS]
        cmp     r0, #0
        bne     3b
71:
        mov     r0, r5
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        mov     r0, r4                    @ (a core didn't let go: still there)
        bl      find_task
        cmp     r0, #0
        beq     2b
        mov     r5, r0
        b       3b
8:      push    {r0}
        mov     r0, #7
        mov     r2, r5
        swi     XOS_Module
        pop     {r0}
9:      SETV
        pop     {r4-r6, pc}

@ Pages moved (Service_PagesSafe): r2 = count, r3 = before, r4 = after
@ (entries: page number, logical address, physical address). Patch every
@ private table, recompute its pointers, and the task identities.
pages_safe:
        push    {r4-r10, lr}
        mov     r8, r2                    @ count
        ldr     r0, [r11, #MW_SAFE]
        add     r0, r0, #1
        str     r0, [r11, #MW_SAFE]
        cmp     r8, #0
        beq     99f
        ldr     r0, [r11, #MW_TASKS]      @ no task has a private table: nothing
        cmp     r0, #0                    @ to patch (0.07: the HEVC block's frame
        beq     99f                       @ claims move pages one at a time)
        @ (0.44) Only pages outside application space, none of them in a
        @ private table's own block: no private entry can hold them (a page
        @ is mapped in one place; private tables copy the slots only), and no
        @ table moved. Skip the scan of every table entry (256 per MB of each
        @ threaded task's slot, per move) and the workers' table reload; the
        @ moved pages' old translations are dropped on every core.
        mov     r0, #0
70:     cmp     r0, r8
        bhs     75f
        add     r1, r0, r0, lsl #1
        add     r1, r3, r1, lsl #2
        ldr     r1, [r1, #4]              @ logical address
        cmn     r1, #1
        beq     79f                       @ not mapped: maybe in a parked slot
        cmp     r1, #0x20000000
        blo     79f                       @ application space
        ldr     r6, [r11, #MW_L1PT]       @ (b87) not really mapped there: the
        lsr     r5, r1, #20               @ kernel's 'Nowhere' (L2PT entry
        ldr     r6, [r6, r5, lsl #2]      @ always 0), which every page not
        and     r5, r6, #3                @ mapped now gets as its address.
        cmp     r5, #0                    @ With lazy task swapping (b84) that
        beq     79f                       @ includes pages of the task paged in
        cmp     r5, #1                    @ not touched since it was: they're
        bne     72f                       @ in private tables, so patch (b84-
        ldr     r6, [r11, #MW_L2PT]       @ 86 skipped them: a worker ran on
        lsr     r5, r1, #12               @ from a page the VPU had been given,
        ldr     r6, [r6, r5, lsl #2]      @ Reel's two thread faults)
        tst     r6, #3
        beq     79f
72:     ldr     r2, [r11, #MW_TASKS]
71:     cmp     r2, #0
        beq     74f
        ldr     r5, [r2, #TK_BLOCK]       @ the private table's RMA block
        cmp     r5, #0
        beq     73f
        cmp     r1, r5
        blo     73f
        ldr     r6, [r5, #-4]             @ (its heap size word)
        add     r6, r5, r6
        cmp     r1, r6
        blo     79f
73:     ldr     r2, [r2, #TK_NEXT]
        b       71b
74:     add     r0, r0, #1
        b       70b
75:     ldr     r0, [r11, #MW_PFAST]
        add     r0, r0, #1
        str     r0, [r11, #MW_PFAST]
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        pop     {r4-r10, pc}
79:
        add     r0, r11, #MW_PSRAW        @ keep the first entries as given
        ldm     r3, {r5-r7}
        stm     r0!, {r5-r7}
        ldm     r4, {r5-r7}
        stm     r0, {r5-r7}
        mov     r9, r3
        mov     r10, r4
        str     r3, [r11, #MW_PSB]        @ (0.47) for pfind without pairs
        str     r4, [r11, #MW_PSA]
        mov     r0, #6                    @ pairs (old, new physical address)
        lsl     r3, r8, #3
        swi     XOS_Module
        bvc     90f
        ldr     r0, [r11, #MW_PSNORMA]    @ (0.47) no RMA: patch anyway,
        add     r0, r0, #1                @ looking each page up (slow, but
        str     r0, [r11, #MW_PSNORMA]    @ the workers never run on stale
        mov     r9, #0                    @ tables)
        b       92f
90:     mov     r7, r2
        mov     r6, #0
91:     add     r0, r6, r6, lsl #1
        ldr     r0, [r9, r0, lsl #2]      @ page number before
        bl      pagephys
        str     r0, [r7, r6, lsl #3]
        add     r0, r6, r6, lsl #1
        ldr     r0, [r10, r0, lsl #2]     @ page number after
        bl      pagephys
        add     r1, r7, r6, lsl #3
        str     r0, [r1, #4]
        add     r6, r6, #1
        cmp     r6, r8
        blo     91b
        mov     r9, r7                    @ r9 = pairs, r8 = count
92:     ldr     r4, [r11, #MW_TASKS]
1:      cmp     r4, #0
        beq     8f
        mov     r5, #0                    @ megabyte
2:      ldr     r0, [r4, #TK_NMB]
        cmp     r5, r0
        bhs     6f
        ldr     r1, [r4, #TK_L1]
        ldr     r0, [r1, r5, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     5f
        mov     r0, r5
        bl      l2loc
        mov     r6, r0                    @ this megabyte's table
        mov     r7, #0
3:      ldr     r0, [r6, r7, lsl #2]
        tst     r0, #3
        beq     4f
        lsr     r1, r0, #12
        lsl     r1, r1, #12
        bl      pfind                     @ (0.47)
        bne     4f
        ubfx    r0, r0, #0, #12
        orr     r0, r0, r3
        bl      bm_moved                  @ (b132)
        str     r0, [r6, r7, lsl #2]
        ldr     r0, [r11, #MW_PATCHED]
        add     r0, r0, #1
        str     r0, [r11, #MW_PATCHED]
4:      add     r7, r7, #1
        cmp     r7, #256
        blo     3b
        mov     r0, r6                    @ its own address may have moved too
        bl      l2phys
        ldr     r1, [r4, #TK_L1]
        ldr     r2, [r1, r5, lsl #2]
        ubfx    r2, r2, #0, #10
        orr     r0, r0, r2
        str     r0, [r1, r5, lsl #2]
5:      add     r5, r5, #1
        b       2b
6:      ldr     r0, [r4, #TK_L1]
        cmp     r0, #0                    @ (b133) its table given back (tk_shed)
        beq     62f
        bl      l2phys
        ldr     r1, [r11, #MW_OSTTBR]
        and     r1, r1, #0x7F
        orr     r0, r0, r1
        str     r0, [r4, #TK_TTB]
        ldr     r1, [r11, #MW_THREADS]
61:     cmp     r1, #0
        beq     62f
        ldr     r2, [r1, #T_TASK]
        cmp     r2, r4
        streq   r0, [r1, #T_TTB]
        ldr     r1, [r1, #T_LINK]
        b       61b
62:     ldr     r1, [r4, #TK_ID]          @ the identity page itself
        bl      pfind
        streq   r3, [r4, #TK_ID]
7:      ldr     r4, [r4, #TK_NEXT]
        b       1b
8:      dsb
        cmp     r9, #0
        movne   r0, #7
        movne   r2, r9
        swine   XOS_Module
99:     bl      bump_gen
        pop     {r4-r10, pc}

@ (b109) Service_PagesSafe: a narrowed move (the outermost) patches just
@ the private-table entries pmv_class found (EX_PL), else pages_safe walks
@ every table. r2 = count, r3 = before, r4 = after. Keeps r4-r12.
pages_safe_n:
        push    {r4, lr}
        ldr     r0, [r11, #MW_HDEPTH]
        cmp     r0, #1
        ldreq   r0, [r11, #MW_HKIND]
        cmpeq   r0, #1
        bne     9f
        bl      pmv_patch
        popeq   {r4, pc}
9:      pop     {r4, lr}
        b       pages_safe

@ (b109) Patch the entries in EX_PL: each must still map its page's old
@ physical address (else NE: pages_safe walks everything). Then the TLBs,
@ broadcast; no bump_gen (no table moved, no thread of another task need
@ stop). A task's identity page (TK_ID) follows its page. EQ done. r2 =
@ count, r3 = before, r4 = after. Keeps r2-r12.
pmv_patch:
        push    {r2-r10, lr}
        add     r10, r11, #MW_EXT
        ldr     r5, [r10, #EX_PLN]
        cmp     r5, #PLMAX
        bhi     8f
        mov     r9, r4                    @ after
        mov     r6, #0
1:      cmp     r6, r5                    @ first, check them all
        bhs     3f
        add     r7, r6, r6, lsl #1
        add     r7, r10, r7, lsl #2
        add     r7, r7, #EX_PL
        ldr     r0, [r7, #4]              @ page index
        cmp     r0, r2
        bhs     8f
        add     r1, r0, r0, lsl #1        @ (review) the after block's address
        add     r8, r9, r1, lsl #2        @ must be its page's (OS_Memory), as
        push    {r2, r3}                  @ pages_safe would look it up
        ldr     r0, [r8]
        bl      pagephys
        pop     {r2, r3}
        ldr     r1, [r8, #8]
        eor     r0, r0, r1
        movs    r0, r0, lsr #12
        bne     8f
        ldr     r0, [r7, #4]
        add     r1, r0, r0, lsl #1
        add     r1, r3, r1, lsl #2
        ldr     r1, [r1, #8]              @ its old physical address
        ldr     r8, [r7]
        ldr     r8, [r8]                  @ the entry now
        eor     r8, r8, r1
        movs    r8, r8, lsr #12
        bne     8f
        add     r6, r6, #1
        b       1b
3:      mov     r6, #0
4:      cmp     r6, r5
        bhs     6f
        add     r7, r6, r6, lsl #1
        add     r7, r10, r7, lsl #2
        add     r7, r7, #EX_PL
        ldr     r0, [r7, #4]
        add     r0, r0, r0, lsl #1
        add     r1, r3, r0, lsl #2
        ldr     r1, [r1, #8]              @ old
        add     r8, r9, r0, lsl #2
        ldr     r8, [r8, #8]              @ new
        lsr     r8, r8, #12
        ldr     r4, [r7]
        ldr     r0, [r4]
        ubfx    r0, r0, #0, #12           @ its attributes as they were
        orr     r0, r0, r8, lsl #12
        bl      bm_moved                  @ (b132; keeps every register)
        str     r0, [r4]
        ldr     r4, [r7, #8]              @ the task's identity page?
        ldr     r0, [r4, #TK_ID]
        lsr     r1, r1, #12
        cmp     r1, r0, lsr #12
        bne     5f
        ubfx    r0, r0, #0, #12
        orr     r0, r0, r8, lsl #12
        str     r0, [r4, #TK_ID]
5:      ldr     r0, [r11, #MW_PATCHED]
        add     r0, r0, #1
        str     r0, [r11, #MW_PATCHED]
        add     r6, r6, #1
        b       4b
6:      mov     r0, #0
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        ldr     r0, [r11, #MW_SAFE]
        add     r0, r0, #1
        str     r0, [r11, #MW_SAFE]
        ldr     r0, [r10, #EX_PFAST]
        add     r0, r0, #1
        str     r0, [r10, #EX_PFAST]
        cmp     r0, r0
        pop     {r2-r10, pc}
8:      cmp     r10, #0                   @ NE (r10 = MW_EXT, not 0)
        pop     {r2-r10, pc}

@ (b108) Service_PagesUnsafe, the threads held: each moving page a worker
@ may have in its data cache is written back and dropped from every
@ cache. The kernel copies a page whose CAM address is 'Nowhere' (with
@ lazy task swapping: a slot page core 0 hasn't touched since the task
@ was paged in, which private tables still map cacheably) through
@ uncacheable mappings, and skips the cache clean ("no need to clean if
@ the page isn't mapped in", ChangeDyn). So a thread's last writes, still
@ in a worker's cache, were lost (the copy is older), or written back
@ later over the page's next owner; and stale lines of a page freed that
@ way were read through its next mapping (MWCTest46). Core 0 maps each
@ such page cacheably at our scratch page, IRQs off, and cleans and
@ invalidates it by address to the point of coherency (every core's L1
@ and, on the Pi, the L2; on the ARMX6 then the L2C-310 by physical
@ address). Pages the kernel maps from 512 MB up are its own (it cleans
@ them, and no private table maps them). r2 = block (page, logical,
@ physical), r3 = entries. Keeps r4-r12.
pmv_clean:
        push    {r4-r10, lr}
        add     r10, r11, #MW_EXT         @ (review) no early out when no task
        mov     r4, #0                    @ is threaded: a gone task's lines
1:      cmp     r4, r3                    @ may still be in a worker's cache
        bhs     99f
        add     r5, r4, r4, lsl #1
        add     r5, r2, r5, lsl #2
        ldr     r6, [r5, #4]              @ logical address
        ldr     r7, [r5, #8]              @ physical address
        bl      pmv_found                 @ (b109) no private table maps it
        bne     71f
        bl      pmv_wants
        bhi     8f                        @ the kernel's own
        mov     r9, r0                    @ 1: at 'Nowhere'
        mov     r0, r7
        bl      pa_clean
        bne     7f
        ldr     r0, [r10, #EX_CLN]
        add     r0, r0, #1
        str     r0, [r10, #EX_CLN]
        cmp     r9, #0
        ldrne   r0, [r10, #EX_CLNOW]
        addne   r0, r0, #1
        strne   r0, [r10, #EX_CLNOW]
        b       8f
7:      ldr     r0, [r10, #EX_CLFAIL]
        add     r0, r0, #1
        str     r0, [r10, #EX_CLFAIL]
        b       8f
71:     ldr     r0, [r10, #EX_CLSKIP]
        add     r0, r0, #1
        str     r0, [r10, #EX_CLSKIP]
8:      add     r4, r4, #1
        b       1b
99:     pop     {r4-r10, pc}

@ (b109) Does a private table map moving page r4 (pmv_class's mask)? EQ
@ yes (or not known: all), NE no. Corrupts r0, r1.
pmv_found:
        cmp     r4, #32
        bhs     1f
        add     r1, r11, #MW_EXT
        ldr     r1, [r1, #EX_FMASK]
        mov     r0, #1
        tst     r1, r0, lsl r4
        beq     2f
1:      cmp     r0, r0
        bx      lr
2:      cmp     r4, #-1                   @ NE
        bx      lr

@ (b108) Service_PagesSafe, before the workers go on: the old pages out of
@ the caches again (a held worker's speculative fetches through its table
@ during the move: clean lines of a page that is now someone else's).
@ r2 = count, r3 = block before (page, logical, physical). Keeps r1-r12.
pmv_reclean:
        push    {r1-r10, lr}
        add     r10, r11, #MW_EXT
        mov     r4, #0
1:      cmp     r4, r2
        bhs     99f
        add     r5, r4, r4, lsl #1
        add     r5, r3, r5, lsl #2
        ldr     r6, [r5, #4]
        ldr     r7, [r5, #8]
        bl      pmv_found                 @ (b109)
        bne     8f
        bl      pmv_wants
        bhi     8f
        mov     r0, r7
        bl      pa_clean
        ldreq   r0, [r10, #EX_CLSAFE]
        addeq   r0, r0, #1
        streq   r0, [r10, #EX_CLSAFE]
8:      add     r4, r4, #1
        b       1b
99:     pop     {r1-r10, pc}

@ (b108) Should moving page r6 (logical) be cleaned? HI: no (the kernel maps
@ it from 512 MB up: its own, cleaned by it, in no private table). Else
@ r0 = 1 at 'Nowhere' (&1000, DuffEntry: not mapped now), 0 below 512 MB.
@ Corrupts r0, r1.
pmv_wants:
        cmp     r6, #0x1000               @ 'Nowhere' (KernelWS)
        cmpne   r6, #-1
        moveq   r0, #1
        beq     2f
        mov     r0, #0
        cmp     r6, #0x20000000
        blo     2f
        ldr     r0, [r11, #MW_L1PT]       @ from 512 MB up: really mapped there?
        lsr     r1, r6, #20
        ldr     r0, [r0, r1, lsl #2]
        and     r1, r0, #3
        cmp     r1, #0
        beq     1f
        cmp     r1, #1
        bne     3f                        @ a section: the kernel's own
        ldr     r0, [r11, #MW_L2PT]
        lsr     r1, r6, #12
        ldr     r0, [r0, r1, lsl #2]
        tst     r0, #3
        bne     3f
1:      mov     r0, #1
2:      cmp     r0, r0                    @ LS (Z set)
        bx      lr
3:      mov     r0, #1
        cmp     r0, #0                    @ HI
        bx      lr

@ (b108) Physical page r0 written back and dropped from every cache: mapped
@ cacheably at our scratch page (IRQs off), DCCIMVAC over it (to the point
@ of coherency, broadcast), then the L2C-310 by physical address on the
@ ARMX6. EQ done, NE not (no scratch page, or not a 4K page entry). Keeps
@ r1-r12.
pa_clean:
        push    {r1-r9, r12, lr}
        mov     r4, #0                    @ (b112) the L2 too
pa_clean_c:
        mov     r7, r0
        add     r9, r11, #MW_EXT
        ldr     r8, [r9, #EX_SCR]
        cmp     r8, #0
        beq     7f
        ldr     r0, [r11, #MW_L1PT]       @ the scratch page's L2 entry
        lsr     r1, r8, #20
        ldr     r0, [r0, r1, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     7f
        ldr     r0, [r11, #MW_L2PT]
        lsr     r1, r8, #12
        add     r5, r0, r1, lsl #2        @ r5 = &entry
        ldr     r6, [r5]
        and     r0, r6, #3
        cmp     r0, #2                    @ a 4K page (bit 1; bit 0 is XN)
        blo     7f
        mrs     r12, cpsr
        cpsid   i                         @ (review: FIQs may stay on)
        lsr     r0, r7, #12
        lsl     r0, r0, #12
        ubfx    r1, r6, #0, #12           @ our page's attributes (normal,
        orr     r0, r0, r1                @ cacheable, shareable: as RAM)
        orr     r0, r0, #1                @ (review) XN
        str     r0, [r5]                  @ (walks are coherent: no clean)
        dsb
        mcr     p15, 0, r8, c8, c7, 1     @ TLBIMVA (this core: it alone
        dsb                               @ uses the address)
        isb
        mov     r0, r8
        add     r1, r8, #4096
4:      mcr     p15, 0, r0, c7, c14, 1    @ DCCIMVAC (to the point of
        add     r0, r0, #32               @ coherency; broadcast, inner
        cmp     r0, r1                    @ shareable)
        blo     4b
        dsb
        str     r6, [r5]                  @ the scratch page back
        dsb
        mcr     p15, 0, r8, c8, c3, 3     @ (review) TLBIMVAAIS: a worker's
        dsb                               @ speculative walk may have cached
        isb                               @ the alias (TTBR1 is shared)
        .ifdef  PLAT_A9
        cmp     r4, #0                    @ (b112) task_clean does the L2 by way
        bne     6f
        adrl    r0, a9_l2va               @ the L2C-310, by physical address
        ldr     r0, [r0]
        cmp     r0, #0
        beq     6f
        ldr     r1, [r0, #0x100]
        tst     r1, #1
        beq     6f
        lsr     r1, r7, #12
        lsl     r1, r1, #12
        add     r2, r1, #4096
5:      str     r1, [r0, #0x7F0]          @ clean and invalidate line by PA
        add     r1, r1, #32
        cmp     r1, r2
        blo     5b
        mov     r1, #0
        str     r1, [r0, #0x730]          @ cache sync
51:     ldr     r1, [r0, #0x730]
        tst     r1, #1
        bne     51b
6:
        .endif
        msr     cpsr_c, r12
        cmp     r0, r0                    @ EQ
        pop     {r1-r9, r12, pc}
7:      cmp     r8, #-1                   @ NE (r8 is 0 or a 4K-aligned address)
        pop     {r1-r9, r12, pc}

@ (b112) pa_clean without the L2 part (A9: task_clean cleans the L2 by way
@ afterwards). Same registers.
pa_clean_l1:
        push    {r1-r9, r12, lr}
        mov     r4, #1
        b       pa_clean_c

@ (b108) A threaded task's threads are gone (free_task): each page its
@ private table maps out of the caches (pages freed while lazily unmapped,
@ a slot shrinking, the task ending, get no Service_PagesUnsafe and no
@ clean from the kernel; the next owner would meet their lines). r4 =
@ the task record. Keeps every register.
task_clean:
        push    {r0-r10, lr}
        mov     r9, r4
        add     r10, r11, #MW_EXT
        RDCNT   r8, r0                    @ (b109) timed
        ldr     r0, [r10, #EX_NEXIT]
        add     r0, r0, #1
        str     r0, [r10, #EX_NEXIT]
        mov     r3, #0                    @ (b112) 1: the L2 by way afterwards
        .ifdef  PLAT_A9
        bl      tc_wayok
        mov     r3, r0
        .endif
        mov     r5, #0                    @ megabyte
1:      ldr     r0, [r9, #TK_NMB]
        cmp     r5, r0
        bhs     9f
        ldr     r1, [r9, #TK_L1]
        cmp     r1, #0
        beq     9f
        ldr     r0, [r1, r5, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     5f                        @ none, or a section (not ours to walk)
        mov     r0, r5
        bl      l2loc
        mov     r6, r0
        mov     r7, #0
2:      ldr     r0, [r6, r7, lsl #2]
        tst     r0, #2                    @ a 4K page
        beq     3f
        lsr     r0, r0, #12
        lsl     r0, r0, #12
        cmp     r3, #0                    @ (b112) the L1s only: the L2 after
        bne     4f
        bl      pa_clean
        b       41f
4:      bl      pa_clean_l1
41:     ldreq   r1, [r10, #EX_CLEXIT]
        addeq   r1, r1, #1
        streq   r1, [r10, #EX_CLEXIT]
3:      add     r7, r7, #1
        cmp     r7, #256
        blo     2b
5:      add     r5, r5, #1
        b       1b
9:      cmp     r3, #0                    @ (b112) the L2 by way now; if a
        beq     91f                       @ worker didn't stop, the pages
        mov     r3, #0                    @ again with the L2 by address
        .ifdef  PLAT_A9
        bl      l2_flushway
        .endif
        movne   r5, #0
        bne     1b
91:     RDCNT   r0, r1
        sub     r0, r0, r8
        T2US    r0, r0, r1, r11
        ldr     r1, [r10, #EX_TEXIT]
        add     r1, r1, r0
        str     r1, [r10, #EX_TEXIT]
        pop     {r0-r10, pc}

        .ifdef  PLAT_A9
@ (b112, A9) task_clean: clean the L2 by way afterwards, instead of a line
@ at a time by physical address (37 ms per 16 MB on the ARMX6)? r9 = the
@ task record. -> r0 = 1 if the L2C-310 is on, r3p1 or later (erratum
@ 727915, a way operation corrupting data, is r2p0-r3p0), and the slot
@ maps more than 256 4K pages (the L2's 1 MB): one clean and invalidate of
@ every way then costs less. Keeps r1-r12.
tc_wayok:
        push    {r1-r7, lr}
        mov     r7, #0
        adrl    r0, a9_l2va
        ldr     r6, [r0]
        cmp     r6, #0
        beq     9f
        ldr     r0, [r6, #0x100]          @ control: on?
        tst     r0, #1
        beq     9f
        ldr     r0, [r6, #0]              @ cache ID: RTL release, bits 0-5
        and     r0, r0, #0x3F
        cmp     r0, #6                    @ r3p1 or later (727915 is r2p0-r3p0,
        blo     9f                        @ 4-5; the ARMX6's is &C7, r3p1-50rel0)
        mov     r4, #0                    @ 4K pages
        mov     r5, #0                    @ megabyte
1:      ldr     r0, [r9, #TK_NMB]
        cmp     r5, r0
        bhs     5f
        ldr     r1, [r9, #TK_L1]
        cmp     r1, #0
        beq     5f
        ldr     r0, [r1, r5, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     4f
        mov     r0, r5
        bl      l2loc
        mov     r2, #0
2:      ldr     r3, [r0, r2, lsl #2]
        tst     r3, #2
        addne   r4, r4, #1
        add     r2, r2, #1
        cmp     r2, #256
        blo     2b
4:      add     r5, r5, #1
        b       1b
5:      cmp     r4, #256
        movhi   r7, #1
9:      mov     r0, r7
        pop     {r1-r7, pc}

@ (b112, A9) The L2C-310 cleaned and invalidated, every way. It mustn't get
@ another maintenance operation meanwhile, so every worker is held (no
@ thread can start one: MWC_CacheOp) and core 0's IRQs are off (nor can its
@ drivers). -> EQ done, NE a worker didn't stop in 125 ms (nothing done).
@ Keeps r1-r12.
l2_flushway:
        push    {r1-r6, r10, lr}
        ldr     r10, [r11, #MW_SC]
        ldr     r0, [r10, #SC_HOLD]
        add     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        mov     r0, #0
        bl      wait_idle
        cmp     r0, #0
        movne   r4, #1
        bne     8f
        adrl    r0, a9_l2va
        ldr     r6, [r0]
        ldr     r1, [r6, #0x104]          @ auxiliary control: bit 16, 16 ways
        tst     r1, #0x10000
        movw    r1, #0xFFFF
        moveq   r1, #0xFF                 @ (else 8)
        mrs     r5, cpsr
        cpsid   i
        RDCNT   r3, r4                    @ (review) timed: IRQs are off
        dsb
        str     r1, [r6, #0x7FC]          @ clean and invalidate by way
1:      ldr     r2, [r6, #0x7FC]
        tst     r2, r1
        bne     1b
        mov     r2, #0
        str     r2, [r6, #0x730]          @ cache sync
2:      ldr     r2, [r6, #0x730]
        tst     r2, #1
        bne     2b
        RDCNT   r0, r1
        msr     cpsr_c, r5
        sub     r0, r0, r3
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TWAYMAX]
        cmp     r0, r2
        strhi   r0, [r1, #EX_TWAYMAX]
        ldr     r2, [r1, #EX_CLWAY]
        add     r2, r2, #1
        str     r2, [r1, #EX_CLWAY]
        mov     r4, #0
8:      ldr     r0, [r10, #SC_HOLD]       @ the hold off
        subs    r0, r0, #1
        movmi   r0, #0
        str     r0, [r10, #SC_HOLD]
        bl      bump_rel
        cmp     r4, #0
        pop     {r1-r6, r10, pc}
        .endif

@ (b132) The page map: a bit for each physical page (address / 4096, below
@ 4 GB) that a private table may map, so that pmv_class needn't search every
@ entry of every table for a page none of them has: 0.3 ms a page on a Pi 4,
@ and a GPU driver takes thousands at a time. A bit may be left over from a
@ table that has gone or a page that has moved (then the tables are searched,
@ and it's put right), but a page in a listed table always has its bit: it's
@ set before the entry can count. Core 0 only, as the tables' own changes.

@ A listed table's entry becomes r0, its page having moved: the new page in
@ the map; the old one's bit is left over. Keeps every register; flags change.
bm_moved:
        push    {r1-r3, lr}
        add     r1, r11, #MW_EXT
        mov     r2, #1
        str     r2, [r1, #EX_BMD]
        ldr     r1, [r1, #EX_BM]
        cmp     r1, #0
        beq     1f
        lsr     r2, r0, #17               @ its word: 32 pages
        ldr     r3, [r1, r2, lsl #2]
        lsr     lr, r0, #12
        and     lr, lr, #31
        mov     r1, #1
        orr     r3, r3, r1, lsl lr
        add     r1, r11, #MW_EXT
        ldr     r1, [r1, #EX_BM]
        str     r3, [r1, r2, lsl #2]
1:      pop     {r1-r3, pc}

@ Every page of the private table with its L1 at r0, r1 megabytes, in the
@ map. Keeps r2-r12.
bm_add: push    {r2-r10, lr}
        add     r10, r11, #MW_EXT
        ldr     r9, [r10, #EX_BM]
        cmp     r9, #0
        beq     9f
        mov     r8, r0
        mov     r7, r1
        mov     r5, #0                    @ megabyte
        mov     r4, #1
1:      cmp     r5, r7
        bhs     9f
        ldr     r0, [r8, r5, lsl #2]
        ands    r0, r0, #3
        beq     5f
        cmp     r0, #1
        bne     7f                        @ a section
        mov     r0, r5
        mov     r1, r8
        bl      l2loc                     @ (corrupts r0 only)
        add     r6, r0, #1024
2:      ldr     r1, [r0], #4
        tst     r1, #2
        beq     4f
        lsr     r2, r1, #17
        ldr     r3, [r9, r2, lsl #2]
        lsr     r1, r1, #12
        and     r1, r1, #31
        orr     r3, r3, r4, lsl r1
        str     r3, [r9, r2, lsl #2]
3:      cmp     r0, r6
        blo     2b
5:      add     r5, r5, #1
        b       1b
4:      tst     r1, #1                    @ a 64K page
        strne   r4, [r10, #EX_BMODD]
        b       3b
7:      str     r4, [r10, #EX_BMODD]
        b       5b
9:      pop     {r2-r10, pc}

@ The map afresh from the listed tables. Keeps every register.
bm_make:
        push    {r0-r5, lr}
        add     r5, r11, #MW_EXT
        ldr     r4, [r5, #EX_BM]
        cmp     r4, #0
        beq     9f
        mov     r0, #0
        str     r0, [r5, #EX_BMD]
        str     r0, [r5, #EX_BMODD]
        ldr     r1, [r5, #EX_BMR]
        add     r1, r1, #1
        str     r1, [r5, #EX_BMR]
        mov     r1, #0
        mov     r2, #0
        mov     r3, #0
        add     r5, r4, #BM_SIZE
1:      stmia   r4!, {r0-r3}
        cmp     r4, r5
        blo     1b
        ldr     r4, [r11, #MW_TASKS]
2:      cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #TK_STALE]       @ (one pmv_class passes over: its table
        cmp     r0, #1                    @ is made again, so added, before use)
        ldreq   r0, [r4, #TK_THREADS]
        cmpeq   r0, #0
        beq     3f
        ldr     r0, [r4, #TK_L1]
        ldr     r1, [r4, #TK_NMB]
        cmp     r0, #0
        blne    bm_add
3:
        ldr     r4, [r4, #TK_NEXT]
        b       2b
9:      pop     {r0-r5, pc}

@ Record r9's table has moving page r4 (r2 = Unsafe's block). EQ if the table
@ is out of date and not in use: the page is in the free pool, so the slot gave
@ it up; no live thread, and no worker on it. Marked unchecked, so pmv_class
@ passes it over from now on, and get_task makes it again before any use. (A
@ program that ended without MWC's exit handler can leave its record, and each
@ of its old pages would cost a search.) Keeps every register.
tk_gone:
        push    {r0-r6, lr}
        ldr     r0, [r9, #TK_THREADS]
        cmp     r0, #0
        bne     9f
        add     r6, r11, #MW_EXT          @ in the free pool, by the CAM?
        ldr     r1, [r6, #EX_FPNODE]
        ldr     r0, [r6, #EX_CAMMAX]
        ldr     r5, [r6, #EX_CAMP]
        cmp     r1, #0
        cmpne   r0, #0
        cmpne   r5, #0
        beq     8f
        ldr     r0, [r0]
        ldr     r5, [r5]
        add     r3, r4, r4, lsl #1
        ldr     r3, [r2, r3, lsl #2]      @ page number
        cmp     r3, r0
        bhi     9f
        add     r5, r5, r3, lsl #4
        ldr     r5, [r5, #8]              @ CAM_PMP
        cmp     r5, r1
        bne     9f
        dmb
        ldr     r5, [r11, #MW_WB]
        cmp     r5, #0
        beq     8f
        add     r5, r5, #WH_D2
        ldr     r1, [r9, #TK_TTB]
        ldr     r3, [r11, #MW_NW]
        mov     r2, #1
1:      cmp     r2, r3
        bhi     2f
        ldr     r0, [r5, r2, lsl #2]
        ldr     r0, [r0, #D2_CURTTB]
        cmp     r0, r1
        beq     8f
        add     r2, r2, #1
        b       1b
2:      mov     r0, #1
        str     r0, [r9, #TK_STALE]
        str     r0, [r6, #EX_BMD]
        str     r0, [r6, #EX_UNCL]        @ (b133)
        cmp     r0, r0
9:      pop     {r0-r6, pc}
8:      cmp     r11, #0                   @ NE
        pop     {r0-r6, pc}

@ pmv_class has searched every table for r3 pages (EX_PPA) and r12 has a bit
@ for each one found. Any of the others with its bit in the map: left over.
@ Make the map again if there may be more (EX_BMD), or if it's not in use for
@ a table's odd entry (EX_BMODD) and a table has gone since; else clear just
@ those. Keeps every register.
bm_mend:
        push    {r0-r8, lr}
        add     r8, r11, #MW_EXT
        ldr     r7, [r8, #EX_BM]
        cmp     r7, #0
        beq     9f
        ldr     r0, [r8, #EX_BMODD]
        ldr     r2, [r8, #EX_BMD]
        cmp     r0, #0
        cmpne   r2, #0
        bne     8f
        mov     r6, #1
        mov     r4, #0
1:      cmp     r4, r3
        bhs     9f
        tst     r12, r6, lsl r4
        bne     2f
        add     r5, r8, r4, lsl #2
        ldr     r5, [r5, #EX_PPA]
        mov     r0, #0                    @ (review) the same page twice in one
3:      tst     r12, r6, lsl r0           @ move (the kernel doesn't do that):
        beq     4f                        @ only the first is marked as found
        add     r1, r8, r0, lsl #2
        ldr     r1, [r1, #EX_PPA]
        cmp     r1, r5
        beq     2f
4:      add     r0, r0, #1
        cmp     r0, r3
        blo     3b
        lsr     r0, r5, #17
        lsr     r5, r5, #12
        and     r5, r5, #31
        ldr     r1, [r7, r0, lsl #2]
        tst     r1, r6, lsl r5
        beq     2f
        ldr     r2, [r8, #EX_BMD]
        cmp     r2, #0
        bne     8f
        bic     r1, r1, r6, lsl r5
        str     r1, [r7, r0, lsl #2]
2:      add     r4, r4, #1
        b       1b
8:      bl      bm_make
9:      pop     {r0-r8, pc}

@ (b107) Service_PagesUnsafe: which workers must stop while these pages
@ move? r2 = block (page number, logical, physical; 3 words each), r3 =
@ entries (1-4). A thread on a worker reaches memory only through its
@ task's private table (TTBR0, 0-512 MB) or the kernel's own tables from
@ 512 MB up (TTBR1). So: a page the kernel maps from 512 MB up (or a
@ table entry this can't follow) -> 0, hold every worker. Else each
@ private table is searched for the pages' physical addresses, and each
@ task with one gets TK_HOLD bit 2 -> 1. None -> 2: no worker can touch
@ them. Keeps r1-r12.
pmv_class:
        push    {r1-r12, lr}
        ldr     r0, [r11, #MW_ORPHAN]     @ (review) a table no task lists may
        cmp     r0, #0                    @ be in use, or a slot changed and
        bne     81f                       @ isn't checked yet (a private table
        add     r1, r11, #MW_EXT          @ may still map pages it gave up)
        mov     r6, #0
        str     r6, [r1, #EX_UNCL]
        ldr     r1, [r11, #MW_TASKS]
15:     cmp     r1, #0
        beq     16f
        ldr     r0, [r1, #TK_STALE]
        ldr     r4, [r1, #TK_THREADS]     @ (b132, from Strada) one with no live
        cmp     r0, #1                    @ thread matters only if a worker is
        orrne   r6, r6, r0                @ still on its table (below). A program
        cmpeq   r4, #0                    @ that ended without MWC's exit handler
        beq     18f                       @ can leave such a record for good, and
        cmp     r0, #1                    @ it held every worker for every move
        beq     86f                       @ (2: only grown since)
        b       17f
18:     ldr     r0, [r1, #TK_BLOCK]       @ (b133) its pages were never cleaned
        cmp     r0, #0                    @ (task_clean): so every moving page is,
        addne   r4, r11, #MW_EXT          @ as its table isn't searched
        movne   r0, #1
        strne   r0, [r4, #EX_UNCL]
17:     ldr     r1, [r1, #TK_NEXT]
        b       15b
16:     dmb                               @ (b132, review) the counts, then the
        cmp     r6, #0                    @ tables in use
        addne   r1, r11, #MW_EXT
        ldrne   r0, [r1, #EX_GROWN]
        addne   r0, r0, #1
        strne   r0, [r1, #EX_GROWN]
        ldr     r6, [r11, #MW_WB]         @ every worker on no table, or on one
        cmp     r6, #0                    @ a task lists
        beq     82f
        add     r6, r6, #WH_D2
        ldr     r5, [r11, #MW_NW]
        mov     r4, #1
11:     cmp     r4, r5
        bhi     14f
        ldr     r0, [r6, r4, lsl #2]
        ldr     r0, [r0, #D2_CURTTB]
        cmp     r0, #0
        beq     13f
        ldr     r9, [r11, #MW_TASKS]
12:     cmp     r9, #0
        beq     82f
        ldr     r1, [r9, #TK_TTB]
        cmp     r1, r0
        ldrne   r9, [r9, #TK_NEXT]
        bne     12b
        ldr     r1, [r9, #TK_STALE]       @ (b132) unchecked, and in use
        cmp     r1, #1
        bne     13f
        ldr     r1, [r9, #TK_THREADS]     @ (review) only an idle worker, that ran
        cmp     r1, #0                    @ its last thread? Off it, then: it might
        bne     86f                       @ sit there for a long time. (Asked once:
        ldr     r1, [r6, r4, lsl #2]      @ a stopped core would cost 2 ms a move)
        ldr     r0, [r1, #D2_TTBDROP]
        cmp     r0, #0
        bne     86f
        ldr     r0, [r9, #TK_TTB]
        bl      ttb_drop                  @ (keeps every register)
        ldr     r1, [r1, #D2_CURTTB]
        cmp     r1, r0
        beq     86f
13:     add     r4, r4, #1
        b       11b
14:     mov     r10, #2                   @ (review) no pages: nothing held
        cmp     r3, #0
        beq     90f
        mov     r4, #0
1:      cmp     r4, r3
        bhs     3f
        add     r5, r4, r4, lsl #1
        add     r5, r2, r5, lsl #2
        ldr     r5, [r5, #4]              @ logical address
        cmn     r5, #1
        beq     2f
        cmp     r5, #0x20000000           @ below 512 MB: the slot paged in,
        blo     2f                        @ reached only through private tables
        ldr     r6, [r11, #MW_L1PT]
        lsr     r7, r5, #20
        ldr     r6, [r6, r7, lsl #2]
        ands    r7, r6, #3
        beq     2f                        @ not mapped
        cmp     r7, #1
        bne     83f                       @ a section: mapped
        ldr     r6, [r11, #MW_L2PT]
        lsr     r7, r5, #12
        ldr     r6, [r6, r7, lsl #2]
        tst     r6, #3
        bne     83f                       @ mapped (not the kernel's Nowhere)
2:      add     r4, r4, #1
        b       1b
3:      add     r1, r11, #MW_EXT          @ (b109) Safe's patch list: empty
        mov     r0, #0
        str     r0, [r1, #EX_PLN]
        cmp     r3, #4                    @ (b112) the pages' physical addresses,
        bhi     88f                       @ page-aligned, once (EX_PPA), and
        mvn     r6, #0                    @ their lowest and highest: most
        mov     r7, #0                    @ entries are turned away by one
        mov     r4, #0                    @ range test (the result is the same
32:     add     r5, r4, r4, lsl #1        @ as b109's compare with each page)
        add     r5, r2, r5, lsl #2
        ldr     r5, [r5, #8]              @ physical address
        bfc     r5, #0, #12
        add     r8, r1, #EX_PPA
        str     r5, [r8, r4, lsl #2]
        cmp     r5, r6
        movlo   r6, r5
        cmp     r5, r7
        movhi   r7, r5
        add     r4, r4, #1
        cmp     r4, r3
        blo     32b
        str     r6, [r1, #EX_PMIN]
        str     r7, [r1, #EX_PMAX]
        mov     r10, #2                   @ none so far
        mov     r12, #0                   @ pages found in a private table (a
                                          @ bit each)
        ldr     r9, [r1, #EX_BM]          @ (b132) none of them in the page map:
        ldr     r0, [r1, #EX_BMODD]       @ no table has one
        cmp     r9, #0
        beq     40f
        cmp     r0, #0
        bne     40f
        mov     r4, #0
        mov     r8, #1
41:     add     r5, r1, r4, lsl #2
        ldr     r5, [r5, #EX_PPA]
        lsr     r0, r5, #17
        ldr     r0, [r9, r0, lsl #2]
        lsr     r5, r5, #12
        and     r5, r5, #31
        tst     r0, r8, lsl r5
        bne     40f                       @ perhaps one has: which, and where?
        add     r4, r4, #1
        cmp     r4, r3
        blo     41b
        ldr     r0, [r1, #EX_BMN]
        add     r0, r0, #1
        str     r0, [r1, #EX_BMN]
        b       30f
40:     ldr     r9, [r11, #MW_TASKS]
4:      cmp     r9, #0
        bleq    bm_mend                   @ (b132) every table searched
        cmp     r9, #0
        beq     30f
        ldr     r0, [r9, #TK_STALE]       @ (b132, review) one that no worker is on
        cmp     r0, #1                    @ (seen to above), and none will be till
        ldreq   r0, [r9, #TK_THREADS]     @ get_task has made its table again:
        cmpeq   r0, #0                    @ most likely an ended program's
        addeq   r1, r11, #MW_EXT          @ (its bits are left over: if one is
        moveq   r0, #1                    @ met, the map's made again without it)
        streq   r0, [r1, #EX_BMD]
        beq     8f
        mov     r5, #0                    @ megabyte
5:      ldr     r0, [r9, #TK_NMB]
        cmp     r5, r0
        bhs     8f
        ldr     r1, [r9, #TK_L1]
        ldr     r0, [r1, r5, lsl #2]
        ands    r0, r0, #3
        beq     7f                        @ nothing in this megabyte
        cmp     r0, #1
        bne     84f                       @ a section in a slot: every worker
        mov     r0, r5
        bl      l2loc                     @ (r1 = L1) -> this megabyte's table
        mov     r6, r0
        add     r0, r11, #MW_EXT          @ (b112) the range: lr, r8 (lr is
        ldr     lr, [r0, #EX_PMIN]        @ free until the next bl l2loc; r8
        ldr     r8, [r0, #EX_PMAX]        @ again after a find, 69)
        mov     r7, #0
6:      ldr     r0, [r6, r7, lsl #2]
        tst     r0, #2                    @ a 4K page (bits 1x)?
        beq     64f
        bfc     r0, #0, #12
        cmp     r0, lr
        blo     65f
        cmp     r0, r8
        bls     62f                       @ in the range: which page?
65:     add     r7, r7, #1
        cmp     r7, #256
        blo     6b
7:      add     r5, r5, #1
        b       5b
64:     tst     r0, #1                    @ 00 nothing; 01 a 64K page: every
        bne     84f                       @ worker
        b       65b
62:     mov     r4, #0
61:     add     r1, r11, #MW_EXT
        add     r1, r1, r4, lsl #2
        ldr     r1, [r1, #EX_PPA]
        cmp     r0, r1
        beq     70f
        add     r4, r4, #1
        cmp     r4, r3
        blo     61b
        b       65b
69:     add     r0, r11, #MW_EXT          @ (b112) after a find: the range's top
        ldr     r8, [r0, #EX_PMAX]        @ back in r8
        ldr     lr, [r0, #EX_PMIN]        @ (b132) and its bottom (bl tk_gone)
        b       65b
70:     bl      tk_gone                   @ (b132, review) an ended program's?
        beq     8f
        ldr     r0, [r9, #TK_HOLD]        @ this task maps page r4: hold it
        orr     r0, r0, #4
        str     r0, [r9, #TK_HOLD]
        mov     r10, #1
        mov     r0, #1
        orr     r12, r12, r0, lsl r4
        add     r1, r11, #MW_EXT          @ (b109) and where, for Safe's patch
        ldr     r0, [r1, #EX_PLN]
        cmp     r0, #PLMAX
        movhs   r0, #PLMAX+1              @ too many: Safe walks the tables
        strhs   r0, [r1, #EX_PLN]
        bhs     69b
        add     r8, r0, #1
        str     r8, [r1, #EX_PLN]
        add     r8, r0, r0, lsl #1
        add     r1, r1, #EX_PL
        add     r1, r1, r8, lsl #2
        add     r8, r6, r7, lsl #2
        str     r8, [r1]
        str     r4, [r1, #4]
        str     r9, [r1, #8]
        b       69b
8:      ldr     r9, [r9, #TK_NEXT]
        b       4b
30:     mov     r4, #0                    @ (review) every page no private
31:     cmp     r4, r3                    @ table maps must be in the free
        bhs     90f                       @ pool (by the CAM: its PMP is the
        mov     r0, #1                    @ free pool's node). Anything else
        tst     r12, r0, lsl r4           @ (some other pool's page, the slot
        bne     35f                       @ paged in, ...) might be reached
        add     r8, r4, r4, lsl #1        @ some other way: every worker
        ldr     r8, [r2, r8, lsl #2]      @ page number
        add     r7, r11, #MW_EXT
        ldr     r6, [r7, #EX_FPNODE]
        ldr     r5, [r7, #EX_CAMMAX]
        ldr     r7, [r7, #EX_CAMP]
        cmp     r6, #0
        cmpne   r5, #0
        cmpne   r7, #0
        beq     87f
        ldr     r5, [r5]
        cmp     r8, r5
        bhi     85f
        ldr     r7, [r7]
        add     r7, r7, r8, lsl #4
        ldr     r0, [r7, #8]              @ CAM_PMP
        cmp     r0, r6
        bne     85f
35:     add     r4, r4, #1
        b       31b
81:     mov     r0, #EX_K0ORPH            @ why every worker (*MWCInfo)
        b       89f
82:     mov     r0, #EX_K0TTB
        b       89f
83:     mov     r0, #EX_K0HIGH
        b       89f
84:     mov     r0, #EX_K0ENT
        b       89f
85:     mov     r0, #EX_K0CAM
        b       89f
86:     mov     r0, #EX_K0MOVED
        b       89f
87:     mov     r0, #EX_K0NOFP
        b       89f
88:     mov     r0, #EX_K0BIG             @ (b112; the caller sends at most 4)
89:     add     r1, r11, #MW_EXT
        ldr     r4, [r1, r0]
        add     r4, r4, #1
        str     r4, [r1, r0]
80:     bl      pmv_unmark                @ every worker after all
        mov     r10, #0
90:     dsb
        add     r1, r11, #MW_EXT          @ (b109) which pages a private table
        cmp     r10, #0                   @ maps (r12; all if every worker, or
        mvneq   r0, #0                    @ (b133) a table was passed over)
        movne   r0, r12
        ldr     r7, [r1, #EX_UNCL]
        cmp     r7, #0
        mvnne   r0, #0
        str     r0, [r1, #EX_FMASK]
        mov     r0, r10
        pop     {r1-r12, pc}

@ (b133) A new program is starting. Record r1 is a plain program's, not
@ parked. With no live thread and no worker on its table, the table goes: most
@ likely the program has ended without MWC's exit handler (UnixLib puts the old
@ one back first), and a 300 MB one's table kept 300 KB of RMA. Its pages are
@ cleaned out of the workers' caches first, as when a task is freed. The record
@ stays: the program may be alive (it runs the new one), and then its exit
@ handler has the record's address. get_task makes it a new table before its
@ next thread (TK_LIMIT 0, TK_STALE 1). Keeps every register.
tk_shed:
        push    {r0-r5, lr}
        mov     r4, r1
        ldr     r0, [r4, #TK_THREADS]
        ldr     r2, [r4, #TK_HOLD]
        ldr     r3, [r4, #TK_BLOCK]
        orrs    r0, r0, r2                @ (nor kept after a lost page move)
        bne     9f
        cmp     r3, #0
        beq     9f
        dmb                               @ the count, then the tables in use
        ldr     r5, [r4, #TK_TTB]
        mov     r0, r5
        bl      ttb_drop                  @ idle workers off it
        ldr     r1, [r11, #MW_WB]
        cmp     r1, #0
        beq     2f
        add     r1, r1, #WH_D2
        ldr     r3, [r11, #MW_NW]
        mov     r2, #1
1:      cmp     r2, r3
        bhi     2f
        ldr     r0, [r1, r2, lsl #2]
        ldr     r0, [r0, #D2_CURTTB]
        cmp     r0, r5
        beq     9f                        @ one doesn't answer: it stays
        add     r2, r2, #1
        b       1b
2:      bl      task_clean                @ (r4)
        ldr     r0, [r11, #MW_HDEPTH]     @ a move under way: its patch list may
        cmp     r0, #0                    @ name this table (as free_task)
        add     r1, r11, #MW_EXT
        movne   r0, #PLMAX+1
        strne   r0, [r1, #EX_PLN]
        ldr     r0, [r1, #EX_SHED]
        add     r0, r0, #1
        str     r0, [r1, #EX_SHED]
        mov     r0, #1
        str     r0, [r1, #EX_BMD]         @ its bits in the page map are left over
        str     r0, [r4, #TK_STALE]
        ldr     r2, [r4, #TK_BLOCK]
        mov     r0, #0
        str     r0, [r4, #TK_NMB]
        str     r0, [r4, #TK_L1]
        str     r0, [r4, #TK_BLOCK]
        str     r0, [r4, #TK_TTB]
        str     r0, [r4, #TK_LIMIT]
        str     r0, [r4, #TK_PART]
        mov     r0, #7
        swi     XOS_Module
9:      CLRV
        pop     {r0-r5, pc}

@ (b107) Clear TK_HOLD bit 2 (pages moving) on every task. Keeps r2-r12.
pmv_unmark:
        push    {r2, lr}
        ldr     r2, [r11, #MW_TASKS]
1:      cmp     r2, #0
        beq     2f
        ldr     r1, [r2, #TK_HOLD]
        bic     r1, r1, #4
        str     r1, [r2, #TK_HOLD]
        ldr     r2, [r2, #TK_NEXT]
        b       1b
2:      dsb
        pop     {r2, pc}

@ Hold every worker for a page move (from 0.43; b107 made it a routine):
@ SC_HOLD up (timed from the first), then wait for idle cores. Keeps r4-r12.
hold_all:
        push    {r4, r10, lr}
        ldr     r10, [r11, #MW_SC]
        ldr     r0, [r10, #SC_HOLD]
        cmp     r0, #0
        bne     4f
        RDCNT    r1, r2       @ the hold starts (not nested)
        str     r1, [r11, #MW_HOLDT0]
        ldr     r1, [r11, #MW_HOLDN]
        add     r1, r1, #1
        str     r1, [r11, #MW_HOLDN]
4:      ldr     r0, [r10, #SC_HOLD]
        add     r0, r0, #1
        str     r0, [r10, #SC_HOLD]
        dsb
        mov     r0, #0
        bl      wait_idle
        cmp     r0, #0                    @ (0.47) counted (the move can't be
        ldrne   r0, [r11, #MW_UNSTO]      @ stopped; *MWCInfo shows it)
        addne   r0, r0, #1
        strne   r0, [r11, #MW_UNSTO]
        pop     {r4, r10, pc}

@ (b107) A new private table while a narrowed page move is outstanding: it
@ could map a page being moved, so hold every worker for the rest of it.
@ Keeps r4-r12.
pmv_whole:
        ldr     r0, [r11, #MW_HDEPTH]
        cmp     r0, #0
        ldrne   r0, [r11, #MW_HKIND]
        cmpne   r0, #0
        bxeq    lr
        push    {lr}
        mov     r0, #0
        str     r0, [r11, #MW_HKIND]
        ldr     r0, [r11, #MW_HESC]
        add     r0, r0, #1
        str     r0, [r11, #MW_HESC]
        bl      hold_all
        bl      pmv_unmark
        pop     {pc}

@ (b126) A page move that never ends. The kernel makes Service_PagesUnsafe and
@ PagesSafe inside one SWI. If that SWI aborts in between (seen on an ARMX6:
@ the kernel's page copy, &FC02C738), Safe never comes, and every worker was
@ held until a restart. tick_h counts how long a move has been outstanding.
@ After 3 s it asks for a callback, and the move is given up there if the SVC
@ stack is shallower than it was in Unsafe's handler: the SWI has gone, as its
@ frames would be below us.
@ What the kernel had moved by then isn't known, so a task whose private table
@ maps one of the pages stays off the cores (TK_HOLD bit 3) until it's paged in
@ and has a new table from the kernel's. Everything else goes on.

@ Unsafe's handler: r2 = block, r3 = entries, sp + 0 = its frame. Keeps all.
lost_note:
        push    {r0-r6, lr}
        add     r1, r11, #MW_EXT
        ldr     r0, [r11, #MW_HDEPTH]
        cmp     r0, #0
        beq     2f
        ldr     r0, [r1, #EX_LSP]         @ inside another: that one's pages stay
        cmp     sp, r0                    @ noted, and the shallower stack (the
        strhi   sp, [r1, #EX_LSP]         @ outer may be going on when this ends)
        ldr     r4, [r1, #EX_LN]
        cmp     r4, #4
        bhi     9f
3:      subs    r3, r3, #1                @ if it moves one of the same pages, its
        blo     9f                        @ Safe changes the tables: any may have
        ldr     r0, [r2, #8]              @ mapped it
        bfc     r0, #0, #12
        add     r2, r2, #12
        add     r5, r1, #EX_LPA
        mov     r6, r4
4:      subs    r6, r6, #1
        blo     3b
        ldr     lr, [r5], #4
        cmp     lr, r0
        bne     4b
        mov     r0, #5
        str     r0, [r1, #EX_LN]
        b       9f
2:      str     sp, [r1, #EX_LSP]
        str     r0, [r1, #EX_LTK]
        str     r0, [r1, #EX_LLA]
        str     r3, [r1, #EX_LN]
        cmp     r3, #0
        beq     9f
        ldr     r0, [r2, #4]
        str     r0, [r1, #EX_LLA]
        cmp     r3, #4
        bhi     9f
        add     r4, r1, #EX_LPA
1:      ldr     r0, [r2, #8]
        bfc     r0, #0, #12
        str     r0, [r4], #4
        add     r2, r2, #12
        subs    r3, r3, #1
        bne     1b
9:      pop     {r0-r6, pc}

@ From tick_h (IRQ or SVC mode, IRQs off), r12 = MW: count, and ask for
@ lost_cb when it has something to do. Keeps every register.
lost_tick:
        push    {r0-r4, lr}
        add     r4, r12, #MW_EXT
        ldr     r0, [r12, #MW_HDEPTH]
        cmp     r0, #0
        beq     1f
        ldr     r0, [r4, #EX_LTK]
        add     r0, r0, #1
        str     r0, [r4, #EX_LTK]
        cmp     r0, #LOST_CS
        bhs     2f
        b       9f
1:      ldr     r0, [r4, #EX_LKEPT]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r4, #EX_LWAIT]       @ (refused just now)
        subs    r0, r0, #1
        strhs   r0, [r4, #EX_LWAIT]
        bhs     9f
2:      ldr     r0, [r4, #EX_LPEND]
        cmp     r0, #0
        bne     9f
        mov     r0, #1
        str     r0, [r4, #EX_LPEND]
        mrs     r3, cpsr
        bic     r0, r3, #0x1f
        orr     r0, r0, #0x93             @ SVC, IRQs off
        msr     cpsr_c, r0
        mrs     r2, spsr                  @ (as addcb)
        push    {r2, lr}
        adrl    r0, lost_cb
        mov     r1, r12
        swi     XOS_AddCallBack
        movvs   r0, #0
        strvs   r0, [r4, #EX_LPEND]
        pop     {r2, lr}
        msr     spsr_cxsf, r2
        msr     cpsr_c, r3
9:      pop     {r0-r4, pc}

@ The callback: SVC, r12 = MW. Keeps every register.
lost_cb:
        push    {r0-r12, lr}
        mov     r11, r12
        add     r4, r11, #MW_EXT
        mov     r0, #0
        str     r0, [r4, #EX_LPEND]
        ldr     r0, [r11, #MW_HDEPTH]
        cmp     r0, #0
        beq     5f
        ldr     r0, [r4, #EX_LTK]
        cmp     r0, #LOST_CS
        blo     9f
        ldr     r0, [r4, #EX_LSP]         @ still inside the SWI (a handler of
        cmp     sp, r0                    @ Unsafe waiting in an UpCall, say):
        bls     9f                        @ the next tick asks again
        bl      lost_release
5:      ldr     r0, [r4, #EX_LKEPT]
        cmp     r0, #0
        blne    lost_mend
9:      CLRV
        pop     {r0-r12, pc}

@ Give the outstanding move(s) up. r11 = MW. Keeps r4-r12.
lost_release:
        push    {r4-r10, lr}
        add     r4, r11, #MW_EXT
        mov     r6, #0                    @ tasks kept
        str     r6, [r4, #EX_LWAIT]
        ldr     r0, [r4, #EX_LOSTN]
        add     r0, r0, #1
        str     r0, [r4, #EX_LOSTN]
        ldr     r0, [r4, #EX_LTK]
        str     r0, [r4, #EX_LOSTT]
        ldr     r0, [r4, #EX_LN]
        str     r0, [r4, #EX_LOSTP]
        ldr     r0, [r4, #EX_LLA]
        str     r0, [r4, #EX_LOSTL]
        ldr     r9, [r11, #MW_TASKS]      @ the tasks to keep (none is on a
1:      cmp     r9, #0                    @ core: those that map the pages are
        beq     3f                        @ held already, or every worker is)
        ldr     r0, [r9, #TK_BLOCK]
        cmp     r0, #0
        beq     2f
        bl      lost_maps
        beq     2f
        ldr     r0, [r9, #TK_HOLD]
        orr     r0, r0, #8
        str     r0, [r9, #TK_HOLD]
        mov     r0, #0                    @ (whatever next looks at its slot
        str     r0, [r9, #TK_LIMIT]       @ makes the new table too)
        add     r6, r6, #1
        str     r6, [r4, #EX_LKEPT]
        ldr     r0, [r4, #EX_LOSTK]
        add     r0, r0, #1
        str     r0, [r4, #EX_LOSTK]
2:      ldr     r9, [r9, #TK_NEXT]
        b       1b
3:      dsb                               @ kept before they're let go
        bl      pmv_unmark
        cmp     r6, #0                    @ lines a held worker fetched through
        beq     5f                        @ a kept task's table meanwhile: out,
        ldr     r9, [r11, #MW_TASKS]      @ as Safe does (pmv_reclean), once no
6:      cmp     r9, #0                    @ worker is on that table
        beq     7f
        ldr     r0, [r9, #TK_HOLD]
        tst     r0, #8
        ldrne   r0, [r9, #TK_TTB]
        blne    ttb_drop
        ldr     r9, [r9, #TK_NEXT]
        b       6b
7:      ldr     r5, [r4, #EX_LN]
        cmp     r5, #4
        bhi     5f
        add     r7, r4, #EX_LPA
8:      subs    r5, r5, #1
        blo     5f
        ldr     r0, [r7], #4
        bl      pa_clean
        b       8b
5:
        ldr     r5, [r11, #MW_HDEPTH]     @ the full holds: one for each move
        sub     r5, r5, #1                @ inside another, and the outermost's
        ldr     r0, [r11, #MW_HKIND]      @ if its kind is 0 (from the start or
        cmp     r0, #0                    @ by pmv_whole)
        addeq   r5, r5, #1
        mov     r0, #0
        str     r0, [r11, #MW_HKIND]
        str     r0, [r11, #MW_HDEPTH]
        mov     r0, #0                    @ no stale translation or code first
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        ldr     r10, [r11, #MW_SC]
        ldr     r0, [r10, #SC_HOLD]
        subs    r0, r0, r5
        movmi   r0, #0
        str     r0, [r10, #SC_HOLD]
        bl      bump_gen
        bl      bump_rel
        pop     {r4-r10, pc}

@ Might task r9's private table map a page of the move? NE if so. Keeps
@ r4-r12.
lost_maps:
        push    {r4-r8, lr}
        add     r4, r11, #MW_EXT
        ldr     r8, [r4, #EX_LN]
        cmp     r8, #4
        bhi     8f
        ldr     r0, [r9, #TK_HOLD]        @ found by pmv_class (a move inside it
        tst     r0, #4                    @ may have changed the table since)
        bne     8f
        ldr     r0, [r11, #MW_HDEPTH]     @ or one inside it never ended either
        cmp     r0, #1
        bhi     8f
        cmp     r8, #0
        beq     9f                        @ (EQ)
        mov     r5, #0                    @ megabyte
1:      ldr     r0, [r9, #TK_NMB]
        cmp     r5, r0
        bhs     7f
        ldr     r1, [r9, #TK_L1]
        ldr     r0, [r1, r5, lsl #2]
        ands    r0, r0, #3
        beq     5f
        cmp     r0, #1
        bne     8f                        @ a section: may be
        mov     r0, r5
        bl      l2loc
        mov     r6, r0
        mov     r7, #0
2:      ldr     r0, [r6, r7, lsl #2]
        ands    r1, r0, #3
        beq     4f
        cmp     r1, #1
        beq     8f                        @ a 64K page: may be
        bfc     r0, #0, #12
        add     r1, r4, #EX_LPA
        mov     r3, r8
3:      ldr     r2, [r1], #4
        cmp     r2, r0
        beq     8f
        subs    r3, r3, #1
        bne     3b
4:      add     r7, r7, #1
        cmp     r7, #256
        blo     2b
5:      add     r5, r5, #1
        b       1b
7:      cmp     r0, r0                    @ EQ: no
        b       9f
8:      movs    r0, #1                    @ NE: it might
9:      pop     {r4-r8, pc}

@ Is kept task r9 the one paged in, with its slot there to read? EQ if so.
@ Its exit handler says, or else its Wimp task handle. Keeps r1-r12.
kept_here:
        push    {r1, lr}
        bl      cur_id
        cmp     r0, #0
        beq     8f
        bl      env_task
        cmp     r0, r9
        beq     9f
        ldr     r1, [r9, #TK_WIMP]
        cmp     r1, #0
        beq     8f
        mov     r0, #5
        swi     XWimp_ReadSysInfo
        movvs   r0, #0
        cmp     r0, r1
        b       9f
8:      movs    r0, #1                    @ NE
9:      pop     {r1, pc}

@ In a callback: if the task paged in was kept, a new table for it. Then see
@ whether any still is. r11 = MW. Keeps r4-r12.
lost_mend:
        push    {r4-r6, lr}
        add     r4, r11, #MW_EXT
        ldr     r0, [r11, #MW_INREF]
        cmp     r0, #0
        movne   r0, #100
        strne   r0, [r4, #EX_LWAIT]
        bne     9f
        mov     r0, #0                    @ (nothing to come back for if the slot
        str     r0, [r4, #EX_LKEPT]       @ can't be read: cur_idt touches it)
        bl      cur_idt
        movs    r5, r0
        beq     4f                        @ no slot to read
        bl      env_task                  @ its exit handler names it best: its
        cmp     r0, #0                    @ page at &8000 may have moved
        beq     1f
        ldr     r1, [r0, #TK_HOLD]
        and     r1, r1, #9                @ (a parked parent isn't paged in)
        cmp     r1, #8
        bne     1f
        str     r5, [r0, #TK_ID]
        b       2f
1:      mov     r0, r5                    @ else that page (refresh asks the Wimp)
        bl      find_task
        movs    r6, r0
        beq     4f
        ldr     r1, [r6, #TK_HOLD]
        and     r1, r1, #9
        cmp     r1, #8
        bne     4f
        mov     r0, r6
2:      mov     r1, #0
        str     r1, [r0, #TK_STALE]       @ (as refresh_if_changed)
        bl      refresh
        movvs   r0, #100                  @ no memory for it: again in a second
        strvs   r0, [r4, #EX_LWAIT]
4:      mov     r0, #0
        ldr     r1, [r11, #MW_TASKS]
3:      cmp     r1, #0
        beq     5f
        ldr     r2, [r1, #TK_HOLD]
        tst     r2, #8
        movne   r0, #1
        ldr     r1, [r1, #TK_NEXT]
        b       3b
5:      str     r0, [r4, #EX_LKEPT]
9:      pop     {r4-r6, pc}

@ Physical page number r0 -> its physical address (OS_Memory 0). Keeps r4-r11.
pagephys:
        push    {r4, lr}
        add     r1, r11, #MW_BUF
        str     r0, [r1, #0]
        mov     r0, #0
        str     r0, [r1, #4]
        str     r0, [r1, #8]
        mov     r0, #0x2100               @ page number given, fill in physical address
        mov     r2, #1
        swi     0x20068                   @ XOS_Memory
        add     r1, r11, #MW_BUF
        ldr     r0, [r1, #8]
        movvs   r0, #1                    @ (matches no page)
        pop     {r4, pc}

@ (0.47) pages_safe: old physical address r1 -> eq and r3 = its new one,
@ or ne (not moved). r8 = count, r9 = the pairs block, or 0 when the RMA
@ had none: then each page's before and after (MW_PSB/MW_PSA, 3 words an
@ entry) are looked up, slowly. Keeps r0-r2, r4-r12.
pfind:  cmp     r9, #0
        beq     5f
        push    {r2}
        mov     r2, #0
1:      cmp     r2, r8
        bhs     2f
        ldr     r3, [r9, r2, lsl #3]
        cmp     r3, r1
        addne   r2, r2, #1
        bne     1b
        add     r3, r9, r2, lsl #3
        ldr     r3, [r3, #4]
        pop     {r2}
        cmp     r3, r3                    @ eq: found
        bx      lr
2:      pop     {r2}
        mov     r3, #0
        cmp     r3, #1                    @ ne
        bx      lr
5:      push    {r0-r2, r4-r6, lr}
        mov     r5, r1
        mov     r4, #0
6:      cmp     r4, r8
        bhs     8f
        ldr     r6, [r11, #MW_PSB]
        add     r0, r4, r4, lsl #1
        ldr     r0, [r6, r0, lsl #2]
        bl      pagephys
        cmp     r0, r5
        addne   r4, r4, #1
        bne     6b
        ldr     r6, [r11, #MW_PSA]
        add     r0, r4, r4, lsl #1
        ldr     r0, [r6, r0, lsl #2]
        bl      pagephys
        mov     r3, r0
        cmp     r3, r3
        pop     {r0-r2, r4-r6, pc}
8:      mov     r3, #0
        cmp     r3, #1
        pop     {r0-r2, r4-r6, pc}

@ =========================================================================
@ The hub: core 0's side.

@ Device vector handler for core 0's doorbell (IRQ mode).
hub_irq:
        push    {r0-r4, r9, r11, lr}
        mov     r0, #5                    @ (b98) the interrupt history
        bl      hist_rec
        .ifdef  PLAT_A9
        bl      cap_check                 @ (b103) a worker asking for the cap
        .endif
        mov     r11, r12
        ldr     r0, [r11, #MW_IRQS]
        add     r0, r0, #1
        str     r0, [r11, #MW_IRQS]
        ldr     r0, [r11, #MW_DB]
        ldr     r2, [r0, #56]             @ ClearIRQ (core 0's mailbox)
        blx     r2
        ldr     r0, [r11, #MW_DEV0]
        bic     r0, r0, #0x80000000
        ldr     r9, [r11, #MW_HALSB]
        ldr     r2, [r11, #MW_IRQCLR]
        blx     r2
        ldr     r4, [r11, #MW_IRQTOP]     @ (0.16) where was core 0? In user
        cmp     r4, #0                    @ mode with IRQs on, the callback
        beq     1f                        @ runs as this IRQ returns; else
        ldr     r0, [r4, #-12]            @ when it next gets back to user
        and     r0, r0, #0x9F             @ mode (or the next tick)
        cmp     r0, #0x10
        ldreq   r0, [r11, #MW_DBUSR]
        addeq   r0, r0, #1
        streq   r0, [r11, #MW_DBUSR]
        ldrne   r0, [r11, #MW_DBOTH]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_DBOTH]
        beq     3f                        @ (0.47b) core 0 not in user mode, so
        ldr     r0, [r11, #MW_TASK]       @ the callback would wait for some
        cmp     r0, #0                    @ task's next turn: wake MWC's own
        movgt   r0, #1                    @ task, so the Wimp returns to user
        strgt   r0, [r11, #MW_PWORD]      @ mode at its next pass
        b       1f
@ (b91) Core 0 was in user mode and a thread waits for it, so MWC's callback
@ runs as this interrupt returns. Keep the program's registers as found
@ here: r0-r3, r11, r12, pc and PSR from the kernel's frame at the top of
@ the IRQ stack, r4 and r9 from our push, r5-r8 and r10 as they are (IRQ
@ handlers keep them). hub_cb compares them with what the kernel hands on.
3:      ldr     r0, [r11, #MW_SC]
        ldr     r0, [r0, #SC_FWDHEAD]
        cmp     r0, #0
        beq     1f
        add     r0, r11, #MW_CBF
        add     r0, r0, #ICB
        ldr     r1, [r4, #-8]
        str     r1, [r0, #0]
        ldr     r1, [r4, #-32]
        str     r1, [r0, #4]
        ldr     r1, [r4, #-28]
        str     r1, [r0, #8]
        ldr     r1, [r4, #-24]
        str     r1, [r0, #12]
        ldr     r1, [sp, #16]
        str     r1, [r0, #16]
        str     r5, [r0, #20]
        str     r6, [r0, #24]
        str     r7, [r0, #28]
        str     r8, [r0, #32]
        ldr     r1, [sp, #20]
        str     r1, [r0, #36]
        str     r10, [r0, #40]
        ldr     r1, [r4, #-20]
        str     r1, [r0, #44]
        ldr     r1, [r4, #-16]
        str     r1, [r0, #48]
        ldr     r1, [r4, #-4]
        str     r1, [r0, #52]
        ldr     r1, [r4, #-12]
        str     r1, [r0, #56]
        mov     r1, #1
        str     r1, [r0, #ICB_OK-ICB]
1:      bl      addcb
        pop     {r0-r4, r9, r11, pc}

@ Ask for a callback if any thread waits for core 0. Any mode; r11 = MW.
addcb_any:                                @ (b130) with nothing queued, or paused, too
        push    {r0-r3, lr}
        b       5f
addcb:  push    {r0-r3, lr}
        ldr     r0, [r11, #MW_DEFER]      @ (level 8) paused: the ticker resumes
        cmp     r0, #0
        bne     9f
        ldr     r0, [r11, #MW_SC]
        ldr     r0, [r0, #SC_FWDHEAD]
        cmp     r0, #0
        beq     9f
5:      ldr     r0, [r11, #MW_CBPEND]
        cmp     r0, #0
        bne     9f
        mov     r0, #1
        str     r0, [r11, #MW_CBPEND]
        mrs     r3, cpsr
        and     r0, r3, #0x1f
        cmp     r0, #0x10
        beq     1f                        @ USR (a filter): just the SWI
        bic     r0, r3, #0x1f
        orr     r0, r0, #0x93             @ SVC, IRQs off
        msr     cpsr_c, r0
        mrs     r2, spsr                  @ (b89) SPSR_svc too, not only lr_svc:
        push    {r2, lr}                  @ the SWI overwrites both, and the code
        adrl    r0, hub_cb                @ we interrupted may be between an
        mov     r1, r11                   @ MSR SPSR and its MOVS pc (kernel
        swi     XOS_AddCallBack           @ Docs/32bit asks that code to keep
        movvs   r0, #0                    @ IRQs off there, but MWC's doorbells
        strvs   r0, [r11, #MW_CBPEND]     @ make IRQ-time SWIs far more often
        pop     {r2, lr}                  @ than before, so be safe)
        msr     spsr_cxsf, r2
        msr     cpsr_c, r3
        b       9f
1:      adrl    r0, hub_cb
        mov     r1, r11
        swi     XOS_AddCallBack
        movvs   r0, #0                    @ (0.35)
        strvs   r0, [r11, #MW_CBPEND]
9:      pop     {r0-r3, pc}

@ The callback (SVC mode, r12 = MW).
@ (0.22) The task paged in now: if its record has no Wimp task handle yet
@ (its first thread was made before it called Wimp_Initialise, as UnixLib's
@ and SpiderMonkey's threads are in 0 A.D.), read it now. !Cores showed
@ such a task's threads as "(not a Wimp task)". Keeps every register.
fill_wimp:
        push    {r0-r3, lr}
        bl      cur_idt
        cmp     r0, #0
        beq     9f
        bl      find_task
        cmp     r0, #0
        beq     9f
        ldr     r1, [r0, #TK_WIMP]
        cmp     r1, #0
        bne     9f
        mov     r3, r0
        mov     r0, #5
        swi     XWimp_ReadSysInfo
        bvs     9f
        cmp     r0, #0
        strne   r0, [r3, #TK_WIMP]
9:      CLRV
        pop     {r0-r3, pc}

@ (0.20) Is thread r4's forwarded SWI a GPU wait that could block: V3DRender's
@ ioctl (&5AFC3) with WAIT_BO or SYNCOBJ_WAIT and a timeout other than 0, or
@ any RISC OS ('R') request? Then Z set. Served inside another thread's GPU
@ wait it could wait for work that thread has yet to do (Strada 0.0.0.131:
@ 150-230 ms waits, and a hang at close). Keeps r4-r12. No SWIs (IRQs may be
@ off and the image lock held).
isblk:  push    {r0-r3, lr}
        mov     r0, #0
        str     r0, [r11, #MW_PRBOK]
        ldr     r0, [r4, #T_SWI]
        bic     r0, r0, #0x20000
        movw    r1, #0xAF80               @ (0.24) RISC3D's and V3DRender's
        movt    r1, #0x0005               @ SWIs other than the ioctl (Open,
        sub     r2, r0, r1                @ Close, Reset...): never inside
        cmp     r2, #0x80                 @ another thread's GPU wait
        bhs     8f
        movw    r1, #0xAFC3
        movt    r1, #0x0005
        cmp     r0, r1
        bne     4f
        ldr     r0, [r4, #T_CTX+4]        @ the request
        movw    r1, #0xFFFF               @ (0.24) closes: GEM_CLOSE (&09),
        and     r2, r0, r1                @ SYNCOBJ_DESTROY (&C0), the sync-
        movw    r1, #0x6409               @ file close (R&01). The outer wait
        cmp     r2, r1                    @ may be on what they free (Strada's
        movw    r1, #0x64C0               @ hang at close, 0.19 and 0.23)
        cmpne   r2, r1
        movw    r1, #0x5201
        cmpne   r2, r1
        beq     4f
        and     r1, r0, #0xFF00
        cmp     r1, #0x5200               @ 'R': RISC OS requests. (0.23) Only
        @ (R&01, the close, is taken above)
        bne     2f                        @ two can wait: R&00, the sync-file
        ands    r1, r0, #0xFF             @ wait (timeout_ms at +4, 0 = a poll),
        beq     1f                        @ and R&05, RESERVE. The rest (the
        cmp     r1, #5                    @ sync-file close the GL thread makes
        bne     8f                        @ per job, PRESENT, ...) never wait
        b       6f
1:      ldr     r1, [r4, #T_CTX+8]
        bl      okmem
        bne     5f
        ldr     r2, [r1, #4]
        cmp     r2, #0
        beq     8f
6:      ldr     r0, [r11, #MW_SKIPR]
        add     r0, r0, #1
        str     r0, [r11, #MW_SKIPR]
        b       7f
2:      movw    r1, #0xFFFF
        and     r2, r0, r1
        movw    r1, #0x6441               @ DRM_IOCTL_V3D_WAIT_BO
        cmp     r2, r1
        movw    r1, #0x64C3               @ DRM_IOCTL_SYNCOBJ_WAIT
        cmpne   r2, r1
        bne     8f
        ldr     r1, [r4, #T_CTX+8]        @ its structure: timeout at +8 (64 bits)
        bl      okmem                     @ (0.23: wherever the task has it, a
        bne     5f                        @ dynamic area or a thread's stack)
        ldr     r2, [r1, #8]
        ldr     r3, [r1, #12]
        orrs    r2, r2, r3
        beq     8f                        @ timeout 0: a busy check, never blocks
        mov     r0, #1                    @ (0.21) can be probed
        str     r0, [r11, #MW_PRBOK]
        b       7f
5:      ldr     r0, [r11, #MW_SKIPA]
        add     r0, r0, #1
        str     r0, [r11, #MW_SKIPA]
        b       7f
4:      ldr     r0, [r11, #MW_SKIPT]
        add     r0, r0, #1
        str     r0, [r11, #MW_SKIPT]
7:      movs    r0, #0                    @ Z set: could block
        pop     {r0-r3, pc}
8:      movs    r0, #1                    @ Z clear
        pop     {r0-r3, pc}

@ (0.31) With *MWCProbe auto, see about once a second whether V3DRender
@ 0.59 or later is loaded (its help string's version), into MW_V3DOK.
v3d_check:
        push    {r0-r6, lr}
        ldr     r0, [r11, #MW_ANYPRB]
        cmp     r0, #2
        bne     9f
        ldr     r0, [r11, #MW_SMPTK]
        ldr     r1, [r11, #MW_V3DCHK]
        sub     r1, r0, r1
        cmp     r1, #50
        blo     9f
        str     r0, [r11, #MW_V3DCHK]
        mov     r6, #0                    @ not 0.59+
        mov     r0, #18
        adr     r1, v3d_name
        swi     XOS_Module                @ r3 = its base
        bvs     8f
        ldr     r1, [r3, #0x14]           @ the help string
        cmp     r1, #0
        beq     8f
        add     r1, r3, r1
        mov     r2, #64
0:      ldrb    r0, [r1], #1              @ past the name (its first tab)
        cmp     r0, #0
        beq     8f
        subs    r2, r2, #1
        beq     8f
        cmp     r0, #9
        bne     0b
1:      ldrb    r0, [r1], #1              @ to the version's first digit
        cmp     r0, #0
        beq     8f
        subs    r2, r2, #1
        beq     8f
        cmp     r0, #'0'
        blo     1b
        cmp     r0, #'9'
        bhi     1b
        sub     r4, r0, #'0'              @ major
2:      ldrb    r0, [r1], #1
        cmp     r0, #'.'
        beq     3f
        sub     r0, r0, #'0'
        cmp     r0, #9
        bhi     8f
        add     r4, r4, r4, lsl #2
        add     r4, r0, r4, lsl #1
        b       2b
3:      mov     r5, #0                    @ minor
4:      ldrb    r0, [r1], #1
        sub     r0, r0, #'0'
        cmp     r0, #9
        bhi     5f
        add     r5, r5, r5, lsl #2
        add     r5, r0, r5, lsl #1
        b       4b
5:      cmp     r4, #0
        movne   r6, #1
        cmp     r5, #59
        movhs   r6, #1
8:      str     r6, [r11, #MW_V3DOK]
        CLRV
9:      pop     {r0-r6, pc}
v3d_name: .asciz "V3DRender"
        .balign 4

@ (0.28) Z set if thread r4's forwarded SWI is a V3DRender WAIT_BO or
@ SYNCOBJ_WAIT whose structure (and handle array) lie wholly at or above
@ &20000000 (never the application slot: dynamic areas, PMPs, RMA) and can
@ be read and written now. Such a wait can be tried with timeout 0 whatever
@ task is paged in (V3DRender, 4 Dec: neither request looks at the task).
@ Keeps r0-r12.
@ (0.44, level 13) Can thread r4's forwarded SWI be served in another
@ task's turn? Only when it needs no Wimp context: a SWI that doesn't
@ depend on which task is paged in (a short list of RISC OS's own), and none
@ of the registers it takes inside application space (&8000 to 512 MB), so it can't
@ read or write the task's memory through them. A value that only looks
@ like an address makes it wait for its task's turn, as before. Z set: yes.
isfree: push    {r0-r3, lr}
        ldr     r0, [r4, #T_FLAGS]
        tst     r0, #1
        bne     8f
        ldr     r0, [r4, #T_SWI]
        cmn     r0, #1                    @ a translation fault: no
        beq     8f
        bic     r0, r0, #0x20000          @ (X)
        bic     r0, r0, #0xFF000000
        ldr     r1, [r4, #T_CTX]          @ r0 of the call
        mov     r2, #0                    @ r2 = how many registers it takes
        cmp     r0, #0x42                 @ OS_ReadMonotonicTime: none
        cmpne   r0, #0x6E                 @ (b124) nor OS_SynchroniseCodeAreas
        beq     7f                        @ (serve_body does it itself)
        cmp     r0, #0x6D                 @ (0.46) OS_PlatformFeatures 0, and
        bne     0f                        @ (0.46c) 34 (CPU features, r1 the
        cmp     r1, #0                    @ feature): table reads, r0-r1
        cmpne   r1, #34
        bne     8f
        mov     r2, #2
        b       5f
0:      cmp     r0, #0x0A                 @ (0.46) file SWIs on a handle that
        cmpne   r0, #0x0B                 @ serve_body found on a local disc
        cmpne   r0, #0x09                 @ this time (fh_check): OS_BGet,
        cmpne   r0, #0x0C                 @ OS_BPut r0-r1; OS_Args 0-3, 5, 6
        bne     0f                        @ r0-r1 (r2 is a value); OS_GBPB 1-4
        mov     r2, #2                    @ r0-r4
        cmp     r0, #0x09
        bne     01f
        cmp     r1, #6
        bhi     8f
        cmp     r1, #4
        beq     8f
        b       02f
01:     cmp     r0, #0x0C
        bne     02f
        sub     r3, r1, #1
        cmp     r3, #3
        bhi     8f
        mov     r2, #5
02:     mov     r3, #64                   @ (b82) the next 64 serves check
        str     r3, [r11, #MW_FHNEED]     @ handles
        ldr     r3, [r11, #MW_NOBLK]      @ not inside a GPU wait (another
        cmp     r3, #0                    @ SWI under way on core 0)
        bne     8f
        ldr     r3, [r4, #T_CTX+4]        @ the handle
        cmp     r3, #255
        bhi     8f
        cmp     r3, #0
        beq     8f
        push    {r2}
        and     r2, r3, #31
        mov     r1, #1
        lsl     r1, r1, r2                @ its bit
        lsr     r3, r3, #5
        add     r3, r11, r3, lsl #2
        ldr     r2, [r3, #MW_FHOK]
        tst     r2, r1
        ldreq   r2, [r3, #MW_FHREQ]       @ not checked: ask for it next time
        orreq   r2, r2, r1
        streq   r2, [r3, #MW_FHREQ]
        pop     {r2}
        beq     8f
        b       5f
0:
        cmp     r0, #0x51                 @ OS_ReadMemMapInfo: none
        beq     5f
        mov     r2, #2                    @ (0.45: no file SWIs: on a pipe, a
                                          @ device or a network filing system
                                          @ they can wait, or UpCall 6, in the
                                          @ wrong task's turn)
        cmp     r0, #0x07                 @ OS_Word 14 (read the clock) r0-r1
        bne     0f
        cmp     r1, #14
        beq     5f
        b       8f
0:
        cmp     r0, #0x2A                 @ OS_ChangeDynamicArea r0-r1, only
        bne     1f                        @ of a program's own areas (0.45:
        cmp     r1, #256                  @ not application space, the free
        blo     8f                        @ pool or the OS's: they change the
        cmp     r1, #0                    @ paged-in task's memory)
        blt     8f
        b       5f
1:      mov     r2, #3
        cmp     r0, #0x58                 @ OS_ReadSysInfo r0-r2
        beq     5f
        mov     r2, #5
        cmp     r0, #0x23                 @ OS_ReadVarVal r0-r4
        cmpne   r0, #0x24                 @ OS_SetVarVal r0-r4
        beq     5f
        cmp     r0, #0x66                 @ OS_DynamicArea: 21/22 r0-r3
        bne     2f                        @ (0.45: only those)
        cmp     r1, #21
        cmpne   r1, #22
        bne     8f
        mov     r2, #4
        b       5f
2:      mov     r2, #6
        cmp     r0, #0x29                 @ OS_FSControl 37 r0-r5
        bne     3f
        cmp     r1, #37
        beq     5f
        b       8f
3:      movw    r3, #0x3040               @ Territory_ (&43040-&4307F) r0-r4
        movt    r3, #0x0004
        sub     r3, r0, r3
        cmp     r3, #0x40
        bhs     8f
        mov     r2, #5
5:      sub     r2, r2, #1                @ none of its registers in
6:      cmp     r2, #0                    @ application space
        blt     7f
        add     r3, r4, #T_CTX
        ldr     r3, [r3, r2, lsl #2]
        sub     r2, r2, #1
        cmp     r3, #0x8000
        blo     6b
        cmp     r3, #0x20000000
        blo     8f
        b       6b
7:      movs    r0, #0                    @ Z set
        pop     {r0-r3, pc}
8:      movs    r0, #1
        pop     {r0-r3, pc}

isany:  push    {r0-r5, lr}
        ldr     r0, [r4, #T_FLAGS]
        tst     r0, #1
        bne     8f
        ldr     r0, [r4, #T_SWI]
        bic     r0, r0, #0x20000
        movw    r1, #0xAFC3
        movt    r1, #0x0005
        cmp     r0, r1
        bne     8f
        ldr     r0, [r4, #T_CTX+4]        @ the request
        movw    r1, #0xFFFF
        and     r2, r0, r1
        movw    r1, #0x6441               @ WAIT_BO
        cmp     r2, r1
        movw    r1, #0x64C3               @ SYNCOBJ_WAIT
        cmpne   r2, r1
        bne     8f
        mov     r5, r2
        ubfx    r3, r0, #16, #14          @ the structure's size
        cmp     r3, #16
        blo     8f
        cmp     r3, #64
        bhi     8f
        ldr     r1, [r4, #T_CTX+8]        @ the structure
        cmp     r1, #0x20000000
        blo     8f
        bl      okmem
        bne     8f
        add     r1, r1, r3
        sub     r1, r1, #16
        bl      okmem
        bne     8f
        sub     r1, r1, r3
        add     r1, r1, #16
        movw    r2, #0x64C3
        cmp     r5, r2
        bne     7f
        ldr     r2, [r1, #16]             @ SYNCOBJ_WAIT: count_handles
        ldr     r1, [r1]                  @ and the handle array
        cmp     r2, #0
        beq     7f
        cmp     r2, #256
        bhi     8f
        cmp     r1, #0x20000000
        blo     8f
        tst     r1, #3
        bne     8f
        cmp     r2, #4                    @ (okmem checks 16 bytes from r1)
        movlo   r2, #4
        bl      okmem
        bne     8f
        add     r1, r1, r2, lsl #2
        sub     r1, r1, #16
        bl      okmem
        bne     8f
7:      movs    r0, #0                    @ Z set
        pop     {r0-r5, pc}
8:      movs    r0, #1
        pop     {r0-r5, pc}

@ (0.23) Can user mode read and write the 16 bytes at r1 with the tables in
@ use now (the task paged in)? The MMU's own check (ATS1CUW, both ends), so
@ no SWI and no abort: fine with IRQs off and the image lock held. Z set if
@ so. Keeps r1-r12.
okmem:  push    {r1-r3, lr}
        tst     r1, #3
        bne     8f
        mrs     r3, cpsr
        cpsid   i                         @ (PAR is this core's, one at a time)
        mcr     p15, 0, r1, c7, c8, 3     @ ATS1CUW
        isb
        mrc     p15, 0, r2, c7, c4, 0     @ PAR: bit 0 = would fault
        add     r1, r1, #15
        mcr     p15, 0, r1, c7, c8, 3
        isb
        mrc     p15, 0, r0, c7, c4, 0
        msr     cpsr_c, r3
        orr     r0, r0, r2
        tst     r0, #1
        pop     {r1-r3, pc}
8:      movs    r0, #1                    @ (Z clear)
        pop     {r1-r3, pc}

@ (0.19) UpCallV. V3DRender (0.56+) makes OS_UpCall 6 (r1 = its poll word,
@ r2 = "V3DR") as a program's GPU wait is about to block in its SWI: a point
@ it has said is safe to re-enter. Serve the paged-in task's forwarded SWIs
@ there, sleeping (WFI) between doorbells, until the poll word is set or
@ 2 cs pass; then pass the UpCall on, unclaimed, so V3DRender's own wait
@ carries on as before. Not when nested in a serve, or in here already.
upc_h:  cmp     r0, #6
        movne   pc, lr
        push    {r3}
        movw    r3, #0x3356
        movt    r3, #0x5244
        cmp     r2, r3
        pop     {r3}
        movne   pc, lr
        push    {r0-r12, lr}
        mov     r11, r12
        mrs     r5, cpsr                  @ (put IRQs back as found)
        ldr     r0, [r11, #MW_UPCN]
        add     r0, r0, #1
        str     r0, [r11, #MW_UPCN]
        ldr     r0, [r11, #MW_SERVING]
        ldr     r2, [r11, #MW_INUPC]
        orrs    r0, r0, r2
        bne     9f
        tst     r1, #3
        bne     9f
        mov     r0, #1
        str     r0, [r11, #MW_INUPC]
        mov     r6, r1                    @ the poll word
        RDCNT    r7, r8       @ when we came in
        ldr     r9, [r11, #MW_TP2CS]      @ 2 cs of the counter
1:      ldr     r0, [r6]
        cmp     r0, #0
        bne     8f
        RDCNT    r0, r1
        sub     r0, r0, r7
        cmp     r0, r9
        bhs     8f
        ldr     r10, [r11, #MW_IRQS]      @ doorbells so far
        ldr     r4, [r11, #MW_SERVED]
        mov     r0, #1                    @ (0.20) not GPU waits that could
        str     r0, [r11, #MW_NOBLK]      @ block: they're left for the callback
        bl      serve
        mov     r0, #0
        str     r0, [r11, #MW_NOBLK]
        ldr     r0, [r11, #MW_SERVED]
        subs    r0, r0, r4
        beq     2f
        ldr     r1, [r11, #MW_UPCSRV]
        add     r1, r1, r0
        str     r1, [r11, #MW_UPCSRV]
        b       1b                        @ served some: look again
2:      cpsid   i                         @ nothing to do: sleep until the
        ldr     r0, [r6]                  @ next interrupt, unless the word
        cmp     r0, #0                    @ is set or a doorbell came since
        bne     3f                        @ serve looked
        ldr     r0, [r11, #MW_IRQS]
        cmp     r0, r10
        bne     3f
        dsb
        wfi
3:      cpsie   i                         @ (the interrupt is taken here)
        b       1b
8:      mov     r0, #0
        str     r0, [r11, #MW_INUPC]
        bl      addcb                     @ (0.21) anything left: the callback
        msr     cpsr_c, r5
9:      pop     {r0-r12, lr}
        mov     pc, lr

hub_cb: push    {r0-r12, lr}
        mov     r11, r12
        mov     r0, #0
        str     r0, [r11, #MW_CBPEND]
        ldr     r0, [r11, #MW_CBRUNS]
        add     r0, r0, #1
        str     r0, [r11, #MW_CBRUNS]
        bl      icb_check                 @ (b91)
        ldr     r0, [r11, #MW_INSRV]      @ (b92) inside a serve (a callback
        cmp     r0, #0                    @ run by a served SWI): serve only
        beq     1f                        @ notes it; the outer frame's copy
        bl      serve                     @ stays as it is
        pop     {r0-r12, pc}
1:      ldr     r0, [sp, #56+44]          @ (b118) the pc it interrupted: inside
        bl      usb_nest                  @ USBDriver's wait?
        add     r0, sp, #56               @ (b90) the frame guard: the kernel's
        add     r1, r11, #MW_CBF          @ frame above ours (process_callbacks'
        ldmia   r0!, {r2-r9}              @ r0-r6, r10, r11, r12, lr, then the
        stmia   r1!, {r2-r9}              @ program's pc, r10-r12) holds the
        ldmia   r0, {r2-r8}               @ interrupted program's r0-r6 and PSR
        stmia   r1, {r2-r8}               @ while we serve with IRQs on
        bl      serve
        add     r0, r11, #MW_CBF
        ldr     r0, [r0, #36]             @ (b127) a PSR that isn't user mode's:
        and     r1, r0, #0x1F             @ noted, never changed (UnixLib met one
        cmp     r1, #0x10                 @ once on an ARMX6: was it there before
        beq     2f                        @ us, or not?)
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_CBPV]
        ldr     r0, [sp, #56+36]
        str     r0, [r1, #EX_CBPA]
        ldr     r0, [sp, #56+44]
        str     r0, [r1, #EX_CBPC]
        ldr     r0, [r1, #EX_CBPN]
        add     r0, r0, #1
        str     r0, [r1, #EX_CBPN]
2:
        add     r0, r11, #MW_EXT          @ (b118)
        mov     r1, #0
        str     r1, [r0, #EX_USBN]
        bl      cbf_check
        pop     {r0-r12, pc}

@ (b118) USBDriver (the ROM's, 1.33) waits inside its own callback: when a
@ device comes or goes it resets ports and waits for transfers there, and
@ lets other callbacks run meanwhile, MWC's among them. A thread's file SWI
@ served then could need a USB disc, whose transfer needs USBDriver, which
@ can't go on until we return. So file SWIs stay on the list till it's done
@ (tick_h asks again); everything else is served as ever. The kernel's frame
@ gives the pc the callback interrupted: USBDriver's there and only there.
@ r0 = that pc -> EX_USBN. r11 = MW. Keeps every register.
usb_nest:
        push    {r0-r4, lr}
        add     r4, r11, #MW_EXT
        ldr     r1, [r11, #MW_SMPTK]      @ (a USBDriver loaded later: looked
        ldr     r2, [r4, #EX_USBT]        @ up again after 10 s)
        sub     r1, r1, r2
        cmp     r1, #500
        blhs    usb_find
        mov     r3, #0
        ldr     r1, [r4, #EX_USBLO]
        ldr     r2, [r4, #EX_USBHI]
        cmp     r1, #0
        beq     1f
        cmp     r0, r1
        blo     1f
        cmp     r0, r2
        movlo   r3, #1
1:      str     r3, [r4, #EX_USBN]
        pop     {r0-r4, pc}

@ Where USBDriver's code is (its size is in the word before it, as for any
@ module). r11 = MW. Keeps every register; no error.
usb_find:
        push    {r0-r6, lr}
        add     r6, r11, #MW_EXT
        ldr     r0, [r11, #MW_SMPTK]
        str     r0, [r6, #EX_USBT]
        mov     r0, #18
        adrl    r1, str_usbd
        swi     XOS_Module                @ -> r3 its code
        movvs   r3, #0
        str     r3, [r6, #EX_USBLO]
        cmp     r3, #0
        ldrne   r0, [r3, #-4]
        addne   r0, r0, r3
        moveq   r0, #0
        str     r0, [r6, #EX_USBHI]
        CLRV
        pop     {r0-r6, pc}

@ Is thread r4's forwarded SWI one of FileSwitch's (or one that runs a
@ command or loads a file)? Z set: yes. Corrupts r0.
isfile: ldr     r0, [r4, #T_SWI]
        cmn     r0, #1                    @ (a fault to refresh: no SWI)
        beq     1f
        bic     r0, r0, #0x20000
        cmp     r0, #0x05                 @ OS_CLI
        cmpne   r0, #0x1E                 @ OS_Module
        cmpne   r0, #0x29                 @ OS_FSControl
        bxeq    lr
        cmp     r0, #0x08                 @ OS_File, Args, BGet, BPut, GBPB, Find
        blo     1f
        cmp     r0, #0x0D
        bhi     1f
        cmp     r0, r0
        bx      lr
1:      cmp     lr, #0                    @ NE
        bx      lr

@ (b90) After serving: compare the 15 words above hub_cb's frame with the
@ copy taken before. A difference is a write into the kernel's frame by
@ something we served (or anything that ran meanwhile): count it, keep the
@ word, both values and the last SWI served, and put the word back.
@ r11 = MW; sp = hub_cb's frame (r0-r12, lr) less our lr. Keeps r0-r12.
@ (b91) If hub_irq took the program's registers at the interrupt this
@ callback returns from (same pc and PSR), compare them with what the
@ kernel now holds for it: r0-r6 and r10-r12 in its frame above ours, r7-r9
@ in our own push (the kernel and earlier callbacks keep them). Count, and
@ keep the last difference. r11 = MW, sp = hub_cb's frame less our lr.
@ Keeps r0-r12.
        .macro  ICBR n, src
        ldr     r0, [r3, #(\n * 4)]
        ldr     r1, \src
        cmp     r0, r1
        movne   r4, #\n
        blne    icb_bad
        .endm
icb_check:
        push    {r0-r6, lr}
        add     r3, r11, #MW_CBF
        add     r3, r3, #ICB
        ldr     r0, [r3, #ICB_OK-ICB]
        cmp     r0, #0
        ldreq   r0, [r3, #ICB_SEEN-ICB]
        addeq   r0, r0, #1
        streq   r0, [r3, #ICB_SEEN-ICB]
        beq     9f
        mov     r0, #0
        str     r0, [r3, #ICB_OK-ICB]
        add     r2, sp, #32+56            @ the kernel's frame
        add     r5, sp, #32               @ hub_cb's push (r0-r12)
        ldr     r0, [r2, #44]             @ its pc
        ldr     r1, [r3, #52]
        cmp     r0, r1
        bne     9f
        ldr     r0, [r2, #36]             @ its PSR
        ldr     r1, [r3, #56]
        cmp     r0, r1
        bne     9f
        ldr     r0, [r3, #ICB_N-ICB]
        add     r0, r0, #1
        str     r0, [r3, #ICB_N-ICB]
        ICBR    0, "[r2, #0]"
        ICBR    1, "[r2, #4]"
        ICBR    2, "[r2, #8]"
        ICBR    3, "[r2, #12]"
        ICBR    4, "[r2, #16]"
        ICBR    5, "[r2, #20]"
        ICBR    6, "[r2, #24]"
        ICBR    7, "[r5, #28]"
        ICBR    8, "[r5, #32]"
        ICBR    9, "[r5, #36]"
        ICBR    10, "[r2, #48]"
        ICBR    11, "[r2, #52]"
        ICBR    12, "[r2, #56]"
9:      pop     {r0-r6, pc}
@ r4 register, r0 value at the interrupt, r1 now, r3 the capture
icb_bad:
        str     r4, [r3, #ICB_REG-ICB]
        str     r0, [r3, #ICB_CAP-ICB]
        str     r1, [r3, #ICB_FND-ICB]
        add     r0, r3, #ICB_RN-ICB
        ldr     r1, [r0, r4, lsl #2]
        add     r1, r1, #1
        str     r1, [r0, r4, lsl #2]
        ldr     r0, [r3, #52]
        str     r0, [r3, #ICB_PC-ICB]
        ldr     r0, [r3, #ICB_BAD-ICB]
        add     r0, r0, #1
        str     r0, [r3, #ICB_BAD-ICB]
        bx      lr

@ (b92) Count a forwarded SWI that acts on the program core 0 runs rather
@ than on the thread that asked: OS_Control, OS_Exit, OS_SetEnv, OS_CallBack,
@ OS_SetCallBack, OS_ChangeEnvironment, OS_ExitAndDie, OS_LeaveOS. r12 =
@ T_SWI. Keeps every register and the flags.
riskchk:
        push    {r0-r2, lr}
        mrs     r2, apsr
        bic     r0, r12, #0x20000
        bic     r0, r0, #0xFF000000
        adr     r1, risk_tab
1:      ldrb    lr, [r1], #1
        cmp     lr, #0
        beq     9f
        cmp     lr, r0
        bne     1b
        ldr     r1, [r11, #MW_RISKN]
        add     r1, r1, #1
        str     r1, [r11, #MW_RISKN]
        str     r12, [r11, #MW_RISKS]
9:      msr     apsr_nzcvq, r2
        pop     {r0-r2, pc}
risk_tab: .byte 0x0F, 0x11, 0x12, 0x15, 0x1B, 0x40, 0x50, 0x7C, 0
        .balign 4

cbf_check:
        push    {r0-r6, lr}
        add     r0, sp, #32+56            @ (our 8 words, then hub_cb's 14)
        add     r1, r11, #MW_CBF
        ldr     r2, [r0, #36]
        str     r2, [r1, #CBF_PSR]
        ldr     r2, [r1, #CBF_N]
        add     r2, r2, #1
        str     r2, [r1, #CBF_N]
        mov     r2, #0
1:      ldr     r3, [r0, r2, lsl #2]
        ldr     r4, [r1, r2, lsl #2]
        cmp     r3, r4
        beq     2f
        str     r2, [r1, #CBF_W]
        str     r4, [r1, #CBF_OLD]
        str     r3, [r1, #CBF_NEW]
        ldr     r5, [r11, #MW_LSWI]
        str     r5, [r1, #CBF_SWI]
        ldr     r5, [r1, #CBF_BAD]
        add     r5, r5, #1
        str     r5, [r1, #CBF_BAD]
        str     r4, [r0, r2, lsl #2]      @ put it back
2:      add     r2, r2, #1
        cmp     r2, #15
        blo     1b
        pop     {r0-r6, pc}

@ (0.35) serve's state is in MW, so it must not run inside itself (a
@ callback while a served SWI drops to user mode, say): note it and ask
@ again when the outer one ends.
serve:  push    {r0, lr}
        ldr     r0, [r11, #MW_INSRV]      @ (0.36) the outer serve's sp: nested
        cmp     r0, #0                    @ only if we're deeper on the same
        beq     1f                        @ stack. A served SWI that never came
        cmp     sp, r0                    @ back (the task ended inside it)
        bhs     2f                        @ leaves a stale mark: ignore it
        mov     r0, #1
        str     r0, [r11, #MW_CBAGAIN]
        b       9f
1:      ldr     r0, [r11, #MW_TASKNEW]    @ (b130)
        cmp     r0, #0
        blne    free_dead
        str     sp, [r11, #MW_INSRV]
        bl      serve_body
        mov     r0, #0
        str     r0, [r11, #MW_INSRV]
        ldr     r0, [r11, #MW_CBAGAIN]
        cmp     r0, #0
        movne   r0, #0
        strne   r0, [r11, #MW_CBAGAIN]
        blne    addcb
9:      pop     {r0, pc}
2:      bl      orphans                   @ (b130) and its thread may be waiting
        b       1b

@ (b130) The serve that was running seems never to have come back (its mark is
@ stale), and none is running now. A plain program's thread in state 7 (core 0
@ running its SWI) would then wait for ever: it counted as live, so MWC
@ couldn't be replaced and the clock cap stayed on. End it, and note its task
@ (TK_DEAD). Plain programs only: TaskWindow puts the SVC stack away in the
@ middle of a SWI and brings it back later, so for a program in one the SWI
@ may only be waiting. (A Wimp task that ends is seen by s_closedown.)
@ SVC mode. Keeps every register.
orphans:
        push    {r0-r10, r12, lr}
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     9f
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r9, [r11, #MW_THREADS]
1:      cmp     r9, #0
        beq     3f
        ldr     r0, [r9, #T_STATE]
        cmp     r0, #7
        bne     2f
        ldr     r1, [r9, #T_TASK]
        ldr     r0, [r1, #TK_PLAIN]
        cmp     r0, #0
        beq     2f
        ldr     r0, [r1, #TK_WIMP]
        cmp     r0, #0
        bne     2f
        mov     r0, #1
        str     r0, [r1, #TK_DEAD]
        str     r0, [r11, #MW_ANYDEAD]
        ldr     r0, [r11, #MW_SERVING]    @ its marks go too (not a GPU wait's
        cmp     r0, r9                    @ that's beginning: upc_h's)
        moveq   r0, #0
        streq   r0, [r11, #MW_SERVING]
        streq   r0, [r11, #MW_PRBON]
        streq   r0, [r11, #MW_PRBANY]
        mov     r0, r9
        mov     r1, #4
        WCALL   IMG_REAP
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_ORPHN]
        add     r0, r0, #1
        str     r0, [r1, #EX_ORPHN]
2:      ldr     r9, [r9, #T_LINK]
        b       1b
3:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
9:      pop     {r0-r10, r12, pc}

@ (b130) In a callback, before a new program runs (MW_TASKNEW): free the
@ records of plain programs that ended inside a
@ served SWI (TK_DEAD), whose exit handler has gone, and a program has started
@ since (TK_NEW). Their other threads would go on in memory that's the next
@ program's now. Keeps every register.
free_dead:
        push    {r0-r4, r12, lr}
        mov     r0, #0
        str     r0, [r11, #MW_TASKNEW]
1:      bl      env_task
        mov     r3, r0
        mov     r2, #0                    @ (any left?)
        ldr     r4, [r11, #MW_TASKS]
2:      cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #TK_DEAD]
        orr     r2, r2, r0
        cmp     r3, #0
        bne     3f
        cmp     r0, #1
        bne     3f
        ldr     r1, [r4, #TK_NEW]
        cmp     r1, #1
        bne     3f
        ldr     r1, [r4, #TK_WIMP]
        cmp     r1, #0
        bne     3f
        mov     r0, #2                    @ (once: if a core doesn't let go it
        str     r0, [r4, #TK_DEAD]        @ stays, till get_task looks)
        mov     r0, r4
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        b       1b
3:      ldr     r4, [r4, #TK_NEXT]
        b       2b
9:      str     r2, [r11, #MW_ANYDEAD]
        CLRV
        pop     {r0-r4, r12, pc}

@ (0.46) Which file handles that forwarded SWIs asked about are on a local
@ disc filing system now: MW_FHOK for this serve (isfree serves OS_GBPB,
@ OS_BGet/BPut and OS_Args on them in any task's turn). FileSwitch says
@ each time (OS_Args 254), so a handle closed and reused for a pipe, a
@ device or a network file is seen; a handle not open any more is
@ forgotten. Filing systems by name (OS_FSControl 33), kept in MW_FSOK.
fh_check:
        push    {r4-r9, lr}
        bl      fh_forget
        mov     r4, #1                    @ handle
1:      cmp     r4, #256
        bhs     9f
        lsr     r5, r4, #5
        add     r5, r11, r5, lsl #2
        ldr     r6, [r5, #MW_FHREQ]
        and     r0, r4, #31
        lsrs    r7, r6, r0                @ (0.47) none asked for in the rest
        addeq   r4, r4, #32               @ of this word: on to the next
        biceq   r4, r4, #31
        beq     1b
        mov     r7, #1
        lsl     r7, r7, r0
        tst     r6, r7
        beq     8f
        mov     r0, #254
        mov     r1, r4
        swi     0x20009                   @ XOS_Args 254: the stream's info
        bvs     6f
        tst     r0, #0x800                @ unallocated
        bne     6f
        and     r8, r2, #0xFF             @ its filing system
        cmp     r8, #0
        beq     6f
        add     r9, r11, r8
        add     r9, r9, #MW_FSOK
        ldrb    r0, [r9]
        cmp     r0, #0
        bne     3f
        mov     r0, r8
        bl      fs_local                  @ -> r0 1 or 2
        strb    r0, [r9]
3:      cmp     r0, #1
        bne     8f
        ldr     r0, [r5, #MW_FHOK]        @ a local disc: served in any turn
        orr     r0, r0, r7
        str     r0, [r5, #MW_FHOK]
        b       8f
6:      bic     r6, r6, r7                @ not open: forget it
        str     r6, [r5, #MW_FHREQ]
8:      add     r4, r4, #1
        b       1b
9:      pop     {r4-r9, pc}

@ (0.46) No handle known to be on a local disc (an OS_Find was served).
fh_forget:
        push    {r0-r1, lr}
        add     r0, r11, #MW_FHOK
        mov     r1, #0
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0], #4
        str     r1, [r0]
        pop     {r0-r1, pc}

@ (0.46) Filing system r0 a local disc? -> r0 1 yes, 2 no. By name.
fs_local:
        push    {r1-r6, lr}
        sub     sp, sp, #32
        mov     r1, r0
        mov     r0, #33
        mov     r2, sp
        mov     r3, #32
        mov     r4, #0
        strb    r4, [sp]
        swi     0x20029                   @ XOS_FSControl 33: number to name
        movvs   r0, #2
        bvs     9f
        adr     r4, fs_names
1:      ldrb    r0, [r4]
        cmp     r0, #0
        moveq   r0, #2                    @ end of the list: no
        beq     9f
        mov     r5, sp
        mov     r6, r4
2:      ldrb    r0, [r5], #1
        ldrb    r1, [r6], #1
        sub     r2, r0, #'A'              @ (0.47) letters in either case
        cmp     r2, #25
        orrls   r0, r0, #0x20
        sub     r2, r1, #'A'
        cmp     r2, #25
        orrls   r1, r1, #0x20
        cmp     r0, r1
        bne     3f
        cmp     r0, #0
        bne     2b
        mov     r0, #1                    @ the same: yes
        b       9f
3:      ldrb    r0, [r4], #1              @ the next name
        cmp     r0, #0
        bne     3b
        b       1b
9:      add     sp, sp, #32
        pop     {r1-r6, pc}
fs_names:
        .asciz  "SDFS"
        .asciz  "ADFS"
        .asciz  "SCSI"
        .asciz  "SCSIFS"
        .asciz  "RAM"
        .asciz  "RAMFS"
        .asciz  "IXFS"
        .asciz  "HostFS"
        .asciz  "FAT32"
        .asciz  "FAT32FS"
        .asciz  "DOSFS"
        .byte   0
        .balign 4

@ Run the SWIs of every thread of the task paged in now, one at a time.
serve_body:
        push    {r4-r10, lr}
        ldr     r0, [r11, #MW_MOVEDP]     @ (b85) a slot change seen in a
        cmp     r0, #0                    @ service call while &8000 wasn't
        beq     .Lmv1                     @ mapped: check it here, where
        mov     r0, #0                    @ mapping it is safe
        str     r0, [r11, #MW_MOVEDP]
        bl      cur_idt
        bl      refresh_if_changed
.Lmv1:
        ldr     r0, [r11, #MW_FHNEED]     @ (b82) handles checked (OS_Args
        cmp     r0, #0                    @ 254 each) only for 64 serves after
        subne   r0, r0, #1                @ another task's file SWI asked; else
        strne   r0, [r11, #MW_FHNEED]     @ just none known (0.46)
        bleq    fh_forget
        blne    fh_check
        bl      v3d_check                 @ (0.31)
        ldr     r5, [r11, #MW_SRVGEN]     @ (0.21)
        add     r5, r5, #1
        str     r5, [r11, #MW_SRVGEN]
        mov     r5, #0                    @ anything served?
        RDCNT    r0, r1       @ (level 8) this callback starts now;
        str     r0, [r11, #MW_SRVST]      @ a new 10 ms window?
        ldr     r2, [r11, #MW_C0WT]       @ (b77) straight from MWC_Core0Wait:
        sub     r2, r0, r2                @ core 0's task is only waiting for
        ldr     r3, [r11, #MW_TPCS]       @ its threads, so no 40% limit:
        cmp     r2, r3                    @ pausing would only slow it down.
        movhs   r2, #0                    @ (b81: within 10 ms, not 1, of the
        bhs     .Lsf1                     @ wait, and the task paged in now is
        push    {r0, r1}                  @ the one that waited)
        bl      cur_idt
        ldr     r2, [r11, #MW_C0WID]
        cmp     r0, r2
        pop     {r0, r1}
        moveq   r2, #1
        movne   r2, #0
.Lsf1:  str     r2, [r11, #MW_SRVFREE]
        cmp     r2, #0
        ldrne   r3, [r11, #MW_FREEN]
        addne   r3, r3, #1
        strne   r3, [r11, #MW_FREEN]
        ldr     r1, [r11, #MW_WINST]
        sub     r2, r0, r1
        ldr     r3, [r11, #MW_TPCS]
        cmp     r2, r3
        strhs   r0, [r11, #MW_WINST]
        movhs   r1, #0
        strhs   r1, [r11, #MW_WINUSE]
        bl      fill_wimp                 @ (0.22)
        bl      overbudget                @ already used up: pause at once
        bhs     8f
1:      ldr     r10, [r11, #MW_SC]
        bl      cur_idt
        mov     r7, r0
        cmp     r7, #0
        beq     9f
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r4, [r10, #SC_FWDHEAD]
2:      cmp     r4, #0
        beq     5f
        add     r1, r11, #MW_EXT          @ (b118) inside USBDriver's wait: no
        ldr     r0, [r1, #EX_USBN]        @ file SWIs, they wait for a tick
        cmp     r0, #0
        beq     37f
        bl      isfile
        bne     37f
        mov     r0, #1
        str     r0, [r1, #EX_USBHELD]
        ldr     r0, [r1, #EX_USBHC]
        add     r0, r0, #1
        str     r0, [r1, #EX_USBHC]
        b       34f
37:     ldr     r0, [r4, #T_TASK]
        ldr     r0, [r0, #TK_ID]
        cmp     r0, r7
        beq     3f
        bl      isfree                    @ (0.44) another task's thread whose
        bne     36f                       @ SWI needs no Wimp context: now
        ldr     r0, [r11, #MW_ANYT]
        add     r0, r0, #1
        str     r0, [r11, #MW_ANYT]
        b       31f
36:     ldr     r0, [r11, #MW_ANYPRB]     @ (0.28) another task's thread: a GPU
        cmp     r0, #0                    @ wait whose memory is all outside
        beq     34f                       @ the application slot can be tried
        cmp     r0, #2                    @ (0.31) auto: only with V3DRender 0.59+
        ldreq   r0, [r11, #MW_V3DOK]
        cmpeq   r0, #0
        beq     34f
        bl      isany                     @ with timeout 0 now, once a tick
        bne     34f
        ldr     r0, [r4, #T_ANYG]
        ldr     r1, [r11, #MW_SMPTK]
        cmp     r0, r1
        beq     34f
        str     r1, [r4, #T_ANYG]
        mov     r0, #1
        str     r0, [r11, #MW_PRBON]
        str     r0, [r11, #MW_PRBANY]
        b       31f
34:     ldr     r4, [r4, #T_NEXT]
        b       2b
3:      ldr     r0, [r11, #MW_NOBLK]      @ (0.20) inside a GPU wait: not a
        cmp     r0, #0                    @ forwarded GPU wait that could block
        beq     31f
        bl      isblk
        bne     31f
        ldr     r0, [r11, #MW_PRBOK]      @ (0.21) a WAIT_BO or SYNCOBJ_WAIT:
        cmp     r0, #0                    @ try it with timeout 0 first, once
        beq     32f                       @ in this serve
        ldr     r0, [r4, #T_PRBG]
        ldr     r1, [r11, #MW_SRVGEN]
        cmp     r0, r1
        beq     32f
        mov     r0, #1
        str     r0, [r11, #MW_PRBON]
        b       31f
32:     ldr     r0, [r11, #MW_UPCSKIP]
        add     r0, r0, #1
        str     r0, [r11, #MW_UPCSKIP]
        ldr     r4, [r4, #T_NEXT]
        b       2b
31:     ldr     r0, [r11, #MW_NOBLK]      @ (0.24) log what's served inside
        cmp     r0, #0                    @ a GPU wait: SWI and r1
        beq     33f
        ldr     r0, [r11, #MW_INLOGN]
        and     r1, r0, #7
        add     r0, r0, #1
        str     r0, [r11, #MW_INLOGN]
        add     r1, r11, r1, lsl #3
        add     r1, r1, #MW_INLOG-1024
        add     r1, r1, #1024
        ldr     r0, [r4, #T_SWI]
        str     r0, [r1]
        ldr     r0, [r4, #T_CTX+4]
        str     r0, [r1, #4]
33:     mov     r0, r4
        WCALL   IMG_UFWD
        mov     r0, #7
        str     r0, [r4, #T_STATE]
5:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        cmp     r4, #0
        beq     9f
        RDCNT    r0, r1       @ (0.16) how long it waited for core 0
        str     r0, [r11, #MW_SVT0]
        ldr     r1, [r4, #T_FWDT]
        sub     r0, r0, r1
        bl      ticks_us
        bl      latrec
        str     r4, [r11, #MW_SERVING]
        ldr     r12, [r4, #T_SWI]
        str     r12, [r11, #MW_LSWI]      @ (b90) for the frame guard
        bl      riskchk                   @ (b92)
        cmn     r12, #1                   @ (0.15) a translation fault: refresh only
        beq     20f
        mov     r0, #0
        str     r0, [r4, #T_RTRY]
        bic     r0, r12, #0x20000         @ (b124) the whole form of
        cmp     r0, #0x6E                 @ OS_SynchroniseCodeAreas: every core's
        beq     23f                       @ L1 cleaned, then the instruction side
        ldr     r0, [r11, #MW_PRBON]      @ (0.21) a probe: keep the thread's
        cmp     r0, #0                    @ registers and the timeout, and ask
        beq     40f                       @ with timeout 0
        add     r0, r4, #T_CTX
        movw    r1, #MW_PRBR
        add     r1, r11, r1
        mov     r2, #10
42:     ldr     r3, [r0], #4
        str     r3, [r1], #4
        subs    r2, r2, #1
        bne     42b
        ldr     r3, [r4, #T_CTX+64]
        str     r3, [r1]
        ldr     r0, [r4, #T_CTX+8]
        ldr     r1, [r0, #8]
        str     r1, [r11, #MW_PRBT]
        ldr     r1, [r0, #12]
        str     r1, [r11, #MW_PRBT+4]
        mov     r1, #0
        str     r1, [r0, #8]
        str     r1, [r0, #12]
40:     push    {r4, r11}
        add     r10, r4, #T_CTX
        ldr     r0, [r10, #64]            @ (b118) the thread's own flags in (V
        bic     r0, r0, #0x10000000       @ clear), so a SWI that leaves C alone
        msr     cpsr_f, r0                @ gives back the thread's
        ldm     r10, {r0-r9}
        swi     XOS_CallASWIR12
        ldr     r10, [sp]
        add     r10, r10, #T_CTX
        blvs    err_own                   @ (b129) before another error goes in its place
        stm     r10, {r0-r9}
        ldr     r1, [r10, #64]
        bic     r1, r1, #0x30000000
        orrvs   r1, r1, #0x10000000       @ V, as the SWI returned
        orrcs   r1, r1, #0x20000000       @ (b118) and C: OS_BGet's end of file,
                                          @ OS_ReadC's Escape, OS_Byte's results
        str     r1, [r10, #64]
        pop     {r4, r11}
        ldr     r0, [r11, #MW_PRBON]      @ (0.21) after a probe: the timeout
        cmp     r0, #0                    @ back; if it wasn't done (-ETIME),
        beq     49f                       @ the thread back as it was, on the
        mov     r0, #0                    @ queue for the callback
        str     r0, [r11, #MW_PRBON]
        ldr     r0, [r11, #MW_PRBR+8]
        ldr     r1, [r11, #MW_PRBT]
        str     r1, [r0, #8]
        ldr     r1, [r11, #MW_PRBT+4]
        str     r1, [r0, #12]
        ldr     r0, [r4, #T_CTX]
        cmn     r0, #62
        bne     48f
        ldr     r1, [r4, #T_FLAGS]
        tst     r1, #1
        bne     48f
        movw    r0, #MW_PRBR
        add     r0, r11, r0
        add     r1, r4, #T_CTX
        mov     r2, #10
43:     ldr     r3, [r0], #4
        str     r3, [r1], #4
        subs    r2, r2, #1
        bne     43b
        ldr     r3, [r0]
        str     r3, [r4, #T_CTX+64]
        ldr     r0, [r11, #MW_SRVGEN]
        str     r0, [r4, #T_PRBG]
        ldr     r0, [r11, #MW_PRBD]
        add     r0, r0, #1
        str     r0, [r11, #MW_PRBD]
        mov     r0, #0
        str     r0, [r11, #MW_SERVING]
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        mov     r0, #6
        str     r0, [r4, #T_STATE]
        mov     r0, #0
        str     r0, [r4, #T_NEXT]
        ldr     r2, [r10, #SC_FWDTAIL]
        cmp     r2, #0
        streq   r4, [r10, #SC_FWDHEAD]
        strne   r4, [r2, #T_NEXT]
        str     r4, [r10, #SC_FWDTAIL]
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        ldr     r0, [r11, #MW_PRBANY]     @ (0.28) another task's: it waits for
        cmp     r0, #0                    @ its own task's turn (or the next tick)
        mov     r0, #0
        str     r0, [r11, #MW_PRBANY]
        ldrne   r0, [r11, #MW_ANYN]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_ANYN]
        bne     1b
        bl      addcb                     @ (served when core 0 is back in user mode)
        b       1b
48:     ldr     r0, [r11, #MW_PRBN]
        add     r0, r0, #1
        str     r0, [r11, #MW_PRBN]
49:     RDCNT    r0, r1       @ (0.16) how long core 0 ran it
        ldr     r1, [r11, #MW_SVT0]
        sub     r0, r0, r1
        bl      ticks_us
        ldr     r1, [r11, #MW_SRVSUM]
        add     r1, r1, r0
        str     r1, [r11, #MW_SRVSUM]
        ldr     r1, [r11, #MW_SRVMAX]
        cmp     r0, r1
        strhi   r0, [r11, #MW_SRVMAX]
        ldrhi   r1, [r4, #T_SWI]
        strhi   r1, [r11, #MW_SRVMAXN]
        bl      swirec                    @ (0.40) r0 = core-0 µs
        ldr     r0, [r4, #T_SWI]          @ (0.46) OS_Find (opens or closes
        bic     r0, r0, #0x20000          @ handles): the handles checked
        cmp     r0, #0x0D                 @ this time aren't known now
        bleq    fh_forget
        ldr     r0, [r4, #T_SWI]          @ (0.15) a SWI that can change the slot?
        bic     r0, r0, #0x20000          @ Then refresh the task's table now,
        movw    r1, #0x00EC               @ before the thread runs again (it
        movt    r1, #0x0004               @ was done only after the whole
        cmp     r0, r1                    @ callback, by when the thread
        cmpne   r0, #0x40                 @ could have used the new memory)
        cmpne   r0, #0x2A
        beq     22f
        cmp     r0, #0x66                 @ (0.45) OS_DynamicArea (PMP pages
        bne     21f                       @ mapped or unmapped): no worker may
        dsb     ish                       @ keep a stale translation (the OS's
        mov     r0, #0                    @ own maintenance may be core 0's only)
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        dsb     ish
        isb
        b       21f
22:     dsb     ish                       @ (0.45, as for 0x66)
        mov     r0, #0
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS
        dsb     ish
        isb
        ldr     r6, [r11, #MW_CAPTURES]
        bl      refresh_if_changed
        ldr     r0, [r11, #MW_CAPTURES]
        cmp     r0, r6
        ldrne   r0, [r11, #MW_SLOTSV]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_SLOTSV]
        b       21f
23:     mov     r6, #3                    @ (b124) (a core slow to answer: again)
24:     bl      l1_all
        bvc     25f
        subs    r6, r6, #1
        bne     24b
25:     mov     r0, #0
        dsb     ish
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb     ish
        isb
        ldr     r0, [r4, #T_CTX+64]
        bic     r0, r0, #0x10000000       @ V clear, registers kept
        str     r0, [r4, #T_CTX+64]
        b       21f
20:     ldr     r0, [r11, #MW_RFLT]
        add     r0, r0, #1
        str     r0, [r11, #MW_RFLT]
        ldr     r6, [r11, #MW_CAPTURES]
        bl      refresh_if_changed
        ldr     r0, [r11, #MW_CAPTURES]
        cmp     r0, r6
        ldrne   r0, [r11, #MW_RFLTN]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_RFLTN]
21:     ldr     r0, [r11, #MW_PRBANY]     @ (0.28)
        cmp     r0, #0
        mov     r0, #0
        str     r0, [r11, #MW_PRBANY]
        ldrne   r0, [r11, #MW_ANYOK]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_ANYOK]
        mov     r0, #0
        str     r0, [r11, #MW_SERVING]
        ldr     r0, [r11, #MW_SERVED]
        add     r0, r0, #1
        str     r0, [r11, #MW_SERVED]
        mov     r5, #1
        ldr     r10, [r11, #MW_SC]        @ back on the run queue (or reaped)
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r0, [r4, #T_FLAGS]
        tst     r0, #1
        beq     6f
        mov     r0, r4
        mov     r1, #4
        push    {r5}                      @ (0.35) sc_reap/sc_wake corrupt r4-r6:
        WCALL   IMG_REAP                  @ keep "served something"
        pop     {r5}
        b       7f
6:      mov     r0, #0
        str     r0, [r4, #T_STATE]
        mov     r0, r4
        WCALL   IMG_PUSH
7:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
        bl      overbudget                @ (level 8) over budget? Let core 0's
        blo     1b                        @ own code run until the next tick
8:      bl      defer                     @ (b119) even with nothing waiting now:
@ the thread just served asks again within microseconds, and after a SWI of
@ over 10 ms the window has passed, so its next was served at once and core 0's
@ own code never ran (256 KB reads on a worker: the desktop stopped).
9:      RDCNT    r0, r1       @ (level 8) charge this callback to
        ldr     r1, [r11, #MW_SRVST]      @ the window
        sub     r0, r0, r1
        ldr     r1, [r11, #MW_TOVH]
        add     r0, r0, r1
        ldr     r1, [r11, #MW_WINUSE]
        add     r1, r1, r0
        str     r1, [r11, #MW_WINUSE]
        cmp     r5, #0
        blne    refresh_if_changed
        pop     {r4-r10, pc}
        .ltorg

@ (b129, from Strada) A forwarded SWI failed: r0 = its error, r10 = the thread's
@ T_CTX, still with the registers it called with. A module (or the kernel) has
@ one error block, or a few, and core 0 can put another error there before the
@ thread has read this one. So it's copied, now, to a block of the thread's own,
@ and r0 changed to that. Left as they are: a block the program passed in
@ (OS_GenerateError and MessageTrans_ErrorLookup give it back), application
@ memory, one of the thread's own already, and an address that can't be read.
@ The thread's last four errors stay good, until it's freed. IRQs off for the
@ copy (at most 256 bytes). Keeps r1-r12 and the flags.
err_own:
        push    {r1-r9, lr}
        mrs     r9, apsr
        cmp     r0, #0x20000000
        blo     9f
        mov     r2, #0
1:      ldr     r3, [r10, r2, lsl #2]
        cmp     r3, r0
        beq     9f
        add     r2, r2, #1
        cmp     r2, #10
        blo     1b
        add     r4, r10, #T_EBUF-T_CTX
        sub     r3, r0, r4
        cmp     r3, #T_EN*T_ESIZE
        blo     9f
        ldr     r2, [r10, #T_ENEXT-T_CTX]
        add     r4, r4, r2, lsl #8        @ (T_ESIZE)
        mov     r1, #0                    @ bytes done
        mov     r5, r0
        mrs     r8, cpsr
        cpsid   i
        b       3f
2:      tst     r5, #0xFF                 @ a new page?
        bne     4f
        tst     r5, #0xF00
        bne     4f
3:      mcr     p15, 0, r5, c7, c8, 0     @ ATS1CPR
        isb
        mrc     p15, 0, r3, c7, c4, 0     @ PAR
        tst     r3, #1
        bne     5f
4:      ldrb    r3, [r5], #1
        strb    r3, [r4, r1]
        add     r1, r1, #1
        cmp     r1, #4                    @ the number, then the text
        bls     2b
        cmp     r3, #0
        beq     6f
        cmp     r1, #T_ESIZE-1
        blo     2b
5:      cmp     r1, #4                    @ not even the number there: as it was
        blo     7f
        mov     r3, #0
        strb    r3, [r4, r1]
6:      mov     r0, r4
        add     r2, r2, #1
        and     r2, r2, #T_EN-1
        str     r2, [r10, #T_ENEXT-T_CTX]
7:      msr     cpsr_c, r8
9:      msr     apsr_nzcvq, r9
        pop     {r1-r9, pc}

@ (level 8) Flags HS if this window's serving (so far, plus this callback's
@ time) has reached SERVE_PCT % of 10 ms (freq / (10000 / PCT) ticks).
@ Corrupts r0-r3.
overbudget:
        ldr     r0, [r11, #MW_SRVFREE]    @ (b77) no limit (LO)
        cmp     r0, #0
        cmpne   r0, #2
        bxne    lr
        RDCNT    r0, r1
        ldr     r1, [r11, #MW_SRVST]
        sub     r0, r0, r1
        ldr     r1, [r11, #MW_WINUSE]
        add     r0, r0, r1
        ldr     r1, [r11, #MW_TBUD]
        cmp     r0, r1
        bx      lr

@ (0.16) r0 counter ticks -> r0 µs. Keeps r1-r12.
ticks_us:
        push    {r1, r2}
        T2US    r0, r0, r1, r11
        cmp     r1, #0                    @ (b65) flags as before b61: Z, N, V
        pop     {r1, r2}                  @ clear, C set (a caller after a
        bx      lr                        @ failed X SWI relied on V clear)

@ (0.40) Add a served SWI to the table: r0 its core-0 µs, MW_LASTW its
@ wait, r4 the thread. 32 entries, found by SWI number (X bit ignored); a
@ full table adds to MW_STABO. Keeps all.
swirec: push    {r0-r6, lr}
        mov     r5, r0
        ldr     r6, [r11, #MW_LASTW]
        ldr     r0, [r4, #T_SWI]
        bic     r0, r0, #0x20000
        add     r1, r11, #MW_STAB
        mov     r2, #32
1:      ldr     r3, [r1, #4]
        cmp     r3, #0
        beq     3f
        ldr     r3, [r1]
        cmp     r3, r0
        beq     4f
        add     r1, r1, #16
        subs    r2, r2, #1
        bne     1b
        add     r1, r11, #MW_STABO
        b       4f
3:      str     r0, [r1]
4:      ldr     r3, [r1, #4]
        add     r3, r3, #1
        str     r3, [r1, #4]
        ldr     r3, [r1, #8]
        add     r3, r3, r6
        str     r3, [r1, #8]
        ldr     r3, [r1, #12]
        add     r3, r3, r5
        str     r3, [r1, #12]
        add     r2, r11, #MW_STAB         @ (0.46b) this SWI's longest wait,
        subs    r2, r1, r2                @ and who called it (not for the
        bmi     9f                        @ table-full line)
        lsr     r2, r2, #4
        add     r2, r2, r2, lsl #1        @ x3 words
        add     r2, r11, r2, lsl #2
        add     r2, r2, #MW_SLONG
        ldr     r3, [r2]
        cmp     r6, r3
        bls     9f
        str     r6, [r2]
        ldr     r3, [r4, #T_CTX+60]
        str     r3, [r2, #4]
        ldr     r3, [r4, #T_CTX+56]
        str     r3, [r2, #8]
9:      pop     {r0-r6, pc}

@ (0.40) *MWCInfo: the SWI table, largest wait + core-0 time first (12 at
@ most), with names. Keeps r4-r12.
info_swis:
        push    {r4-r9, lr}
        PS      "  SWIs sent to core 0, most costly first (since load or *MWCInfo reset):"
        bl      pnl
        mov     r9, #0                    @ entries printed (bit mask)
        mov     r8, #12
1:      add     r4, r11, #MW_STAB
        mov     r5, #0                    @ index
        mov     r6, #0                    @ best total
        mvn     r7, #0                    @ best index
2:      ldr     r0, [r4, #4]
        cmp     r0, #0
        beq     3f
        mov     r1, #1
        tst     r9, r1, lsl r5
        bne     3f
        ldr     r0, [r4, #8]
        ldr     r1, [r4, #12]
        add     r0, r0, r1
        cmp     r0, r6
        movhs   r6, r0
        movhs   r7, r5
3:      add     r4, r4, #16
        add     r5, r5, #1
        cmp     r5, #32
        blo     2b
        cmn     r7, #1
        beq     8f
        mov     r1, #1
        orr     r9, r9, r1, lsl r7
        add     r4, r11, #MW_STAB
        add     r4, r4, r7, lsl #4
        PS      "    &"
        ldr     r0, [r4]
        bl      phex
        PS      " "
        ldr     r0, [r4]
        add     r1, r11, #MW_BUF
        mov     r2, #64
        swi     XOS_SWINumberToString
        addvc   r0, r11, #MW_BUF
        swivc   XOS_Write0
        CLRV
        PS      ": "
        ldr     r0, [r4, #4]
        bl      pdec
        PS      " calls, waited "
        ldr     r0, [r4, #8]
        bl      pdec
        PS      " us, core 0 ran them "
        ldr     r0, [r4, #12]
        bl      pdec
        PS      " us; longest "           @ (0.46b)
        add     r4, r7, r7, lsl #1
        add     r4, r11, r4, lsl #2
        add     r4, r4, #MW_SLONG
        ldr     r0, [r4]
        bl      pdec
        PS      " us, from pc &"
        ldr     r0, [r4, #4]
        bl      phex
        PS      " lr &"
        ldr     r0, [r4, #8]
        bl      phex
        bl      pnl
        subs    r8, r8, #1
        bne     1b
8:      add     r4, r11, #MW_STABO
        ldr     r0, [r4, #4]
        cmp     r0, #0
        beq     9f
        PS      "    (table full) others: "
        bl      pdec
        PS      " calls, waited "
        ldr     r0, [r4, #8]
        bl      pdec
        PS      " us, core 0 ran them "
        ldr     r0, [r4, #12]
        bl      pdec
        PS      " us"
        bl      pnl
9:      pop     {r4-r9, pc}

@ (0.16) Record a forwarded SWI's wait: r0 µs, r4 the thread. Keeps all.
latrec: push    {r0, r1, lr}
        str     r0, [r11, #MW_LASTW]      @ (0.40) for swirec
        ldr     r1, [r11, #MW_LATN]
        add     r1, r1, #1
        str     r1, [r11, #MW_LATN]
        ldr     r1, [r11, #MW_LATSUM]
        add     r1, r1, r0
        str     r1, [r11, #MW_LATSUM]
        ldr     r1, [r11, #MW_LATMAX]
        cmp     r0, r1
        strhi   r0, [r11, #MW_LATMAX]
        ldrhi   r1, [r4, #T_SWI]
        strhi   r1, [r11, #MW_LATMAXN]
        ldrhi   r1, [r4, #T_CTX+60]       @ (0.46a) who called it
        strhi   r1, [r11, #MW_LATMAXPC]
        ldrhi   r1, [r4, #T_CTX+56]
        strhi   r1, [r11, #MW_LATMAXLR]
        cmp     r0, #10
        ldrlo   r1, [r11, #MW_LATB0]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB0]
        blo     9f
        cmp     r0, #100
        ldrlo   r1, [r11, #MW_LATB1]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB1]
        blo     9f
        cmp     r0, #1000
        ldrlo   r1, [r11, #MW_LATB2]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB2]
        blo     9f
        movw    r1, #10000
        cmp     r0, r1
        ldrlo   r1, [r11, #MW_LATB3]
        addlo   r1, r1, #1
        strlo   r1, [r11, #MW_LATB3]
        blo     9f
        ldr     r1, [r11, #MW_LATB4]
        add     r1, r1, #1
        str     r1, [r11, #MW_LATB4]
9:      pop     {r0, r1, pc}

@ (level 8) Pause serving until the next centisecond tick. SVC mode, r11 = MW.
@ Corrupts r0-r2.
@ (b119) Core 0's own code then has a rest from us, from now: at least a
@ quarter of the time this callback served, 2.5 ms or more, 10 at most.
defer:  push    {r3, lr}
        ldr     r0, [r11, #MW_DEFER]
        cmp     r0, #0
        popne   {r3, pc}
        RDCNT   r0, r1
        ldr     r1, [r11, #MW_SRVST]
        sub     r1, r0, r1
        add     r2, r11, #MW_EXT
        str     r0, [r2, #EX_RESTT]
        mov     r0, #0
        str     r0, [r2, #EX_RTASK]
        ldr     r3, [r11, #MW_TPCS]
        lsr     r1, r1, #2
        cmp     r1, r3
        movhi   r1, r3
        cmp     r1, r3, lsr #2
        movlo   r1, r3, lsr #2
        str     r1, [r2, #EX_RESTN]
        mov     r0, #1
        str     r0, [r11, #MW_DEFER]
        ldr     r0, [r11, #MW_DEFERS]
        add     r0, r0, #1
        str     r0, [r11, #MW_DEFERS]
        ldr     r0, [r11, #MW_TICKV]      @ (b73) TickerV resumes it
        cmp     r0, #0
        popne   {r3, pc}
        mov     r0, #1
        adrl    r1, hub_after
        mov     r2, r11
        swi     XOS_CallAfter
        movvs   r0, #0                    @ (couldn't: ask for a callback now)
        strvs   r0, [r11, #MW_DEFER]
        blvs    addcb
        pop     {r3, pc}

@ (b119) A task (r2) is back from Wimp_Poll while serving is paused. If the
@ same task comes back twice within 0.3 ms, every task that wanted a turn has
@ had one and none had anything to do: end the rest now, not at the tick.
@ r11 = r12 = MW. Keeps every register.
idle_rnd:
        push    {r0-r4, lr}
        add     r4, r11, #MW_EXT
        RDCNT   r0, r1
        ldr     r3, [r4, #EX_RTASK]
        cmp     r3, r2
        beq     1f
        cmp     r3, #0
        streq   r2, [r4, #EX_RTASK]
        streq   r0, [r4, #EX_RTIME]
        b       9f
1:      ldr     r1, [r4, #EX_RTIME]
        str     r0, [r4, #EX_RTIME]
        sub     r0, r0, r1
        ldr     r1, [r11, #MW_TPCS]
        cmp     r0, r1, lsr #5
        bhs     9f
        ldr     r0, [r4, #EX_RIDLE]
        add     r0, r0, #1
        str     r0, [r4, #EX_RIDLE]
        bl      hub_after
9:      pop     {r0-r4, pc}

@ (b78) The ARMX6 drops the whole chip to its 'slow' CPU speed (324 MHz
@ against 1 GHz) once the desktop has idled a while: it sees core 0's
@ idling, not the workers' threads, which then ran 3 times slower. While a
@ worker has work, 'slow' is held at the 'fast' speed (Portable_Speed2 8);
@ the user's 'slow' goes back 1 s after the workers have none. From
@ smp_tick (core 0, every 2 cs, r12 = MW): the SWIs are made in a callback.
@ Keeps every register.
boost_tick:
        push    {r0-r4, lr}
        ldr     r0, [r12, #MW_BOOSTOK]
        cmp     r0, #0
        beq     .Lbt9
        ldr     r2, [r12, #MW_NOHOLD]     @ (b100) off: want the user's back
        cmp     r2, #0
        movne   r2, #0
        bne     .Lbt1
        ldr     r1, [r12, #MW_SC]
        ldr     r2, [r1, #SC_CAPMODE]     @ (b104) *MWCClockCap owns the clock:
        cmp     r2, #0                    @ the hold stands aside
        movne   r2, #0
        bne     .Lbt1
        ldr     r2, [r1, #SC_BUSY+4]
        ldr     r3, [r1, #SC_BUSY+8]
        orr     r2, r2, r3
        ldr     r3, [r1, #SC_BUSY+12]
        orr     r2, r2, r3
        ldr     r3, [r1, #SC_HEAD]
        ldr     r4, [r1, #SC_TAIL]
        cmp     r3, r4
        orrne   r2, r2, #1
        ldr     r3, [r1, #SC_FWDHEAD]     @ (b79) and threads waiting for
        orr     r2, r2, r3                @ core 0 to run a SWI for them, or
        ldr     r3, [r12, #MW_SERVING]    @ one it's running now: core 0
        orr     r2, r2, r3                @ serving them should be fast too
        ldr     r0, [r12, #MW_SMPTK]
        cmp     r2, #0
        strne   r0, [r12, #MW_BLAST]
        movne   r2, #1                    @ r2 = wanted
        bne     .Lbt1
        ldr     r2, [r12, #MW_BOOSTED]    @ idle: keep it until 1 s (50 ticks)
        ldr     r1, [r12, #MW_BLAST]
        sub     r1, r0, r1
        cmp     r1, #50
        movhs   r2, #0
.Lbt1:  ldr     r1, [r12, #MW_BOOSTED]
        cmp     r1, r2
        beq     .Lbt9
        ldr     r1, [r12, #MW_BPEND]
        cmp     r1, #0
        bne     .Lbt9
        str     r2, [r12, #MW_BWANT]
        mov     r1, #1
        str     r1, [r12, #MW_BPEND]
        mrs     r4, cpsr                  @ (ticker events: SVC, IRQs off)
        mrs     r3, spsr                  @ (b89) keep SPSR_svc, as addcb
        adrl    r0, boost_cb
        mov     r1, r12
        swi     XOS_AddCallBack
        movvs   r0, #0
        strvs   r0, [r12, #MW_BPEND]
        msr     spsr_cxsf, r3
        msr     cpsr_c, r4
.Lbt9:  pop     {r0-r4, pc}

@ (b78) The callback: hold 'slow' at 'fast', or put the user's back.
@ SVC, r12 = MW.
boost_cb:
        push    {r0-r4, lr}
        mov     r4, r12
        ldr     r3, [r4, #MW_BWANT]
        ldr     r0, [r4, #MW_BOOSTED]
        cmp     r0, r3
        beq     .Lbc8
        mov     r0, #9                    @ the indices now: r1 slow, r2 fast
        swi     0x62FCE
        bvs     .Lbc8
        cmp     r3, #0
        beq     .Lbc5
        cmp     r1, r2                    @ (b83) already 'fast' (someone else,
        mvneq   r1, #0                    @ e.g. Reel, holds it): nothing to
        str     r1, [r4, #MW_BSLOW]       @ set, nothing to put back (-1)
        beq     .Lbc7
        mov     r1, r2
        mov     r0, #8
        swi     0x62FCE
        bvs     .Lbc8
        mov     r0, #1                    @ (b100) logged: up
        bl      speed_log
.Lbc7:  mov     r0, #1
        str     r0, [r4, #MW_BOOSTED]
        ldr     r0, [r4, #MW_BOOSTN]
        add     r0, r0, #1
        str     r0, [r4, #MW_BOOSTN]
        b       .Lbc8
.Lbc5:  bl      boost_put                 @ (b83)
        mov     r0, #0
        str     r0, [r4, #MW_BOOSTED]
.Lbc8:  mov     r0, #0
        str     r0, [r4, #MW_BPEND]
        pop     {r0-r4, pc}

@ (b78) At the end: no callback left, and the user's 'slow' back. r11 = MW.
@ Keeps every register.
boost_off:
        push    {r0-r4, lr}
        mov     r3, #2
.Lbo1:  adrl    r0, boost_cb
        mov     r1, r11
        swi     XOS_RemoveCallBack
        bvs     .Lbo2
        subs    r3, r3, #1
        bne     .Lbo1
.Lbo2:  ldr     r0, [r11, #MW_BOOSTED]
        cmp     r0, #0
        beq     .Lbo9
        mov     r4, r11
        mov     r0, #9
        swi     0x62FCE
        blvc    boost_put
        mov     r0, #0
        str     r0, [r11, #MW_BOOSTED]
.Lbo9:  pop     {r0-r4, pc}

@ (b83) Put the user's 'slow' back: r1/r2 the indices now (Portable_Speed2
@ 9), r4 = MW. Not if MWC set nothing (-1), nor if 'slow' isn't 'fast' any
@ more: someone else changed it since (and owns it now). Corrupts r0-r2.
boost_put:
        push    {lr}
        ldr     r0, [r4, #MW_BSLOW]
        cmn     r0, #1
        beq     1f
        cmp     r1, r2
        bne     1f
        mov     r1, r0
        mov     r0, #8
        swi     0x62FCE
        movvc   r0, #2                    @ (b100) logged: back
        blvc    speed_log
1:      pop     {pc}

@ (b100) Log a CPU speed change MWC made into the history block (it goes on
@ while the history is frozen: compare its ticks with the freeze's).
@ r0 = 1 'slow' held at 'fast', 2 the user's 'slow' put back; r4 = MW.
@ Keeps every register.
speed_log:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        ldr     r3, [r4, #MW_HIST]
        cmp     r3, #0
        beq     9f
        mov     r2, r0
        mov     r0, #0                    @ the speed now (MHz)
        swi     0x62FCE
        movvs   r0, #0
        orr     r2, r2, r0, lsl #8
        cpsid   i
        ldr     r1, [r3, #HB_SPIDX]
        add     r0, r1, #1
        str     r0, [r3, #HB_SPIDX]
        and     r1, r1, #15
        add     r1, r3, r1, lsl #3
        ldr     r0, [r4, #MW_SMPTK]
        str     r0, [r1, #HB_SPLOG]
        str     r2, [r1, #HB_SPLOG+4]
        msr     cpsr_c, r5
9:      CLRV
        pop     {r0-r5, pc}

@ (b73) TickerV, every centisecond: if serving is paused and this 10 ms
@ window is (all but a quarter) over, resume it. Passes the call on; keeps
@ every register. r12 = MW.
tick_h: push    {r0, r1, lr}
        mov     r0, #1                    @ (b98) the interrupt history
        bl      hist_rec
        bl      lost_tick                 @ (b126)
        add     r1, r12, #MW_EXT          @ (b118) a file SWI left while
        ldr     r0, [r1, #EX_USBHELD]     @ USBDriver waited: ask again
        cmp     r0, #0
        beq     2f
        mov     r0, #0
        str     r0, [r1, #EX_USBHELD]
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
2:      add     r1, r12, #MW_EXT          @ (b134, review) a table left marked: a
        ldr     r0, [r1, #EX_ASK]         @ callback makes it, out of the service
        cmp     r0, #0                    @ call that couldn't
        beq     3f
        mov     r0, #0
        str     r0, [r1, #EX_ASK]
        push    {r11}
        mov     r11, r12
        bl      addcb_any
        pop     {r11}
3:
        ldr     r0, [r12, #MW_NODB]       @ (b93) no doorbell: serve from here
        cmp     r0, #0
        beq     1f
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
1:      ldr     r0, [r12, #MW_DEFER]
        cmp     r0, #0
        beq     .Ltk9
        RDCNT   r0, r1
        ldr     r1, [r12, #MW_WINST]
        sub     r0, r0, r1
        ldr     r1, [r12, #MW_TPCS]
        sub     r1, r1, r1, lsr #2
        cmp     r0, r1
        blo     .Ltk9
        RDCNT   r0, r1                    @ (b119) and core 0's rest (a tick due
        add     r1, r12, #MW_EXT          @ since the SWI ran comes in at once)
        ldr     r1, [r1, #EX_RESTT]
        sub     r0, r0, r1
        add     r1, r12, #MW_EXT
        ldr     r1, [r1, #EX_RESTN]
        cmp     r0, r1
        blhs    hub_after
.Ltk9:  pop     {r0, r1, lr}
        mov     pc, lr

@ (level 8) The ticker event after a pause: resume serving. IRQ or SVC
@ mode, r12 = MW; keeps every register.
hub_after:
        push    {r0-r3, r11, lr}
        mov     r11, r12
        mov     r0, #0
        str     r0, [r11, #MW_DEFER]
        str     r0, [r11, #MW_WINUSE]     @ a new window from this tick
        RDCNT    r0, r1
        str     r0, [r11, #MW_WINST]
        bl      addcb
        pop     {r0-r3, r11, pc}

@ =========================================================================
@ SWIs (core 0). Entered with r11 = SWI offset, r12 = private word pointer.
@ Registers not returned are kept: r1-r3 are put back for every SWI but Info,
@ ThreadInfo and ReadCounter (which return values in them).
mod_swi:
        push    {r1-r3, r11, lr}
        ldr     r12, [r12]
        cmp     r12, #0
        adrleq  r0, e_noinit
        beq     2f
        mov     r10, r11
        mov     r11, r12
        cmp     r10, #29                  @ (b117: SetPriority)
        bhs     1f
        adr     r12, swi_table
        ldr     lr, [r12, r10, lsl #2]
        add     r12, r12, lr
        blx     r12
        mrs     r12, cpsr                 @ (keep V as the routine left it)
        tst     r12, #0x10000000          @ (b70) an error: note it for *MWCInfo
        beq     4f
        ldr     lr, [r11, #MW_ERRN]
        add     lr, lr, #1
        str     lr, [r11, #MW_ERRN]
        ldr     lr, [sp, #12]
        str     lr, [r11, #MW_ERRSWI]
        ldr     lr, [r0]
        str     lr, [r11, #MW_ERRNUM]
4:
        ldr     r10, [sp, #12]
        cmp     r10, #0
        cmpne   r10, #6
        cmpne   r10, #14
        cmpne   r10, #16
        cmpne   r10, #25                  @ (0.45) CurrentCore: r1 too
        beq     3f
        msr     cpsr_f, r12
        pop     {r1-r3, r11, pc}
3:      msr     cpsr_f, r12
        add     sp, sp, #12
        pop     {r11, pc}
1:      adrl    r0, e_badswi
2:      SETV
        pop     {r1-r3, r11, pc}
swi_table:
        .word   swi_info - swi_table
        .word   swi_create - swi_table
        .word   swi_notaux - swi_table     @ ThreadExit
        .word   swi_wait0 - swi_table
        .word   swi_wake0 - swi_table
        .word   swi_yield0 - swi_table
        .word   swi_thinfo - swi_table
        .word   swi_free - swi_table
        .word   swi_kill - swi_table
        .word   swi_park - swi_table
        .word   swi_resume - swi_table
        .word   swi_taskexit - swi_table
        .word   swi_refresh - swi_table
        .word   swi_faultword - swi_table
        .word   swi_counter - swi_table
        .word   swi_stats - swi_table
        .word   swi_enum - swi_table
        .word   swi_setname - swi_table
        .word   swi_readth - swi_table
        .word   swi_core0 - swi_table
        .word   swi_cacheop - swi_table
        .word   swi_c0wait - swi_table
        .word   swi_susp - swi_table
        .word   swi_tresume - swi_table
        .word   swi_fwdword - swi_table
        .word   swi_curcore - swi_table
        .word   swi_fentry - swi_table
        .word   swi_notaux - swi_table     @ ResumeContext
        .word   swi_setprio - swi_table    @ (b117, level 16)

@ (b117) MWC_SetPriority (level 16): r0 = thread handle, or 0 for the
@ calling thread (from a worker); r1 = its new priority, -16 to 15 (0 is
@ normal, every thread's at creation; higher is taken first), or &80000000
@ to read it only -> r0 = the priority it had. A queued thread is taken in
@ its new order at the next choice; a running one keeps its core until its
@ next tick. A thread passed over 16 times runs anyway (no starvation).
swi_setprio:
        push    {r4, r5, lr}
        mov     r5, r1
        cmp     r0, #0
        bne     1f
        ldr     r0, [r11, #MW_SERVING]    @ 0: the calling aux thread (review:
        cmp     r0, #0                    @ from core 0, e_notaux as
        adrleq  r0, e_notaux              @ MWC_SetThreadName)
        beq     5f
1:      bl      find_tcb
        cmp     r0, #0
        beq     8f
        mov     r4, r0
        ldr     r0, [r4, #T_PRIO]
        cmp     r5, #0x80000000
        beq     7f
        cmn     r5, #16
        blt     6f
        cmp     r5, #15
        bgt     6f
        ldr     r0, [r11, #MW_SC]         @ (b118) priorities count from now on
        mov     r1, #1
        cmp     r5, #0
        strne   r1, [r0, #SC_PRIOS]
        ldr     r0, [r4, #T_PRIO]
        str     r5, [r4, #T_PRIO]         @ (one word; pop reads it under the
        dmb                               @ queue's lock: a change mid-choice
                                          @ only reorders that one choice)
7:      CLRV
        pop     {r4, r5, pc}
6:      adrl    r0, e_badprio
        SETV
        pop     {r4, r5, pc}
8:      adrl    r0, e_badth
5:      SETV
        pop     {r4, r5, pc}

@ (b120, level 17) MWC_CacheOp 4, on core 0: clean and invalidate the L1
@ data cache of every core, by set and way, for a driver that then cleans
@ the L2 itself (RISC OS's whole-cache clean leaves out the workers' L1s).
@ From any mode, interrupts on or off; done on return. Every worker stops
@ until all are done: a dirty line can move from one L1 to another, and
@ would be missed. IRQs are off meanwhile. A worker that doesn't answer in
@ 5 ms, or has stopped at a fault in MWC: error 16, with nothing promised.
l1_all: push    {r0-r10, r12, lr}
        ldr     r0, [r11, #MW_SC]
        ldr     r1, [r11, #MW_WB]
        ldr     r2, [r11, #MW_DB]
        cmp     r0, #0
        cmpne   r1, #0
        cmpne   r2, #0
        beq     .Ll1bad0
        mov     r10, r0
        mrs     r9, cpsr
        cpsid   i
        add     r7, r11, #MW_EXT
        ldr     r8, [r7, #EX_L1SEQ]
        adds    r8, r8, #1
        moveq   r8, #1
        str     r8, [r7, #EX_L1SEQ]
        dmb
        str     r8, [r10, #SC_L1REQ]
        dsb
        sev
        ldr     r1, [r11, #MW_NW]
        mov     r0, #2
        lsl     r1, r0, r1
        sub     r1, r1, #2                @ cores 1 to MW_NW
        ldr     r0, [r11, #MW_DB]
        DBRING
        RDCNT   r5, r0                    @ r5, r12 = when we began to wait
        mov     r12, r5                   @ (l1_clean corrupts r0-r6)
        mov     r4, #1                    @ r4 = the core we look at
.Ll1w:  ldr     r0, [r11, #MW_NW]
        cmp     r4, r0
        bhi     .Ll1go
        ldr     r0, [r11, #MW_WB]         @ a core that stopped: its L1 can't
        add     r0, r0, #WH_D2            @ be done
        ldr     r0, [r0, r4, lsl #2]
        ldr     r0, [r0, #D2_FAULT]
        cmp     r0, #0
        bne     .Ll1bad
        add     r0, r10, r4, lsl #2
        ldr     r0, [r0, #SC_L1ACK]
        cmp     r0, r8
        addeq   r4, r4, #1
        beq     .Ll1w
        RDCNT   r0, r1
        sub     r0, r0, r5
        ldr     r1, [r11, #MW_TPMS]
        add     r1, r1, r1, lsl #2
        cmp     r0, r1
        blo     .Ll1w
.Ll1bad:
        mov     r0, #0
        str     r0, [r10, #SC_L1REQ]
        dsb
        ldr     r0, [r7, #EX_L1BAD]
        add     r0, r0, #1
        str     r0, [r7, #EX_L1BAD]
        msr     cpsr_c, r9
.Ll1bad0:
        pop     {r0-r10, r12, lr}
        adrl    r0, e_stuck
        SETV
        bx      lr
.Ll1go: dmb
        bl      l1_clean                  @ and this core's (r0-r6)
        mov     r0, #0
        str     r0, [r10, #SC_L1REQ]      @ the workers go on
        dsb
        ldr     r0, [r7, #EX_L1N]
        add     r0, r0, #1
        str     r0, [r7, #EX_L1N]
        RDCNT   r0, r1
        msr     cpsr_c, r9
        sub     r0, r0, r12
        T2US    r0, r0, r1, r11
        ldr     r1, [r7, #EX_L1MAX]
        cmp     r0, r1
        strhi   r0, [r7, #EX_L1MAX]
        pop     {r0-r10, r12, lr}
        CLRV
        bx      lr

@ (b124) Map in the pages of the slot from r1 to r2 (exclusive) that core 0
@ hasn't touched since the task was paged in: the MMU's check of an address
@ (cacheop, a9_l2op) doesn't make the OS do it, so a good buffer gave "can't
@ be read". Only pages inside the slot, and only those with no entry. Keeps
@ every register.
slot_in:
        push    {r0-r7, lr}
        cmp     r2, r1
        bls     9f
        lsr     r4, r1, #12               @ page
        sub     r5, r2, #1
        lsr     r5, r5, #12               @ the last one
        cmp     r4, #8
        movlo   r4, #8
        cmp     r5, #0x20000              @ (512 MB)
        movhs   r5, #0x20000
        subhs   r5, r5, #1
        ldr     r6, [r11, #MW_L2PT]
        ldr     r7, [r11, #MW_L1PT]
        mov     r3, #0                    @ the slot's end (a page number), asked
1:      cmp     r4, r5                    @ for at the first page with no entry
        bhi     9f
        lsr     r0, r4, #8
        ldr     r0, [r7, r0, lsl #2]
        and     r0, r0, #3
        cmp     r0, #1
        bne     2f
        ldr     r0, [r6, r4, lsl #2]
        tst     r0, #3
        bne     2f
        cmp     r3, #0
        bne     3f
        mvn     r0, #0
        swi     XOS_ReadDynamicArea       @ r0 = &8000, r1 = size
        bvs     9f
        add     r0, r0, r1
        lsrs    r3, r0, #12
        beq     9f
3:      cmp     r4, r3                    @ past it: the MMU's check says no
        bhs     9f
        lsl     r0, r4, #12
        ldrb    r0, [r0]                  @ (a lazy fix-up, as the kernel's own)
2:      add     r4, r4, #1
        b       1b
9:      CLRV
        pop     {r0-r7, pc}

@ MWC_CacheOp (level 5): r0 = 0 clean and invalidate, 1 clean,
@ 2 invalidate (to the point of coherency), r1 start, r2 end (exclusive).
@ Registers kept. From a worker thread it's done on the worker (f_cache);
@ here, on core 0. Either way it reaches every core.
swi_cacheop:
        cmp     r0, #4                    @ (b120) every core's L1 data cache
        beq     l1_all
        push    {r0, lr}
        cmp     r0, #2
        cmpls   r1, #0x20000000
        bllo    slot_in                   @ (b124)
        .ifdef  PLAT_A9                   @ (b65) the outer cache: an
        cmp     r0, #2                    @ invalidate first (so the L1 can't
        bne     2f                        @ refill from stale L2 lines after),
        sub     r3, r2, r1                @ but not a range cacheop refuses
        cmp     r3, #0x10000000           @ (b127: the L2's part was done, and
        blls    a9_l2op                   @ what was only in the L2 lost)
2:      push    {r1, r2}
        .endif
        mov     r3, #0
        bl      cacheop
        .ifdef  PLAT_A9
        pop     {r1, r2}
        cmp     r0, #0
        bne     1f
        ldr     r0, [sp]
        cmp     r0, #2                    @ a clean: after the L1's
        blne    a9_l2op
        mov     r0, #0
        .endif
        cmp     r0, #0
        bne     1f
        pop     {r0, lr}
        CLRV
        bx      lr
1:      add     sp, sp, #4
        pop     {lr}
        SETV
        bx      lr

@ MWC_Core0Wait (level 5, core 0 only): r0 address of a word (aligned),
@ r1 expected value, r2/r3 deadline (counter ticks; 0/0 none) -> r0 0 woken
@ by a worker's FutexWake on that address, 1 the word differed, 3 another
@ interrupt came (look again), 4 the deadline passed. Waits in WFI; every
@ interrupt is taken as usual and ends the wait, so callbacks, the OS's
@ ticker and SWIs forwarded by this task's threads all go on.
swi_c0wait:
        push    {r4-r10, lr}
        tst     r0, #3
        adrlne  r0, e_cachebad
        bne     9f
        push    {r0, r1}                  @ (b81) which task waits, and when
        bl      cur_idt
        str     r0, [r11, #MW_C0WID]
        RDCNT   r5, r6
        str     r5, [r11, #MW_C0WT]
        ldr     r0, [r11, #MW_DEFER]      @ (b119) it only waits for its threads:
        cmp     r0, #0                    @ no rest from serving them
        movne   r0, #0
        strne   r0, [r11, #MW_DEFER]
        blne    addcb
        pop     {r0, r1}
        ldr     r4, [r11, #MW_SC]
        mrs     r7, cpsr
        cpsid   i
        str     r0, [r4, #SC_C0WADDR]
        mov     r5, #0
        str     r5, [r4, #SC_C0WOKE]
        dmb                               @ (published before the word is read)
        ldr     r5, [r11, #MW_CBPEND]     @ (0.17) a forwarded SWI's callback
        cmp     r5, #0                    @ is pending (its doorbell came while
        beq     10f                       @ core 0 was in a SWI or a handler
        ldr     r5, [r11, #MW_C0WCB]      @ that went back to user mode without
        add     r5, r5, #1                @ running callbacks): don't sleep, so
        str     r5, [r11, #MW_C0WCB]      @ it runs as this SWI returns. Else it
        mov     r6, #3                    @ waited for the next interrupt, up to
        b       8f                        @ a centisecond (0 A.D.'s 1-10 ms)
10:     ldr     r5, [r0]
        cmp     r5, r1
        movne   r6, #1
        bne     8f
        bl      c0w_late
        bhs     8f
        RDCNT    r8, r9       @ (0.08: the sleep counts as idle)
        dsb
        wfi                               @ (IRQs masked: it still wakes on one)
        RDCNT    r10, r12
        subs    r10, r10, r8
        sbc     r12, r12, r9              @ r10/r12 = how long core 0 slept
        add     r8, r11, #MW_C0
        ldr     r9, [r8, #C0_CUR]         @ in a task's turn: move its start on,
        cmp     r9, #0                    @ and give the time to idle
        beq     11f
        ldr     r0, [r8, #C0_STLO]
        ldr     r1, [r8, #C0_STHI]
        orrs    r9, r0, r1
        beq     11f
        adds    r0, r0, r10
        adc     r1, r1, r12
        str     r0, [r8, #C0_STLO]
        str     r1, [r8, #C0_STHI]
        ldr     r0, [r8, #C0_IDLELO]
        ldr     r1, [r8, #C0_IDLEHI]
        adds    r0, r0, r10
        adc     r1, r1, r12
        str     r0, [r8, #C0_IDLELO]
        str     r1, [r8, #C0_IDLEHI]
11:     cpsie   i                         @ the interrupt is taken here
        nop
        nop
        cpsid   i
        ldr     r5, [r4, #SC_C0WOKE]
        cmp     r5, #0
        movne   r6, #0
        bne     8f
        bl      c0w_late
        movlo   r6, #3
8:      mov     r5, #0
        str     r5, [r4, #SC_C0WADDR]
        RDCNT   r5, r8                    @ (b77) when it returned: a serve
        str     r5, [r11, #MW_C0WT]       @ that follows at once has no limit
        msr     cpsr_c, r7
        mov     r0, r6
        CLRV
        pop     {r4-r10, pc}
9:      SETV
        pop     {r4-r10, pc}
@ HS (and r6 = 4) if the deadline r2/r3 has passed; LO if none or not yet.
c0w_late:
        orrs    r5, r2, r3
        beq     1f
        RDCNT    r5, r6
        subs    r5, r5, r2
        sbcs    r6, r6, r3
        movhs   r6, #4
        bx      lr
1:      cmp     r5, #1                    @ (LO)
        bx      lr

@ MWC_ThreadSuspend (level 6): r0 handle, r1 flags (bit 0: only look, the
@ count already taken) -> r0 the thread's saved user context (r0-r12, sp,
@ lr, pc, CPSR, FPSCR, then D0-D31 from +80) once it's off every core, or 0
@ if not yet (it's running, or in a SWI core 0 is serving): call again with
@ r1 bit 0 set. Suspends nest. V set: no such thread, ended, or the caller.
swi_susp:
        push    {r4-r8, r10, lr}
        mov     r5, r1
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r4, r0
        ldr     r1, [r11, #MW_SERVING]    @ (an aux thread asking: it's in state 7)
        cmp     r1, r4
        adrleq  r0, e_self
        beq     9f
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #3
        blo     1f
        cmp     r1, #5
        bhi     1f
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        adrl    r0, e_ended
        b       9f
1:      tst     r5, #1
        ldreq   r2, [r4, #T_SUSP]
        addeq   r2, r2, #1
        streq   r2, [r4, #T_SUSP]
        mov     r6, #0
        ldr     r2, [r4, #T_SUSP]
        cmp     r2, #0
        beq     5f                        @ (resumed meanwhile: not suspended)
        cmp     r1, #0                    @ queued: off the queue now
        bne     2f
        mov     r0, r4
        WCALL   IMG_QREM
        mov     r1, #8
        str     r1, [r4, #T_STATE]
        b       4f
2:      cmp     r1, #2                    @ in a futex wait: stays there
        cmpne   r1, #8
        bne     5f                        @ running, or in a SWI: not yet
4:      add     r6, r4, #T_CTX
5:      ldr     r7, [r4, #T_STATE]
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        cmp     r7, #1                    @ (b124) running: its core's doorbell,
        bne     6f                        @ so it stops now, not at its next tick
        tst     r5, #1                    @ (the first call only)
        moveq   r0, r4
        bleq    ring_thr
6:      mov     r0, r6
        CLRV
        pop     {r4-r8, r10, pc}
9:      SETV
        pop     {r4-r8, r10, pc}

@ MWC_ThreadResume (level 6): r0 handle. Undoes one MWC_ThreadSuspend; at
@ the last, a thread stopped on the way to the queue goes back on it (one
@ still in its futex wait just stays there).
swi_tresume:
        push    {r4-r8, r10, lr}
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r4, r0
        ldr     r10, [r11, #MW_SC]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r2, [r4, #T_SUSP]
        subs    r2, r2, #1
        movmi   r2, #0
        str     r2, [r4, #T_SUSP]
        bne     5f
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #8
        bne     5f
        mov     r1, #0
        str     r1, [r4, #T_STATE]
        mov     r0, r4
        WCALL   IMG_PUSH
5:      WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
        CLRV
        pop     {r4-r8, r10, pc}
9:      SETV
        pop     {r4-r8, r10, pc}

@ MWC_Info -> r0 version (1 = 0.01), r1 worker cores, r2 generic timer Hz,
@ r3, r4 CNTVCT at the anchor, r5 OS monotonic time (cs) at the anchor,
@ r6 thread pointer register (0 = TPIDRURO), r7 SWI chunk
swi_info:
        mov     r0, #VERSION
        ldr     r1, [r11, #MW_NW]
        ldr     r2, [r11, #MW_FREQ]       @ (b69: the A9 build answers user mode's
                                          @ CNTVCT reads itself, so the rate here too;
                                          @ level 15: 0 would mean use MWC_ReadCounter)
        ldr     r3, [r11, #MW_ALO]
        ldr     r4, [r11, #MW_AHI]
        ldr     r5, [r11, #MW_ACS]
        mov     r6, #0                    @ the thread-pointer register: 0 = TPIDRURO
                                          @ (0.33 put the thread limit here by mistake;
                                          @ level 11 itself now means 255 live threads)
        movw    r7, #(SWIBASE & 0xFFFF)
        movt    r7, #(SWIBASE >> 16)
        mov     r8, #LEVEL                @ interface level (17: MWC_CacheOp 4; 16: MWC_SetPriority; 15: MWC_ReadCounter gives
                                          @ the rate in r2, and MWC_Info's r2 is 0 when
                                          @ user mode can't read the counter (A9);
                                          @ 14: faults handed to the
                                          @ thread's own handler, MWC_SetFaultEntry and
                                          @ MWC_ResumeContext; 13: SWIs that need no
                                          @ Wimp context served in any task's turn;
                                          @ 12: user mode on
                                          @ core 0 may read CNTVCT, 0.41)
        add     r9, r11, #MW_SERVING      @ (level 10) the "serving" word: the
        CLRV                              @ handle of the aux thread whose SWI
        bx      lr                        @ core 0 is running now, else 0

swi_notaux:
        adrl    r0, e_notaux
        SETV
        bx      lr

@ MWC_CurrentCore (level 9) -> r0 the core this thread runs on (0 = core 0),
@ r1 its MWC thread handle (0 on core 0). On a worker it's answered there,
@ without core 0 (f_curcore), so it's cheap enough to ask often.
swi_curcore:
        mov     r0, #0
        mov     r1, #0
        CLRV
        bx      lr

@ MWC_FutexWait on core 0: r0 = 2 (can't sleep here: the caller spins or yields)
swi_wait0:
        mov     r0, #2
        CLRV
        bx      lr
swi_yield0:
        mov     r0, #0
        CLRV
        bx      lr

@ MWC_FutexWake: r0 address, r1 count -> r0 woken
swi_wake0:
        push    {r4-r10, lr}
        ldr     r10, [r11, #MW_SC]
        mov     r4, r0
        mov     r5, r1
        mov     r6, #0                    @ (b124) the paged-in task's sleepers
        cmp     r4, #0x20000000           @ only, for an address in its slot
        bhs     1f                        @ (no record: it has no threads)
        bl      cur_idt
        bl      find_task
        movs    r6, r0
        beq     2f
1:      mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        mov     r0, r4
        mov     r1, r5
        mov     r2, r6
        WCALL   IMG_WAKE
        mov     r4, r0
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        sev
        mov     r0, r4
        CLRV
        pop     {r4-r10, pc}
2:      mov     r0, #0
        CLRV
        pop     {r4-r10, pc}

@ MWC_ThreadCreate: r0 entry (bit 0 set: Thumb), r1 argument (its r0),
@ r2 stack top, r3 flags (0), r4 thread pointer (TPIDRURO) -> r0 handle
swi_create:
        push    {r4-r10, lr}
        mov     r5, r0
        mov     r6, r1
        mov     r7, r2
        mov     r8, r4
        bl      get_task
        bvs     9f
        mov     r9, r0
        ldr     r10, [r11, #MW_SC]
        ldr     r0, [r10, #SC_LIVE]
        cmp     r0, #MAXLIVE
        adrlhs  r0, e_toomany
        bhs     9f
        mov     r0, #6
        mov     r3, #T_SIZE
        swi     XOS_Module
        bvs     9f
        mov     r4, r2
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r4, r1]
        add     r1, r1, #4
        cmp     r1, #T_SIZE
        blo     1b
        ldr     r0, [r9, #TK_TTB]
        str     r0, [r4, #T_TTB]
        mvn     r0, #0
        str     r0, [r4, #T_LAST]
        str     r9, [r4, #T_TASK]
        str     r8, [r4, #T_TP]
        ldr     r0, [r11, #MW_SERVING]    @ made by an aux thread (through core 0)?
        str     r0, [r4, #T_PARENT]
        RDCNT    r0, r1
        str     r0, [r4, #T_BORNLO]
        str     r1, [r4, #T_BORNHI]
        ldr     r3, [sp, #40]             @ caller's r3 (flags), pushed by mod_swi
        tst     r3, #1
        ldrne   r0, [sp, #4]              @ caller's r5: the parent tag
        strne   r0, [r4, #T_PTAG]
        tst     r3, #2
        beq     2f
        ldr     r1, [sp, #8]              @ caller's r6: the name
        add     r0, r4, #T_NAME
        bl      copy_name
2:
        movw    r0, #(TMAGIC & 0xFFFF)
        movt    r0, #(TMAGIC >> 16)
        str     r0, [r4, #T_MAGIC]
        str     r6, [r4, #T_CTX+0]        @ r0 = argument
        str     r7, [r4, #T_CTX+52]       @ sp
        ldr     r0, [r11, #MW_IMG]
        ldr     r1, [r0, #IMG_EXIT]
        add     r0, r0, r1
        str     r0, [r4, #T_CTX+56]       @ lr: returning ends the thread
        bic     r0, r5, #1
        str     r0, [r4, #T_CTX+60]       @ pc
        mov     r0, #0x10                 @ USR, IRQs on
        tst     r5, #1
        orrne   r0, r0, #0x20             @ Thumb
        str     r0, [r4, #T_CTX+64]
        ldr     r0, [r11, #MW_THREADS]
        str     r0, [r4, #T_LINK]
        str     r4, [r11, #MW_THREADS]
        ldr     r0, [r11, #MW_CREATED]
        add     r0, r0, #1
        str     r0, [r11, #MW_CREATED]
        mrs     r8, cpsr
        cpsid   i
        WCALL   IMG_LOCK
        ldr     r0, [r10, #SC_LIVE]
        add     r0, r0, #1
        str     r0, [r10, #SC_LIVE]
        ldr     r0, [r9, #TK_THREADS]
        add     r0, r0, #1
        str     r0, [r9, #TK_THREADS]
        mov     r0, r4
        WCALL   IMG_PUSH
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r8
        dsb
        sev
        mov     r0, r4
        CLRV
        pop     {r4-r10, pc}
9:      SETV
        pop     {r4-r10, pc}

@ MWC_ThreadInfo: r0 handle -> r0 state, r1 result, r2 fault kind, r3 FSR,
@ r4 FAR, r5 fault pc, r6 slices, r7 migrations, r8 address of the state word
swi_thinfo:
        push    {lr}
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r12, r0
        ldr     r0, [r12, #T_STATE]
        ldr     r1, [r12, #T_RESULT]
        ldr     r2, [r12, #T_FKIND]
        ldr     r3, [r12, #T_FSR]
        ldr     r4, [r12, #T_FAR]
        ldr     r5, [r12, #T_FPC]
        ldr     r6, [r12, #T_SLICES]
        ldr     r7, [r12, #T_MIGR]
        add     r8, r12, #T_STATE
        CLRV
        pop     {pc}
9:      SETV
        pop     {pc}

@ MWC_ThreadFree: r0 handle of a thread that has ended
swi_free:
        push    {r4, r5, lr}
        mov     r4, r0
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        ldr     r1, [r4, #T_STATE]
        cmp     r1, #3
        blo     8f
        cmp     r1, #6
        bhs     8f
        push    {r10, r12}                @ (b121) its worker sets that state
        ldr     r10, [r11, #MW_SC]        @ under the scheduler's lock, and is
        mrs     r5, cpsr                  @ in its TCB until it drops it: take
        cpsid   i                         @ and drop it, so it's done with it
        WCALL   IMG_LOCK                  @ before the TCB goes
        WCALL   IMG_UNLOCK
        msr     cpsr_c, r5
        pop     {r10, r12}
        add     r5, r11, #MW_THREADS
1:      ldr     r0, [r5]
        cmp     r0, r4
        addne   r5, r0, #T_LINK
        bne     1b
        ldr     r0, [r4, #T_LINK]
        str     r0, [r5]
        mov     r0, #7
        mov     r2, r4
        swi     XOS_Module
        CLRV
        pop     {r4, r5, pc}
8:      adrl    r0, e_running
9:      SETV
        pop     {r4, r5, pc}

@ MWC_Kill: r0 = handle, 0 (every thread of this task) or -1 (every thread)
@ -> r0 = threads stopped. Returns when they're off the cores.
swi_kill:
        push    {r4, lr}
        bl      kill_entry
        pop     {r4, pc}
kill_entry:
        push    {r4, lr}
        cmn     r0, #1
        beq     3f
        cmp     r0, #0
        beq     2f
        mov     r4, r0
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        push    {r5}
        mov     r5, r4
        mov     r0, #0
        mov     r1, r4
        bl      kill_some
        mov     r4, r0
        mov     r0, r5                    @ (b124) only that thread
        bl      wait_thr
        pop     {r5}
        b       6f
2:      bl      cur_idt
        cmp     r0, #0
        beq     4f
        bl      find_task
        cmp     r0, #0
        beq     4f
        push    {r0}
        mov     r1, #0
        bl      kill_some
        mov     r4, r0
        pop     {r0}
        b       5f
3:      mov     r0, #0
        mov     r1, #0
        bl      kill_some
        mov     r4, r0
        mov     r0, #0
5:      bl      wait_idle
6:      cmp     r0, #0
        adrlne  r0, e_stuck
        bne     9f
        mov     r0, r4
        CLRV
        pop     {r4, pc}
4:      mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_Park: hold every thread of this task off the cores (r0 = 0 when they're off)
swi_park:
        push    {lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        ldr     r1, [r11, #MW_SERVING]    @ not from one of its own threads
        cmp     r1, #0
        ldrne   r1, [r1, #T_TASK]
        cmpne   r1, #0
        beq     1f
        cmp     r1, r0
        adrleq  r0, e_fromaux
        beq     9f
1:      ldr     r1, [r0, #TK_HOLD]
        orr     r1, r1, #1
        str     r1, [r0, #TK_HOLD]
        dsb
        bl      wait_idle
        CLRV
        pop     {pc}
8:      CLRV
        pop     {pc}
9:      SETV
        pop     {pc}

swi_resume:
        push    {lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        ldr     r1, [r0, #TK_HOLD]
        bic     r1, r1, #1
        str     r1, [r0, #TK_HOLD]
        push    {r0}
        bl      bump_rel
        pop     {r0}
        bl      chain_exit
8:      mov     r0, #0
        CLRV
        pop     {pc}

@ MWC_TaskExit: end every thread of this task and forget it
swi_taskexit:
        push    {r4, lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        mov     r4, r0
        bl      stale_serve               @ (b118) the program died inside a
        ldr     r1, [r11, #MW_SERVING]    @ served SWI: end its other threads all
        cmp     r1, #0                    @ the same (they went on, in memory
        beq     1f                        @ the Wimp then freed)
        ldr     r1, [r1, #T_TASK]
        cmp     r1, r4
        adrleq  r0, e_fromaux
        beq     9f
1:      mov     r0, r4
        bl      free_task
8:      mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_Refresh: the slot changed; give this task's threads the new table
swi_refresh:
        push    {lr}
        bl      cur_idt
        bl      find_task
        cmp     r0, #0
        beq     8f
        push    {r0}
        bl      refresh
        pop     {r1}
        popvs   {pc}
        mov     r0, r1
        bl      chain_exit
8:      mov     r0, #0
        CLRV
        pop     {pc}

@ MWC_SetForwardWord (level 7): r0 = a word in the RMA (0: none). Whenever
@ one of this task's threads forwards a SWI to core 0, or faults, MWC makes
@ the word non-zero (the task clears it), so it can be Wimp_Poll's poll word
@ and the task gets its turn sooner. The word must be writable by the OS in
@ any task (checked: privileged write, and not application space).
swi_fwdword:
        push    {r4, r5, lr}
        mov     r4, r0
        cmp     r4, #0
        beq     2f
        tst     r4, #3
        bne     8f
        cmp     r4, #0x20000000           @ (application space: not in every task)
        blo     8f
        mrs     r5, cpsr
        cpsid   i
        mcr     p15, 0, r4, c7, c8, 1     @ ATS1CPW
        isb
        mrc     p15, 0, r0, c7, c4, 0     @ PAR
        msr     cpsr_c, r5
        tst     r0, #1
        bne     8f
2:      bl      get_task
        bvs     9f
        str     r4, [r0, #TK_FWDW]
        mov     r0, #0
        CLRV
        pop     {r4, r5, pc}
8:      adrl    r0, e_fwdw
9:      SETV
        pop     {r4, r5, pc}

@ MWC_SetFaultWord: r0 = a word in this task's memory (0: none). When one of
@ its threads faults, MWC writes the thread's handle there.
swi_faultword:
        push    {r4, lr}
        mov     r4, r0
        bl      get_task
        bvs     9f
        str     r4, [r0, #TK_FAULTW]
        mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_SetFaultEntry (0.45, level 14): r0 = a user-mode routine in this task
@ (0: none, as before). From then on a thread of the task that faults on a
@ worker (undefined instruction, prefetch or data abort) doesn't end: the
@ worker writes a block on the thread's own stack, below its sp (8-aligned,
@ FB_SIZE bytes: +0 kind, +4 FSR, +8 FAR, +12 pc of the fault, +16 r0-r15,
@ +80 CPSR, +84 FPSCR, +88 D0-D31), and the thread carries on at the routine
@ (ARM, or Thumb if bit 0 is set) in USR mode with r0 = the block, r1 = its
@ handle, sp = the block, lr = 0. The routine ends with MWC_ResumeContext
@ (r0 = the block, changed or not) or with MWC_ThreadExit.
swi_fentry:
        push    {r4, lr}
        mov     r4, r0
        bl      get_task
        bvs     9f
        str     r4, [r0, #TK_FENTRY]
        mov     r0, #0
        CLRV
        pop     {r4, pc}
9:      SETV
        pop     {r4, pc}

@ MWC_ReadStats (level 2): r0 = buffer, r1 = its size -> r0 = bytes needed.
@ Fills it only when it's big enough. Words: 0 interface level, 1 worker
@ cores, 2 counter Hz, 3/4 counter now, 5 live threads, 6 created, 7 finished,
@ 8 killed, 9 faulted, 10 futex sleeps, 11 wakes, 12 timeouts, 13 SWIs sent to
@ core 0, 14 served, 15 tasks, 16-19 0; then 8 words per worker core from
@ word 20: flags (bit 0 running a thread, bit 1 core stopped), the thread,
@ busy time (2 words, counter ticks), runs, ticks, SWIs sent, thread faults.
swi_stats:
        push    {r4-r9, lr}
        ldr     r9, [r11, #MW_NW]
        mov     r8, #80
        add     r8, r8, r9, lsl #5        @ bytes needed
        cmp     r1, r8
        blo     8f
        ldr     r10, [r11, #MW_SC]
        mov     r1, #LEVEL                @ interface level (b80: as MWC_Info's
        str     r1, [r0, #0]              @ r8; it said 4 since level 4)
        str     r9, [r0, #4]
        ldr     r1, [r11, #MW_FREQ]
        str     r1, [r0, #8]
        RDCNT    r1, r2
        str     r1, [r0, #12]
        str     r2, [r0, #16]
        ldr     r1, [r10, #SC_LIVE]
        str     r1, [r0, #20]
        ldr     r1, [r11, #MW_CREATED]
        str     r1, [r0, #24]
        ldr     r1, [r10, #SC_DONE]
        str     r1, [r0, #28]
        ldr     r1, [r10, #SC_KILLS]
        str     r1, [r0, #32]
        ldr     r1, [r10, #SC_FAULTS]
        str     r1, [r0, #36]
        ldr     r1, [r10, #SC_WAITS]
        str     r1, [r0, #40]
        ldr     r1, [r10, #SC_WAKES]
        str     r1, [r0, #44]
        ldr     r1, [r10, #SC_TIMEOUTS]
        str     r1, [r0, #48]
        ldr     r1, [r10, #SC_FWDS]
        str     r1, [r0, #52]
        ldr     r1, [r11, #MW_SERVED]
        str     r1, [r0, #56]
        mov     r1, #0                    @ tasks
        ldr     r2, [r11, #MW_TASKS]
1:      cmp     r2, #0
        addne   r1, r1, #1
        ldrne   r2, [r2, #TK_NEXT]
        bne     1b
        str     r1, [r0, #60]
        mov     r1, #0
        str     r1, [r0, #64]
        str     r1, [r0, #68]
        str     r1, [r0, #72]
        str     r1, [r0, #76]
        add     r4, r0, #80
        mov     r5, #1
2:      cmp     r5, r9
        bhi     8f
        ldr     r6, [r11, #MW_WB]
        add     r6, r6, #WH_D2
        ldr     r6, [r6, r5, lsl #2]      @ D2
        add     r7, r10, r5, lsl #2
        ldr     r7, [r7, #SC_CUR]
        cmp     r7, #0
        movne   r1, #1
        moveq   r1, #0
        ldr     r2, [r6, #D2_FAULT]
        cmp     r2, #0
        orrne   r1, r1, #2
        str     r1, [r4, #0]
        str     r7, [r4, #4]
        ldr     r1, [r6, #D2_BUSYLO]
        str     r1, [r4, #8]
        ldr     r1, [r6, #D2_BUSYHI]
        str     r1, [r4, #12]
        ldr     r1, [r6, #D2_RUNS]
        str     r1, [r4, #16]
        ldr     r1, [r6, #D2_TICKS]
        str     r1, [r4, #20]
        ldr     r1, [r6, #D2_FWDS]
        str     r1, [r4, #24]
        ldr     r1, [r6, #D2_TFAULTS]
        str     r1, [r4, #28]
        add     r4, r4, #32
        add     r5, r5, #1
        b       2b
8:      mov     r0, r8
        CLRV
        pop     {r4-r9, pc}

@ MWC_EnumThreads (level 2): r0 = 0 for the first thread, or the handle the
@ last call gave -> r0 = next handle (0: no more), r1 its task's identity,
@ r2 the task's Wimp handle (0: not a Wimp task), r3 state, r4 core it last
@ ran on (-1: not yet), r5/r6 its time on a core (counter ticks), r7 moves
@ between cores, r8 time slices.
swi_enum:
        push    {lr}
        cmp     r0, #0
        ldreq   r12, [r11, #MW_THREADS]
        beq     1f
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        ldr     r12, [r0, #T_LINK]
1:      movs    r0, r12
        beq     8f
        ldr     r1, [r12, #T_TASK]
        ldr     r2, [r1, #TK_WIMP]
        ldr     r1, [r1, #TK_ID]
        ldr     r3, [r12, #T_STATE]
        ldr     r4, [r12, #T_LAST]
        ldr     r5, [r12, #T_TIMELO]
        ldr     r6, [r12, #T_TIMEHI]
        ldr     r7, [r12, #T_MIGR]
        ldr     r8, [r12, #T_SLICES]
8:      CLRV
        pop     {pc}
9:      SETV
        pop     {pc}

@ Copy a thread name (r1, the caller's memory; ends at a control character;
@ at most 15 characters) to r0 (16 bytes, NUL-terminated). r1 = 0 clears it.
copy_name:
        push    {r2, r3, lr}
        mov     r2, #0
        cmp     r1, #0
        beq     2f
1:      ldrb    r3, [r1, r2]
        cmp     r3, #32
        blo     2f
        strb    r3, [r0, r2]
        add     r2, r2, #1
        cmp     r2, #15
        blo     1b
2:      mov     r3, #0
3:      strb    r3, [r0, r2]
        add     r2, r2, #1
        cmp     r2, #16
        blo     3b
        pop     {r2, r3, pc}

@ MWC_SetThreadName (level 3): r0 handle (0: the calling aux thread), r1 the
@ name (0: none). Copied; at most 15 characters.
swi_setname:
        push    {r0, r4, lr}
        mov     r4, r1
        cmp     r0, #0
        ldreq   r0, [r11, #MW_SERVING]    @ an aux thread calling for itself
        cmp     r0, #0
        adrleq  r0, e_notaux
        beq     9f
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        add     r0, r0, #T_NAME
        mov     r1, r4
        bl      copy_name
        CLRV
        pop     {r0, r4, pc}
9:      SETV
        add     sp, sp, #4
        pop     {r4, pc}

@ MWC_ReadThread (level 3): r0 handle, r1 buffer, r2 its size -> r0 bytes
@ needed (80 + 8 per worker core). Filled only when big enough. Words: 0
@ handle, 1 task identity, 2 Wimp handle, 3 state, 4 last core (-1: not
@ yet), 5 parent (the aux thread that made it; 0: made on core 0), 6 parent
@ tag (the creator's core-0 identity as the client gave it; 0: none), 7
@ thread pointer, 8/9 time on a core, 10/11 counter when made, 12 moves,
@ 13 slices, 14 result, 15 fault kind, 16-19 name (NUL-terminated); then
@ the time on each worker core (2 words each, core 1 first).
swi_readth:
        push    {r4-r7, lr}
        mov     r4, r1
        mov     r5, r2
        bl      find_tcb
        cmp     r0, #0
        adrleq  r0, e_badth
        beq     9f
        mov     r12, r0
        ldr     r7, [r11, #MW_NW]
        mov     r6, #80
        add     r6, r6, r7, lsl #3
        cmp     r5, r6
        blo     8f
        str     r12, [r4, #0]
        ldr     r1, [r12, #T_TASK]
        ldr     r0, [r1, #TK_ID]
        str     r0, [r4, #4]
        ldr     r0, [r1, #TK_WIMP]
        str     r0, [r4, #8]
        ldr     r0, [r12, #T_STATE]
        str     r0, [r4, #12]
        ldr     r0, [r12, #T_LAST]
        str     r0, [r4, #16]
        ldr     r0, [r12, #T_PARENT]
        str     r0, [r4, #20]
        ldr     r0, [r12, #T_PTAG]
        str     r0, [r4, #24]
        ldr     r0, [r12, #T_TP]
        str     r0, [r4, #28]
        ldr     r0, [r12, #T_TIMELO]
        str     r0, [r4, #32]
        ldr     r0, [r12, #T_TIMEHI]
        str     r0, [r4, #36]
        ldr     r0, [r12, #T_BORNLO]
        str     r0, [r4, #40]
        ldr     r0, [r12, #T_BORNHI]
        str     r0, [r4, #44]
        ldr     r0, [r12, #T_MIGR]
        str     r0, [r4, #48]
        ldr     r0, [r12, #T_SLICES]
        str     r0, [r4, #52]
        ldr     r0, [r12, #T_RESULT]
        str     r0, [r4, #56]
        ldr     r0, [r12, #T_FKIND]
        str     r0, [r4, #60]
        mov     r1, #0
1:      add     r0, r12, #T_NAME
        ldr     r0, [r0, r1]
        add     r2, r4, #64
        str     r0, [r2, r1]
        add     r1, r1, #4
        cmp     r1, #16
        blo     1b
        mov     r1, #0                    @ per core
2:      cmp     r1, r7, lsl #3
        bhs     8f
        cmp     r1, #32
        movhs   r0, #0
        addlo   r0, r12, #T_CTIME
        ldrlo   r0, [r0, r1]
        add     r2, r4, #80
        str     r0, [r2, r1]
        add     r1, r1, #4
        b       2b
8:      mov     r0, r6
        CLRV
        pop     {r4-r7, pc}
9:      SETV
        pop     {r4-r7, pc}

@ MWC_ReadCounter -> r0, r1: the counter the worker cores read (CNTVCT;
@ A9: the global timer), (b61, level 15) r2 its rate in Hz. On a worker it's
@ answered there (f_counter).
swi_counter:
        RDCNT    r0, r1
        ldr     r2, [r11, #MW_FREQ]
        CLRV
        bx      lr

@ =========================================================================
@ Service calls
mod_service:
        .ifdef  PLAT_A9
        teq     r1, #0x45                 @ (b72) PreReset: stop the workers
        beq     s_prereset
        .endif
        teq     r1, #0x2A                 @ NewApplication
        teqne   r1, #0x53                 @ WimpCloseDown
        teqne   r1, #0x8E                 @ PagesUnsafe
        teqne   r1, #0x8F                 @ PagesSafe
        teqne   r1, #0x4E                 @ MemoryMoved
        teqne   r1, #0x87                 @ FilterManagerInstalled
        teqne   r1, #0x88                 @ FilterManagerDying
        movne   pc, lr
        push    {r0-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     9f
        ldr     r10, [r11, #MW_SC]
        cmp     r1, #0x2A
        cmpne   r1, #0x53
        bne     1f
        bl      cur_id                    @ log it (r0 = cur_id; regs from the stack)
        ldr     r3, [r11, #MW_LOGN]
        and     r2, r3, #7
        add     r2, r11, r2, lsl #4
        add     r2, r2, #MW_LOG
        ldr     r1, [sp, #4]
        str     r1, [r2, #0]
        ldr     r1, [sp, #0]
        str     r1, [r2, #4]
        ldr     r1, [sp, #8]
        str     r1, [r2, #8]
        str     r0, [r2, #12]
        add     r3, r3, #1
        str     r3, [r11, #MW_LOGN]
        ldm     sp, {r0-r3}
1:      cmp     r1, #0x2A
        beq     s_newapp
        cmp     r1, #0x53
        beq     s_closedown
        cmp     r1, #0x8E
        beq     s_unsafe
        cmp     r1, #0x8F
        beq     s_safe
        cmp     r1, #0x4E
        beq     s_moved
        cmp     r1, #0x87
        beq     s_filter
        mov     r0, #0                    @ FilterManagerDying
        str     r0, [r11, #MW_FILTER]
        str     r0, [r11, #MW_PFILTER]
9:      pop     {r0-r12, pc}
s_filter:
        bl      filter_on
        b       9b

        .ifdef  PLAT_A9
@ (b72) Service_PreReset on the ARMX6: a restart there doesn't reset cores
@ 1-3, which went on running MWC's idle loop (its 1 ms timer) in memory the
@ new boot overwrote, and the machine hung at the splash screen. So: every
@ worker is told to stop (SC_RSTPARK and its doorbell), given up to 20 ms
@ to write out its caches and say so, then held in reset through the SRC
@ (SRC_SCR core 1-3 enable bits off), as Linux takes a core off line.
@ HAL_SMPStartup turns them on again when MWC next loads.
s_prereset:
        push    {r0-r12, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        beq     .Lpr9
        ldr     r10, [r11, #MW_SC]
        cmp     r10, #0
        beq     .Lpr9
        adrl    r9, a9_srcva
        ldr     r9, [r9]
        cmp     r9, #0
        movne   r0, #0                    @ (b118) each worker says it has left
        strne   r0, [r9, #0x2C]           @ in the SRC's argument register for
        strne   r0, [r9, #0x34]           @ its core (GPR4, 6, 8), as Linux's
        strne   r0, [r9, #0x3C]           @ cores do: memory it writes with its
        dsb                               @ caches off could be missed here
        mov     r0, #1
        str     r0, [r10, #SC_RSTPARK]
        dsb
        sev
        adrl    r2, a9_gicdva             @ SGI 0 to cores 1-3
        ldr     r2, [r2]
        cmp     r2, #0
        movwne  r3, #0x8000               @ (b111) NSATT: group 1 (IRQ), where
        movtne  r3, #0x000E               @ the HAL puts every interrupt
        dsb
        strne   r3, [r2, #0xF00]
        cmp     r9, #0                    @ (no SRC: 20 ms, then on)
        bne     .Lpr0
        RDCNT   r4, r5
        ldr     r6, [r11, #MW_TPMS]
        mov     r7, #20
        mul     r6, r7, r6
.Lprw:  RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lprw
        b       .Lpr5
.Lpr0:  RDCNT   r4, r5                    @ (b118) up to 100 ms (20 before) for
        ldr     r6, [r11, #MW_TPMS]       @ them to say so
        add     r6, r6, r6, lsl #2        @ 5 ms
        lsl     r6, r6, #2                @ 20 ms
        add     r6, r6, r6, lsl #2        @ 100 ms
.Lpr1:  ldr     r8, [r11, #MW_NW]
        mov     r7, #1
.Lpr2:  cmp     r7, r8
        bhi     .Lpr4                     @ all of them
        add     r0, r9, r7, lsl #3
        ldr     r0, [r0, #0x24]           @ GPR(2 + 2 * core)
        movw    r1, #0x5041
        movt    r1, #0x4B52
        cmp     r0, r1
        bne     .Lpr3
        add     r7, r7, #1
        b       .Lpr2
.Lpr3:  RDCNT   r0, r1
        sub     r0, r0, r4
        cmp     r0, r6
        blo     .Lpr1
.Lpr4:  ldr     r0, [r9, #0]              @ SRC_SCR: held in reset
        bic     r0, r0, #0x01C00000       @ core 1, 2, 3 enable
        orr     r0, r0, #0x0001C000       @ (b118) and each core's own reset, as
        str     r0, [r9, #0]              @ Linux does when it takes one off
        dsb
        ldr     r0, [r9, #0]
        dsb
        mov     r0, #0                    @ the ROM finds these as after power on
        str     r0, [r9, #0x2C]
        str     r0, [r9, #0x34]
        str     r0, [r9, #0x3C]
        dsb
@ (b118) What MWC changed that a restart doesn't put back, as the ROM's own
@ start expects it: the clock and the regulators (the cap, *MWCVoltage),
@ and the L2's prefetch.
.Lpr5:  mrs     r8, cpsr
        cpsid   i
        ldr     r4, [r11, #MW_HIST]
        cmp     r4, #0
        beq     .Lpr6
        mov     r0, #0
        str     r0, [r10, #SC_CAPMODE]
        ldr     r0, [r10, #SC_CAPPED]
        cmp     r0, #0
        movne   r12, r11
        blne    cap_off
        mov     r0, #0
        str     r0, [r10, #SC_CAPPED]
        bl      volt_final
.Lpr6:  bl      l2pf_off
        msr     cpsr_c, r8
.Lpr9:  pop     {r0-r12, pc}
        .endif
s_moved:
        mov     r0, #1                    @ (b85) and again at the next serve
        str     r0, [r11, #MW_MOVEDP]
        bl      cur_id                    @ (b107, review) &8000 not mapped
        cmp     r0, #0                    @ (lazy swapping): if the Wimp task's
        bne     2f                        @ slot changed, mark its record (if it
        mov     r0, #5                    @ has threads) unchecked till refresh_if_changed
        swi     XWimp_ReadSysInfo         @ looks at it (pmv_class holds every
        movvs   r0, #0                    @ worker meanwhile). No Wimp: the
        ldr     r1, [r11, #MW_TASKS]      @ records made outside it (0). (Its
                                          @ slot's end changed, that is:
1:      cmp     r1, #0                    @ a move of other memory, or of the
        beq     2f                        @ slot's pages, changes nothing)
        ldr     r2, [r1, #TK_WIMP]
        cmp     r2, r0
        bne     4f
        ldr     r2, [r1, #TK_HOLD]        @ (review) not a parked parent (system,
        tst     r2, #1                    @ vfork): its child shares the handle
        bne     4f
        push    {r0}
        bl      app_limit                 @ (keeps r1-r3)
        ldr     r2, [r1, #TK_LIMIT]
        cmp     r0, r2
        beq     41f
        ldr     r2, [r1, #TK_PART]        @ (b132) larger than the table: only
        cmp     r0, r2                    @ grown, as grown_only's
        ldr     r2, [r1, #TK_STALE]
        bls     42f
        cmp     r2, #1
        movne   r2, #2
        b       43f
42:     mov     r2, #1
43:     str     r2, [r1, #TK_STALE]
41:     pop     {r0}
4:      ldr     r1, [r1, #TK_NEXT]
        b       1b
2:      bl      grown_only                @ (b122) growing: when it's done
        beq     9b
        add     r1, r11, #MW_EXT
        ldr     r4, [r11, #MW_INREF]      @ (b134, review) one inside another (our
        cmp     r4, #0                    @ own claim of RMA) leaves the outer one's;
        ldrne   r4, [r1, #EX_LZSV]        @ else 0, whatever an abort left there
        mov     r0, #1
        str     r0, [r1, #EX_LZSV]
        bl      refresh_if_changed        @ (keeps r4)
        add     r1, r11, #MW_EXT
        str     r4, [r1, #EX_LZSV]
        b       9b
s_newapp:                                 @ the application space is being reused
        ldr     r0, [r11, #MW_SERVING]    @ (b130) the last program ended inside a
        cmp     r0, #0                    @ served SWI? The next serve sees that
        blne    addcb_any                 @ and ends its thread (orphans)
        bl      cur_id
        mov     r4, r0                    @ (b132)
        cmp     r0, #0
        beq     .Lna2
        bl      find_task
        cmp     r0, #0
        beq     .Lna2                     @ (b132) not a page MWC knows: the records
.Lna3:                                    @ marked all the same (this was only for
                                          @ &8000 not mapped, so a program that
                                          @ crashed could leave its record for good)
        ldr     r1, [r0, #TK_HOLD]
        tst     r1, #1
        bne     9b                        @ parked by its owner (system/vfork): theirs
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        b       9b
.Lna2:  ldr     r1, [r11, #MW_TASKS]      @ (b130) no name for it. A plain program
        mov     r3, #1                    @ that ended without MWC's exit handler
.Lna5:  cmp     r1, #0                    @ (it put its own back) has left its
        beq     .Lna6                     @ record, and this one may get its memory:
        ldr     r0, [r1, #TK_WIMP]        @ get_task and refresh_if_changed look
        ldr     r2, [r1, #TK_HOLD]
        and     r2, r2, #1                @ (not one parked by its owner)
        orrs    r0, r0, r2
        bne     .Lna7
        str     r3, [r1, #TK_NEW]
        str     r3, [r11, #MW_TASKNEW]    @ (free_dead, at the next serve)
        ldr     r2, [r1, #TK_DEAD]
        cmp     r2, #1
        bleq    addcb_any
        bl      tk_shed                   @ (b133) its table, if it has no thread
.Lna7:
        ldr     r1, [r1, #TK_NEXT]
        b       .Lna5
.Lna6:  cmp     r4, #0                    @ (b132) its page isn't any record's: no
        bne     9b                        @ more to do
        bl      env_task                  @ (b124) its exit handler names it (a
        cmp     r0, #0                    @ task kept past Wimp_CloseDown has no
        bne     .Lna3                     @ Wimp handle now)
        mov     r0, #5                    @ (b85) &8000 not mapped (lazy task
        swi     XWimp_ReadSysInfo         @ swapping): the record by the Wimp
        bvs     9b                        @ task now, as WimpCloseDown does (not
        cmp     r0, #0                    @ cur_idt: the slot is being replaced)
        beq     9b
        ldr     r1, [r11, #MW_TASKS]
.Lna4:  cmp     r1, #0
        beq     9b
        ldr     r2, [r1, #TK_WIMP]
        cmp     r2, r0
        movne   r2, r1
        ldrne   r1, [r2, #TK_NEXT]
        bne     .Lna4
        mov     r0, r1
        b       .Lna3
s_closedown:
        ldr     r4, [r11, #MW_TASK]       @ (0.47b) MWC's own task closing
        cmp     r4, r2
        moveq   r4, #0
        streq   r4, [r11, #MW_TASK]
        cmp     r0, #0
        bne     9b
        mov     r4, r2
        cmp     r4, #0
        beq     9b
        ldr     r0, [r11, #MW_HOLD]       @ (0.13) the task that has core 0?
        eor     r0, r0, r4
        movs    r0, r0, lsl #16
        moveq   r0, #1
        streq   r0, [r11, #MW_C0CLOSED]
        bl      c0_forget                 @ (r2: its core-0 time goes)
1:      bl      cur_id                    @ a task with no Wimp handle (a plain
        mov     r5, r0                    @ program) ends with the task paged in
        ldr     r0, [r11, #MW_TASKS]
2:      cmp     r0, #0
        beq     9b
        ldr     r1, [r0, #TK_WIMP]
        cmp     r1, r4
        beq     21f
        cmp     r1, #0
        bne     22f
        ldr     r1, [r0, #TK_ID]
        cmp     r1, r5
        cmpne   r5, #0
        beq     21f
22:     ldr     r0, [r0, #TK_NEXT]
        b       2b
21:     cmp     r5, #0                    @ (no task paged in: not that one)
        ldreq   r1, [r0, #TK_WIMP]
        cmpeq   r1, #0
        beq     22b
        ldr     r1, [r0, #TK_EXITSET]     @ (b88) the task calls Wimp_CloseDown
        cmp     r1, #0                    @ itself (r0 = 0) and goes on running:
        beq     23f                       @ on one core its threads would too,
        ldr     r1, [r0, #TK_ID]          @ till it exits (UnixLib's P125: a
        cmp     r5, #0                    @ thread ended holding its lock hung
        cmpne   r1, r5                    @ core 0). (b124: &8000 not mapped,
        bne     23f                       @ r5 = 0: the handler alone says.)
                                          @ So if MWC's exit handler is
        push    {r0}                      @ still the current one (it ends them
        mov     r0, #11                   @ at OS_Exit), keep the threads; it is
        mov     r1, #0                    @ a plain program from now on. Else
        mov     r2, #0                    @ (handler replaced) end them now, as
        mov     r3, #0                    @ before
        swi     XOS_ChangeEnvironment
        pop     {r0}
        bvs     23f
        adrl    r3, exit_h
        cmp     r1, r3
        cmpeq   r2, r0
        bne     23f
        mov     r1, #0
        str     r1, [r0, #TK_WIMP]
        ldr     r1, [r11, #MW_KEPTCD]
        add     r1, r1, #1
        str     r1, [r11, #MW_KEPTCD]
        b       22b
23:
        bl      stale_serve               @ (b118)
        ldr     r1, [r11, #MW_SERVING]    @ core 0 running one of its SWIs?
        cmp     r1, #0
        beq     3f
        ldr     r1, [r1, #T_TASK]
        cmp     r1, r0
        bne     3f
        mov     r1, #0                    @ then kill only
        bl      kill_some
        b       9b
3:      mov     r6, r0
        bl      free_task
        ldr     r0, [r11, #MW_FREED]
        add     r0, r0, #1
        str     r0, [r11, #MW_FREED]
        ldr     r0, [r11, #MW_TASKS]      @ (b124) still listed (a core didn't
31:     cmp     r0, #0                    @ let go in 125 ms): on to the next,
        beq     1b                        @ not the same one again and again
        cmp     r0, r6
        beq     22b
        ldr     r0, [r0, #TK_NEXT]
        b       31b
s_unsafe:
        ldr     r0, [r11, #MW_UNSAFE]
        add     r0, r0, #1
        str     r0, [r11, #MW_UNSAFE]
        ldr     r0, [r11, #MW_HPAGES]     @ (0.43) what is being moved:
        add     r0, r0, r3                @ r2 = block (page, logical,
        str     r0, [r11, #MW_HPAGES]     @ physical), r3 = entries
        mov     r4, #0
1:      cmp     r4, r3
        bhs     3f
        add     r5, r4, r4, lsl #1
        add     r5, r2, r5, lsl #2
        ldr     r5, [r5, #4]              @ logical address
        cmn     r5, #1
        cmpne   r5, #0x1000               @ (b108, review) 'Nowhere' is &1000
        beq     11f
        cmp     r5, #0x20000000           @ (b87) or at 'Nowhere' (not
        bhs     12f                       @ really mapped there): counted as
        b       13f                       @ not mapped too
12:     ldr     r6, [r11, #MW_L1PT]
        lsr     r7, r5, #20
        ldr     r6, [r6, r7, lsl #2]
        and     r7, r6, #3
        cmp     r7, #0
        beq     11f
        cmp     r7, #1
        bne     13f
        ldr     r6, [r11, #MW_L2PT]
        lsr     r7, r5, #12
        ldr     r6, [r6, r7, lsl #2]
        tst     r6, #3
        bne     13f
11:     ldr     r6, [r11, #MW_HNONE]
        add     r6, r6, #1
        str     r6, [r11, #MW_HNONE]
        b       2f
13:
        cmp     r5, #0x20000000
        ldrlo   r6, [r11, #MW_HLOW]
        addlo   r6, r6, #1
        strlo   r6, [r11, #MW_HLOW]
2:      add     r4, r4, #1
        b       1b
3:      bl      lost_note                 @ (b126)
        add     r1, r11, #MW_EXT          @ (b109) every page cleaned unless
        mvn     r0, #0                    @ pmv_class finds which a private
        str     r0, [r1, #EX_FMASK]       @ table maps
        ldr     r0, [r11, #MW_HDEPTH]     @ (b107) hold only what has to be:
        add     r1, r0, #1                @ the outermost move of up to 4
        str     r1, [r11, #MW_HDEPTH]     @ pages, classified (pmv_class);
        cmp     r0, #0                    @ a nested one holds every worker
        bne     3f
        str     r0, [r11, #MW_HKIND]      @ (all workers unless shown otherwise)
        cmp     r3, #4
        bls     8f
3:      add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0BIG]
        add     r0, r0, #1
        str     r0, [r1, #EX_K0BIG]
        b       4f
8:      add     r1, r11, #MW_EXT          @ (b107) narrowing off: every
        ldr     r0, [r1, #EX_PHMODE]      @ worker, as before
        cmp     r0, #0
        beq     4f
        RDCNT   r4, r5                    @ (b109) timed
        bl      pmv_class
        str     r0, [r11, #MW_HKIND]
        push    {r0, r2, r3}
        RDCNT   r0, r1
        sub     r0, r0, r4
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TCLASS]
        add     r2, r2, r0
        str     r2, [r1, #EX_TCLASS]
        pop     {r0, r2, r3}
        cmp     r0, #1
        blo     4f                        @ 0: every worker, as before
        bhi     5f                        @ 2: no worker can reach the pages
        ldr     r0, [r11, #MW_HNARR]      @ 1: the tasks marked (TK_HOLD bit 2)
        add     r0, r0, #1
        str     r0, [r11, #MW_HNARR]
        RDCNT   r0, r1                    @ (b109) timed to Safe
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_TNH0]
        mov     r4, r0
        mvn     r0, #0                    @ (review) one wait for them all
        bl      wait_idle
        push    {r0, r2, r3}              @ (b109) the wait, timed
        RDCNT   r0, r1
        sub     r0, r0, r4
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TWAIT]
        add     r2, r2, r0
        str     r2, [r1, #EX_TWAIT]
        pop     {r0, r2, r3}
        cmp     r0, #0
        ldrne   r0, [r11, #MW_UNSTO]
        addne   r0, r0, #1
        strne   r0, [r11, #MW_UNSTO]
        b       6f
5:      ldr     r0, [r11, #MW_HSKIP]
        add     r0, r0, #1
        str     r0, [r11, #MW_HSKIP]
        b       6f
4:      bl      hold_all
6:      ldr     r2, [sp, #8]              @ (b108) the threads are off the
        ldr     r3, [sp, #12]             @ cores: the pages out of every cache
        RDCNT   r4, r5                    @ (b109) timed
        bl      pmv_clean
        RDCNT   r0, r1
        sub     r0, r0, r4
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r2, [r1, #EX_TCLU]
        add     r2, r2, r0
        str     r2, [r1, #EX_TCLU]
        b       9b
s_safe: ldr     r2, [sp, #8]
        ldr     r3, [sp, #12]
        ldr     r4, [sp, #16]
        RDCNT   r5, r6                    @ (b109) timed
        bl      pmv_reclean               @ (b108) keeps r1-r12
        RDCNT   r0, r1
        sub     r0, r0, r5
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r5, [r1, #EX_TCLS]
        add     r5, r5, r0
        str     r5, [r1, #EX_TCLS]
        ldr     r2, [sp, #8]              @ (r2-r4 as given)
        ldr     r3, [sp, #12]
        ldr     r4, [sp, #16]
        ldr     r0, [r11, #MW_HDEPTH]     @ (b107) the outermost move, and no
        cmp     r0, #1                    @ private table held its pages (nor
        ldreq   r0, [r11, #MW_HKIND]      @ could gain them: a new one made it
        cmpeq   r0, #2                    @ kind 0): nothing to patch, so no
        bne     1f                        @ table walk and no requeue of every
        ldr     r0, [r11, #MW_SAFE]       @ running thread (bump_gen); drop
        add     r0, r0, #1                @ translations as pages_safe's fast
        str     r0, [r11, #MW_SAFE]
        mov     r0, #0
        dsb
        mcr     p15, 0, r0, c8, c3, 0     @ TLBIALLIS   path does
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
        b       2f
1:      RDCNT   r5, r6                    @ (b109) timed
        bl      pages_safe_n
        RDCNT   r0, r1
        sub     r0, r0, r5
        T2US    r0, r0, r1, r11
        add     r1, r11, #MW_EXT
        ldr     r5, [r1, #EX_TPSAFE]
        add     r5, r5, r0
        str     r5, [r1, #EX_TPSAFE]
2:      ldr     r10, [r11, #MW_SC]
        ldr     r0, [r11, #MW_HDEPTH]     @ (b107) the outermost move ends:
        subs    r0, r0, #1                @ let go of what it held. (A Safe
        movmi   r0, #0                    @ with none outstanding, e.g. MWC
        str     r0, [r11, #MW_HDEPTH]     @ loaded mid-move, or an inner one:
        bne     .Lsf_all                  @ every worker's hold, as before)
        ldr     r1, [r11, #MW_HKIND]
        mov     r0, #0
        str     r0, [r11, #MW_HKIND]
        cmp     r1, #0
        beq     .Lsf_all
        cmp     r1, #1
        bne     5f
        bl      pmv_unmark
        RDCNT   r0, r1                    @ (b109) the narrowed hold's time
        add     r2, r11, #MW_EXT
        ldr     r3, [r2, #EX_TNH0]
        sub     r0, r0, r3
        T2US    r0, r0, r1, r11
        ldr     r1, [r2, #EX_TNH]
        add     r1, r1, r0
        str     r1, [r2, #EX_TNH]
        ldr     r1, [r2, #EX_TNHMAX]
        cmp     r0, r1
        strhi   r0, [r2, #EX_TNHMAX]
        b       5f
.Lsf_all:
        ldr     r0, [r10, #SC_HOLD]
        subs    r0, r0, #1
        movmi   r0, #0
        str     r0, [r10, #SC_HOLD]
        bne     5f                        @ (0.43) the hold ends: time it
        RDCNT    r1, r2
        ldr     r2, [r11, #MW_HOLDT0]
        sub     r1, r1, r2                @ ticks
        T2US    r1, r1, r2, r11           @ -> microseconds
        cmp     r2, #0                    @ (b65) flags as before b61
        ldr     r2, [r11, #MW_HOLDT]
        add     r2, r2, r1
        str     r2, [r11, #MW_HOLDT]
        ldr     r2, [r11, #MW_HOLDMAX]
        cmp     r1, r2
        strhi   r1, [r11, #MW_HOLDMAX]
5:      bl      bump_rel
        b       9b

@ =========================================================================
@ *Commands. r0 = tail, r1 = parameters, r12 = private word. Keep r7-r11.
cmd_info:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldr     r10, [r11, #MW_SC]
        cmp     r1, #0                    @ (0.40) *MWCInfo reset
        beq     1f
        ldrb    r1, [r0]
        orr     r1, r1, #0x20
        cmp     r1, #'r'
        bne     1f
        add     r1, r11, #MW_STABO
        add     r2, r11, #MW_KCTL0        @ (the table only)
        mov     r0, #0
2:      str     r0, [r1], #4
        cmp     r1, r2
        blo     2b
        add     r1, r11, #MW_KCTL0        @ (0.43) and the page-move holds
        add     r1, r1, #MW_HOLDN-MW_KCTL0
        add     r2, r11, #3840            @ (0.47b) MW_CLREND: not MWC's
        add     r2, r2, #MW_CLREND-3840   @ task's own words
3:      str     r0, [r1], #4
        cmp     r1, r2
        blo     3b
        add     r1, r11, #MW_LATSUM       @ (0.47) and the wait and core-0
        sub     r1, r1, #4                @ times (MW_LATN..MW_SRVMAX), with
        add     r2, r11, #MW_SRVMAX       @ (offsets split to be ARM
        add     r2, r2, #4                @ immediates)
4:      str     r0, [r1], #4              @ the longest's SWIs, so the whole
        cmp     r1, r2                    @ "waits for core 0" line restarts
        blo     4b                        @ with the table
        str     r0, [r11, #MW_LATMAXN]
        str     r0, [r11, #MW_SRVMAXN]
        add     r1, r11, #MW_EXT          @ (b107, review) and why page moves
        add     r2, r1, #EX_K0BIG+4       @ held every worker
        add     r1, r1, #EX_K0ORPH
5:      str     r0, [r1], #4
        cmp     r1, r2
        blo     5b
        str     r0, [r11, #MW_FREEN]      @ (b80) with "serving paused"
        add     r1, r11, #MW_EXT
        str     r0, [r1, #EX_RIDLE]       @ (b119)
        str     r0, [r1, #EX_BMN]         @ (b132)
        str     r0, [r1, #EX_BMR]
        str     r0, [r1, #EX_GROWN]
        str     r0, [r1, #EX_SHED]
        str     r0, [r11, #MW_BOOSTN]     @ and the clock holds
        PS      "MWC: forwarded SWI table and page-move holds cleared"
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
1:      VER_INFO
        ldr     r0, [r11, #MW_NW]
        bl      pdec
        .ifdef  PLAT_A9
        PS      " worker cores, EPIT2 counter "
        .else
        PS      " worker cores, generic timer "
        .endif
        ldr     r0, [r11, #MW_FREQ]
        bl      pdec
        PS      " Hz, worker block &"
        ldr     r0, [r11, #MW_WB]
        bl      phex
        ldr     r0, [r11, #MW_REUSED]
        cmp     r0, #1
        bne     11f
        PS      " (cores started by an earlier load)"
11:     cmp     r0, #2
        bne     1f
        PS      " (cores moved here from an older MWC)"
1:      bl      pnl
        mov     r7, #1
2:      ldr     r0, [r11, #MW_WB]
        add     r0, r0, #WH_D2
        ldr     r8, [r0, r7, lsl #2]
        PS      "  core "
        mov     r0, r7
        bl      pdec
        add     r0, r10, #SC_CUR
        ldr     r0, [r0, r7, lsl #2]
        cmp     r0, #0
        beq     3f
        PS      ": running &"
        bl      phex
        b       4f
3:      PS      ": idle"
4:      PS      ", ticks "
        ldr     r0, [r8, #D2_TICKS]
        bl      pdec
        PS      " ("                      @ (0.47b)
        ldr     r0, [r8, #D2_FASTT]
        bl      pdec
        PS      " ran on)"
        PS      ", runs "
        ldr     r0, [r8, #D2_RUNS]
        bl      pdec
        PS      ", waits for work "
        ldr     r0, [r8, #D2_WFES]
        bl      pdec
        PS      ", queue looks "
        ldr     r0, [r8, #D2_POPS]
        bl      pdec
        PS      ", SWIs sent to core 0 "
        ldr     r0, [r8, #D2_FWDS]
        bl      pdec
        PS      " (monotonic time read here "  @ (b107)
        ldr     r0, [r8, #D2_MONON]
        bl      pdec
        PS      ")"
        PS      ", thread faults "
        ldr     r0, [r8, #D2_TFAULTS]
        bl      pdec
        PS      " (handed to the thread "
        ldr     r0, [r8, #D2_FDELIV]
        bl      pdec
        PS      ")"
        PS      ", other IRQs "
        ldr     r0, [r8, #D2_OTHER]
        bl      pdec
        .ifdef  PLAT_A9
        PS      ", doorbells "            @ (b75)
        ldr     r0, [r8, #D2_DBW]
        bl      pdec
        .endif
        add     r9, r10, r7, lsl #4       @ (b74) start latency
        add     r9, r9, #SC_QW
        PS      "; starts with a worker idle "
        ldr     r0, [r9, #0]
        bl      pdec
        ldr     r1, [r9, #0]
        cmp     r1, #0
        beq     .Lqwp9
        PS      ", average "
        ldr     r1, [r9, #0]
        ldr     r0, [r9, #8]
        cmp     r0, #0
        ldr     r0, [r9, #4]
        mvnne   r0, #0
        DIVU    r0, r0, r1
        bl      ticks_us
        bl      pdec
        PS      " us, longest "
        ldr     r0, [r9, #12]
        bl      ticks_us
        bl      pdec
        PS      " us"
.Lqwp9:
        ldr     r0, [r8, #D2_FAULT]
        cmp     r0, #0
        beq     5f
        PS      ". CORE STOPPED: exception "
        bl      pdec
        PS      " at &"
        ldr     r0, [r8, #D2_F_LR]
        bl      phex
        PS      ", DFSR &"
        ldr     r0, [r8, #D2_DFSR]
        bl      phex
        PS      ", DFAR &"
        ldr     r0, [r8, #D2_DFAR]
        bl      phex
5:      bl      pnl
        add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     2b
        PS      "  CPU clock: "           @ (b78)
        ldr     r0, [r11, #MW_BOOSTOK]
        cmp     r0, #0
        bne     .Lck1
        PS      "Portable_Speed2 not available"
        b       .Lck9
.Lck1:  PS      "'slow' held at 'fast' while workers had work "
        ldr     r0, [r11, #MW_BOOSTN]
        bl      pdec
        PS      " times; held now: "
        ldr     r0, [r11, #MW_BOOSTED]
        bl      pdec
.Lck9:  bl      pnl
        PS      "  threads: "
        ldr     r0, [r10, #SC_LIVE]
        bl      pdec
        PS      " live, "
        ldr     r0, [r11, #MW_CREATED]
        bl      pdec
        PS      " created, "
        ldr     r0, [r10, #SC_DONE]
        bl      pdec
        PS      " finished, "
        ldr     r0, [r10, #SC_KILLS]
        bl      pdec
        PS      " killed, "
        ldr     r0, [r10, #SC_FAULTS]
        bl      pdec
        PS      " faulted"
        ldr     r0, [r11, #MW_ERRN]       @ (b70)
        cmp     r0, #0
        beq     1f
        PS      "; MWC SWI errors "
        bl      pdec
        PS      " (last: SWI +"
        ldr     r0, [r11, #MW_ERRSWI]
        bl      pdec
        PS      ", error &"
        ldr     r0, [r11, #MW_ERRNUM]
        bl      phex
        PS      ")"
1:
        .ifdef  PLAT_A9
        ldr     r0, [r11, #MW_TPRO0]      @ (b71)
        cmp     r0, #0
        beq     2f
        PS      "; core 0's TPIDRURO was &"
        bl      phex
        PS      " (cleared)"
2:      bl      pnl                       @ (b95)
        PS      "  Cortex-A9 errata bits (diagnostic register), before -> after:"
        push    {r4, r5}
        add     r4, r11, #4032
        add     r4, r4, #MW_DIAG-4032
        mov     r5, #0
3:      PS      " core "
        mov     r0, r5
        bl      pdec
        PS      " &"
        ldr     r0, [r4], #4
        bl      phex
        PS      " -> &"
        ldr     r0, [r4], #4
        bl      phex
        add     r5, r5, #1
        cmp     r5, #4
        blo     3b
        pop     {r4, r5}
        PS      "; SCU diagnostic (764369) &"
        ldr     r0, [r11, #MW_SCUD]
        bl      phex
        PS      " -> &"
        ldr     r0, [r11, #MW_SCUD+4]
        bl      phex
        PS      "; L2C-310 ID &"          @ (b113) its settings: AUX_CTRL (bits
        adrl    r0, a9_l2va               @ 28/29 data/instruction prefetch),
        ldr     r1, [r0]                  @ Prefetch Control (&F60: bit 30 double
        cmp     r1, #0                    @ linefill, 29/28 prefetch, 0-4 offset),
        beq     1f                        @ Power Control (&F80)
        ldr     r0, [r1, #0]
        bl      phex
        PS      " ctrl &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        ldr     r0, [r1, #0x100]
        bl      phex
        PS      " aux &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        ldr     r0, [r1, #0x104]
        bl      phex
        PS      " prefetch &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        add     r1, r1, #0xF00
        ldr     r0, [r1, #0x60]
        bl      phex
        PS      " power &"
        adrl    r0, a9_l2va
        ldr     r1, [r0]
        add     r1, r1, #0xF00
        ldr     r0, [r1, #0x80]
        bl      phex
        PS      " (prefetch at load &"    @ (b115)
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L2PF0]
        bl      phex
        PS      " -> &"
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L2PF1]
        bl      phex
        PS      ")"
1:      PS      "; GPT_CR &"              @ (b110) WAITEN (bit 3): the clock counts in WAIT
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_GPTCR]
        bl      phex
        PS      " -> &"
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_GPTCR+4]
        bl      phex
        PS      "; CPU clock "            @ (b111) and the slices that follow it
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_ARMKHZ]
        mov     r1, #1000
        DIVU    r0, r0, r1
        bl      pdec
        PS      " MHz, slice "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_SLICE]
        cmp     r0, #0                    @ (none yet: the load's)
        ldreq   r0, [r11, #MW_PTFREQ]
        moveq   r1, #1000
        beq     1f
        bl      pdec
        b       2f
1:      DIVU    r0, r0, r1
        bl      pdec
2:
        PS      " ticks (measured at load "
        ldr     r0, [r11, #MW_PTFREQ]
        mov     r1, #1000
        DIVU    r0, r0, r1
        bl      pdec
        PS      "), changed "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_SLICEN]
        bl      pdec
        PS      " times"
        .endif
        bl      pnl
        bl      info_flog
        bl      info_c0
        PS      "  futex sleeps "
        ldr     r0, [r10, #SC_WAITS]
        bl      pdec
        PS      ", wakes "
        ldr     r0, [r10, #SC_WAKES]
        bl      pdec
        PS      ", timeouts "
        ldr     r0, [r10, #SC_TIMEOUTS]
        bl      pdec
        PS      "; waits not slept: word changed "  @ (0.37)
        ldr     r0, [r10, #SC_FWNE]
        bl      pdec
        PS      ", deadline passed "
        ldr     r0, [r10, #SC_FWPAST]
        bl      pdec
        PS      ", word unreadable "
        ldr     r0, [r10, #SC_FWBAD]
        bl      pdec
        PS      "; low threads stopped for higher ones "  @ (b118)
        ldr     r0, [r10, #SC_PREN]
        bl      pdec
        bl      pnl                       @ (0.39)
        PS      "  code syncs on workers (OS_SynchroniseCodeAreas): by address "
        ldr     r0, [r10, #SC_SYNCR]
        bl      pdec
        PS      ", whole asked for "
        ldr     r0, [r10, #SC_SYNCW]
        bl      pdec
        PS      ", range done whole "
        ldr     r0, [r10, #SC_SYNCX]
        bl      pdec
        bl      pnl
        PS      "  SWIs for core 0 "
        ldr     r0, [r10, #SC_FWDS]
        bl      pdec
        PS      ", served "
        ldr     r0, [r11, #MW_SERVED]
        bl      pdec
        PS      ", doorbells "
        ldr     r0, [r11, #MW_IRQS]
        bl      pdec
        PS      ", callbacks "
        ldr     r0, [r11, #MW_CBRUNS]
        bl      pdec
        PS      ", serving paused at the limit "
        ldr     r0, [r11, #MW_DEFERS]
        bl      pdec
        PS      " (ended early, core 0 idle: "
        add     r0, r11, #MW_EXT          @ (b119)
        ldr     r0, [r0, #EX_RIDLE]
        bl      pdec
        PS      "; serves with no limit, core 0's task waiting for its threads: "
        ldr     r0, [r11, #MW_FREEN]
        bl      pdec
        PS      ")"
        PS      ", file calls left while USB waited "
        add     r0, r11, #MW_EXT          @ (b118)
        ldr     r0, [r0, #EX_USBHC]
        bl      pdec
        PS      ", core-0 waits not slept for a callback "
        ldr     r0, [r11, #MW_C0WCB]
        bl      pdec
        PS      "; V3DRender GPU waits "
        ldr     r0, [r11, #MW_UPCN]
        bl      pdec
        PS      ", SWIs served inside them "
        ldr     r0, [r11, #MW_UPCSRV]
        bl      pdec
        PS      ", GPU waits left for later "
        ldr     r0, [r11, #MW_UPCSKIP]
        bl      pdec
        PS      " (GPU closes "
        ldr     r0, [r11, #MW_SKIPT]
        bl      pdec
        PS      ", sync-file waits "
        ldr     r0, [r11, #MW_SKIPR]
        bl      pdec
        PS      ", not readable "
        ldr     r0, [r11, #MW_SKIPA]
        bl      pdec
        PS      "; probed: done "
        ldr     r0, [r11, #MW_PRBN]
        bl      pdec
        PS      ", not done "
        ldr     r0, [r11, #MW_PRBD]
        bl      pdec
        PS      ")"
        ldr     r0, [r11, #MW_UPCV]
        cmp     r0, #0
        bne     7f
        PS      " (not on UpCallV)"
7:
        ldr     r0, [r11, #MW_FILTER]
        cmp     r0, #0
        bne     6f
        PS      " (no Wimp filter)"
6:      bl      pnl
        ldr     r5, [r11, #MW_INLOGN]     @ (0.24) the last SWIs served inside
        cmp     r5, #0                    @ GPU waits (SWI/r1), newest first
        beq     69f
        PS      "  served inside GPU waits, the last:"
        mov     r6, #8
        cmp     r5, #8
        movlo   r6, r5
68:     sub     r5, r5, #1
        and     r0, r5, #7
        add     r7, r11, r0, lsl #3
        add     r7, r7, #MW_INLOG-1024
        add     r7, r7, #1024
        PS      " &"
        ldr     r0, [r7]
        bl      phex
        PS      "/&"
        ldr     r0, [r7, #4]
        bl      phex
        subs    r6, r6, #1
        bne     68b
        bl      pnl
69:     bl      info_late
        PS      "  L1 caches cleaned on every core (b120): "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L1N]
        bl      pdec
        PS      " times, longest "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L1MAX]
        bl      pdec
        PS      " us; a worker didn't answer "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_L1BAD]
        bl      pdec
        bl      pnl
        PS      "  waits for core 0: "        @ (0.16)
        ldr     r0, [r11, #MW_LATN]
        bl      pdec
        PS      ", average "
        ldr     r0, [r11, #MW_LATSUM]
        ldr     r1, [r11, #MW_LATN]
        cmp     r1, #0
        DIVUNE  r0, r0, r1
        bl      pdec
        PS      " us, longest "
        ldr     r0, [r11, #MW_LATMAX]
        bl      pdec
        PS      " us (SWI &"
        ldr     r0, [r11, #MW_LATMAXN]
        bl      phex
        PS      ", called from pc &"      @ (0.46a)
        ldr     r0, [r11, #MW_LATMAXPC]
        bl      phex
        PS      " lr &"
        ldr     r0, [r11, #MW_LATMAXLR]
        bl      phex
        PS      "); under 10 us "
        ldr     r0, [r11, #MW_LATB0]
        bl      pdec
        PS      ", 100 us "
        ldr     r0, [r11, #MW_LATB1]
        bl      pdec
        PS      ", 1 ms "
        ldr     r0, [r11, #MW_LATB2]
        bl      pdec
        PS      ", 10 ms "
        ldr     r0, [r11, #MW_LATB3]
        bl      pdec
        PS      ", longer "
        ldr     r0, [r11, #MW_LATB4]
        bl      pdec
        bl      pnl
        PS      "  core 0 ran them in average "
        ldr     r0, [r11, #MW_SRVSUM]
        ldr     r1, [r11, #MW_LATN]
        cmp     r1, #0
        DIVUNE  r0, r0, r1
        bl      pdec
        PS      " us, longest "
        ldr     r0, [r11, #MW_SRVMAX]
        bl      pdec
        PS      " us (SWI &"
        ldr     r0, [r11, #MW_SRVMAXN]
        bl      phex
        PS      "); doorbells with core 0 in user mode "
        ldr     r0, [r11, #MW_DBUSR]
        bl      pdec
        PS      ", elsewhere "
        ldr     r0, [r11, #MW_DBOTH]
        bl      pdec
        bl      pnl
        bl      info_swis                 @ (0.40)
        ldr     r0, [r11, #MW_WSN]        @ (0.16b)
        cmp     r0, #0
        beq     39f
        PS      "  core 0 while a forwarded SWI waited over 1 ms ("
        bl      pdec
        PS      " samples), the last:"
        bl      pnl
        ldr     r5, [r11, #MW_WSN]
        mov     r6, #4
        cmp     r5, #4
        movlo   r6, r5
31:     sub     r5, r5, #1
        and     r0, r5, #3
        add     r7, r11, r0, lsl #4
        add     r7, r7, #MW_WSMP
        PS      "    pc &"
        ldr     r0, [r7, #0]
        bl      phex
        PS      " mode &"
        ldr     r0, [r7, #4]
        and     r0, r0, #0xFF
        bl      phex
        ldr     r0, [r7, #0]
        bl      pmod
        PS      "; SWI &"
        ldr     r0, [r7, #12]
        bl      phex
        PS      " had waited "
        ldr     r0, [r7, #8]
        bl      pdec
        PS      " us"
        bl      pnl
        subs    r6, r6, #1
        bne     31b
39:
        PS      "  workers held for page moves (Service_PagesUnsafe to Safe): "
        ldr     r0, [r11, #MW_HOLDN]      @ (0.43)
        bl      pdec
        PS      " times, "
        ldr     r0, [r11, #MW_HOLDT]
        bl      pdec
        PS      " us in all, longest "
        ldr     r0, [r11, #MW_HOLDMAX]
        bl      pdec
        PS      " us; pages "
        ldr     r0, [r11, #MW_HPAGES]
        bl      pdec
        PS      " (mapped below 512 MB "
        ldr     r0, [r11, #MW_HLOW]
        bl      pdec
        PS      ", not mapped "
        ldr     r0, [r11, #MW_HNONE]
        bl      pdec
        PS      ")"
        bl      pnl
        PS      "  page moves (b107; narrowing "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_PHMODE]
        cmp     r0, #0
        bne     44f
        PS      "off, MWC$PageHold all at load: every worker held for every move): only the tasks that map them held "
        b       45f
44:     PS      "on, the default; MWC$PageHold all turns it off): only the tasks that map them held "
45:
        ldr     r0, [r11, #MW_HNARR]
        bl      pdec
        PS      ", no worker held (none can reach the pages) "
        ldr     r0, [r11, #MW_HSKIP]
        bl      pdec
        PS      ", made whole (new table meanwhile) "
        ldr     r0, [r11, #MW_HESC]
        bl      pdec
        PS      "; cleaned out of the caches first (b108) "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLN]
        bl      pdec
        PS      " (at 'Nowhere' "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLNOW]
        bl      pdec
        PS      ", not cleaned "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLFAIL]
        bl      pdec
        PS      "), again at Safe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLSAFE]
        bl      pdec
        PS      ", slot pages as threads ended "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLEXIT]
        bl      pdec
        PS      "; (b109) skipped (no private table maps them) "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLSKIP]
        bl      pdec
        PS      "; time cleaning at Unsafe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TCLU]
        bl      pdec
        PS      " us, at Safe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TCLS]
        bl      pdec
        PS      " us; narrowed holds "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TNH]
        bl      pdec
        PS      " us in all, longest "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TNHMAX]
        bl      pdec
        PS      " us (pmv_class "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TCLASS]
        bl      pdec
        PS      " us, waiting for threads "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TWAIT]
        bl      pdec
        PS      " us, pages_safe "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TPSAFE]
        bl      pdec
        PS      " us; narrowed moves patched straight from the list "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_PFAST]
        bl      pdec
        PS      "; doorbells rung "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_DBHOLD]
        bl      pdec
        PS      ", doorbell device ID "    @ (0 BCM2836 mailbox, 1 GIC)
        ldr     r0, [r11, #MW_DB]
        cmp     r0, #0
        ldrhne  r0, [r0, #2]
        bl      pdec
        PS      "); slots cleaned as threads ended "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_NEXIT]
        bl      pdec
        PS      " times, "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TEXIT]
        bl      pdec
        PS      " us"
        .ifdef  PLAT_A9
        PS      " (L2 by way "            @ (b112)
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_CLWAY]
        bl      pdec
        PS      " times, longest "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_TWAYMAX]
        bl      pdec
        PS      " us with IRQs off)"
        .endif
        PS      "; core 0 ACTLR &"
        mrc     p15, 0, r0, c1, c0, 1
        bl      phex
        .ifdef  PLAT_A9
        PS      ", SCU diagnostic &"      @ (erratum 764369: bit 0)
        adrl    r0, a9_gtva
        ldr     r0, [r0]
        cmp     r0, #0
        subne   r0, r0, #0x200            @ the SCU (CBAR+0)
        ldrne   r0, [r0, #0x30]
        bl      phex
        .endif
        PS      "; every worker held because: table no task lists "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0ORPH]
        ldr     r1, [r1, #EX_K0TTB]
        add     r0, r0, r1
        bl      pdec
        PS      ", kernel maps a page high "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0HIGH]
        bl      pdec
        PS      ", page not in a table or the free pool "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0CAM]
        bl      pdec
        PS      ", slot change unchecked "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0MOVED]
        bl      pdec
        PS      " (only grown, so not held for that: "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_GROWN]
        bl      pdec
        PS      ")"
        PS      ", over 4 pages or nested "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0BIG]
        bl      pdec
        PS      ", other "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_K0ENT]
        ldr     r1, [r1, #EX_K0NOFP]
        add     r0, r0, r1
        bl      pdec
        ldr     r0, [r11, #MW_ORPHAN]
        cmp     r0, #0
        beq     43f
        PS      "; every worker held from now (a table may be in use that no task lists)"
43:     bl      pnl
        PS      "  page moves with no private table to patch "
        ldr     r0, [r11, #MW_PFAST]      @ (0.44)
        bl      pdec
        PS      "; no table searched, as the page map has none of the pages "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_BMN]
        bl      pdec
        PS      ", page map made again "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_BMR]
        bl      pdec
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_SHED]
        PS      ", ended programs' tables given back "
        bl      pdec
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_BM]
        cmp     r0, #0
        bne     44f
        PS      " (no page map)"
44:
        PS      "; SWIs served in another task's turn (no Wimp context needed) "
        ldr     r0, [r11, #MW_ANYT]
        bl      pdec
        ldr     r0, [r11, #MW_TASK]       @ (0.47b)
        cmp     r0, #0
        ble     41f
        PS      "; MWC's Wimp task woke "
        ldr     r0, [r11, #MW_TWAKES]
        bl      pdec
        PS      " times"
        b       42f
41:     PS      "; MWC's Wimp task not running"
42:
        bl      pnl
        ldr     r0, [r11, #MW_WITO]       @ (0.47) only when any happened
        ldr     r1, [r11, #MW_UNSTO]
        orr     r0, r0, r1
        ldr     r1, [r11, #MW_PSNORMA]
        orrs    r0, r0, r1
        beq     2f
        PS      "  workers not idle after 125 ms: at a table refresh "
        ldr     r0, [r11, #MW_WITO]
        bl      pdec
        PS      " (old table kept), at a page move "
        ldr     r0, [r11, #MW_UNSTO]
        bl      pdec
        PS      "; page moves patched with no RMA for the pairs "
        ldr     r0, [r11, #MW_PSNORMA]
        bl      pdec
        bl      pnl
2:
        ldr     r0, [r11, #MW_LKN]        @ (0.45)
        cmp     r0, #0
        beq     1f
        PS      "  SCHEDULER LOCK TAKEN FROM A STUCK HOLDER "
        bl      pdec
        PS      " times; last held by core+1 "
        ldr     r0, [r11, #MW_LKOWN]
        bl      pdec
        PS      ", its exception "
        ldr     r0, [r11, #MW_LKFLT]
        bl      pdec
        PS      " at &"
        ldr     r0, [r11, #MW_LKLR]
        bl      phex
        PS      " (spsr &"
        ldr     r0, [r11, #MW_LKSPSR]
        bl      phex
        PS      ", DFAR &"
        ldr     r0, [r11, #MW_LKFAR]
        bl      phex
        PS      ")"
        bl      pnl
1:
        PS      "  pages moved: unsafe "
        ldr     r0, [r11, #MW_UNSAFE]
        bl      pdec
        PS      ", safe "
        ldr     r0, [r11, #MW_SAFE]
        bl      pdec
        PS      ", table entries patched "
        ldr     r0, [r11, #MW_PATCHED]
        bl      pdec
        PS      "; tasks ended by the OS "
        ldr     r0, [r11, #MW_FREED]
        bl      pdec
        PS      "; kept past Wimp_CloseDown till exit "
        ldr     r0, [r11, #MW_KEPTCD]
        bl      pdec
        PS      "; threads ended whose SWI on core 0 never came back "
        add     r1, r11, #MW_EXT
        ldr     r0, [r1, #EX_ORPHN]
        bl      pdec
        bl      pnl
        ldr     r0, [r11, #MW_HDEPTH]     @ (b126)
        cmp     r0, #0
        beq     1f
        PS      "  a page move hasn't ended: "
        add     r4, r11, #MW_EXT
        ldr     r0, [r4, #EX_LTK]
        bl      pdec
        PS      " cs so far, first page at &"
        ldr     r0, [r4, #EX_LLA]
        bl      phex
        PS      " (workers that could reach the pages are held; given up after 300 cs)"
        bl      pnl
1:      add     r4, r11, #MW_EXT
        ldr     r0, [r4, #EX_LOSTN]
        cmp     r0, #0
        beq     1f
        PS      "  page moves that never ended (the OS stopped inside one), given up: "
        ldr     r0, [r4, #EX_LOSTN]
        bl      pdec
        PS      "; the last held the workers for "
        ldr     r0, [r4, #EX_LOSTT]
        bl      pdec
        PS      " cs, pages "
        ldr     r0, [r4, #EX_LOSTP]
        bl      pdec
        PS      " (5: 5 or more, or some moved twice), the first at &"
        ldr     r0, [r4, #EX_LOSTL]
        bl      phex
        PS      "; tasks kept until their table is made again "
        ldr     r0, [r4, #EX_LOSTK]
        bl      pdec
        PS      ", made again "
        ldr     r0, [r4, #EX_LOSTR]
        bl      pdec
        PS      ". Restart the computer when you can."
        bl      pnl
1:
        PS      "  callback frame guard (b90): checked "
        add     r4, r11, #MW_CBF
        ldr     r0, [r4, #CBF_N]
        bl      pdec
        PS      ", changed "
        ldr     r0, [r4, #CBF_BAD]
        bl      pdec
        PS      "; the frame's PSR word last &"
        ldr     r0, [r4, #CBF_PSR]
        bl      phex
        ldr     r0, [r4, #CBF_BAD]
        cmp     r0, #0
        beq     81f
        PS      "; last change: word "
        ldr     r0, [r4, #CBF_W]
        bl      pdec
        PS      " &"
        ldr     r0, [r4, #CBF_OLD]
        bl      phex
        PS      " -> &"
        ldr     r0, [r4, #CBF_NEW]
        bl      phex
        PS      " (put back), after SWI &"
        ldr     r0, [r4, #CBF_SWI]
        bl      phex
81:     add     r4, r11, #MW_EXT          @ (b127)
        ldr     r0, [r4, #EX_CBPN]
        cmp     r0, #0
        beq     81f
        PS      "; PSR not user mode's "
        ldr     r0, [r4, #EX_CBPN]
        bl      pdec
        PS      ", last &"
        ldr     r0, [r4, #EX_CBPV]
        bl      phex
        PS      " (after us &"
        ldr     r0, [r4, #EX_CBPA]
        bl      phex
        PS      ") at pc &"
        ldr     r0, [r4, #EX_CBPC]
        bl      phex
81:     bl      pnl                       @ (b91)
        push    {r4, r5}
        PS      "  interrupt-to-callback check (b91): compared "
        add     r4, r11, #MW_CBF
        add     r4, r4, #ICB
        ldr     r0, [r4, #ICB_N-ICB]
        bl      pdec
        PS      ", different "
        ldr     r0, [r4, #ICB_BAD-ICB]
        bl      pdec
        PS      ", callbacks with nothing to compare "
        ldr     r0, [r4, #ICB_SEEN-ICB]
        bl      pdec
        ldr     r0, [r4, #ICB_BAD-ICB]
        cmp     r0, #0
        beq     82f
        PS      "; last: r"
        ldr     r0, [r4, #ICB_REG-ICB]
        bl      pdec
        PS      " &"
        ldr     r0, [r4, #ICB_CAP-ICB]
        bl      phex
        PS      " at the interrupt, &"
        ldr     r0, [r4, #ICB_FND-ICB]
        bl      phex
        PS      " at the callback, pc &"
        ldr     r0, [r4, #ICB_PC-ICB]
        bl      phex
        PS      "; by register r0-r12:"
        add     r4, r4, #ICB_RN-ICB
        mov     r5, #13
83:     PS      " "
        ldr     r0, [r4], #4
        bl      pdec
        subs    r5, r5, #1
        bne     83b
82:     pop     {r4, r5}
        bl      pnl                       @ (b92)
        PS      "  forwarded SWIs that act on core 0's program (OS_Exit, OS_SetCallBack...): "
        ldr     r0, [r11, #MW_RISKN]
        bl      pdec
        ldr     r0, [r11, #MW_RISKN]
        cmp     r0, #0
        beq     84f
        PS      ", last &"
        ldr     r0, [r11, #MW_RISKS]
        bl      phex
84:     bl      pnl
        PS      "  ; exit handler chained again "
        ldr     r0, [r11, #MW_RECHAINS]
        bl      pdec
        PS      "; tables captured "
        ldr     r0, [r11, #MW_CAPTURES]
        bl      pdec
        PS      " (pages not mapped in: from RISC OS's list "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZC]
        bl      pdec
        PS      ", touched "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZF]
        bl      pdec
        PS      "; lists not usable "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZWN]
        bl      pdec
        PS      ", check "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LZW]
        bl      pdec
        PS      "; put off while growing "
        add     r0, r11, #MW_EXT
        ldr     r0, [r0, #EX_LATER]
        bl      pdec
        .ifdef  LZCHECK
        PS      ", checked: different "
        add     r7, r11, #MW_EXT
        ldr     r0, [r7, #EX_LZB0]
        bl      pdec
        PS      ", the last &"
        ldr     r0, [r7, #EX_LZB1]
        bl      phex
        PS      " not &"
        ldr     r0, [r7, #EX_LZB2]
        bl      phex
        .endif
        PS      ")"
        PS      "; after a slot SWI "
        ldr     r0, [r11, #MW_SLOTSV]
        bl      pdec
        PS      "; faults retried "
        ldr     r0, [r11, #MW_RFLT]
        bl      pdec
        PS      " ("
        ldr     r0, [r11, #MW_RFLTN]
        bl      pdec
        PS      " refreshed)"
        PS      "; &8000 mapped in for the task check "   @ (b85)
        ldr     r0, [r11, #MW_NOMAP]
        bl      pdec
        ldr     r0, [r11, #MW_SAFE]
        cmp     r0, #0
        beq     69f
        PS      "; first move &"
        add     r7, r11, #MW_PSRAW
        mov     r8, #0
68:     ldr     r0, [r7, r8, lsl #2]
        bl      phex
        PS      " "
        add     r8, r8, #1
        cmp     r8, #6
        blo     68b
69:     bl      pnl
        ldr     r8, [r11, #MW_LOGN]
        cmp     r8, #8
        movhi   r8, #8
        mov     r7, #0
691:    cmp     r7, r8
        bhs     692f
        PS      "  service &"
        add     r0, r11, #MW_LOG
        add     r0, r0, r7, lsl #4
        push    {r0}
        ldr     r0, [r0, #0]
        bl      phex
        PS      " r0 &"
        ldr     r0, [sp]
        ldr     r0, [r0, #4]
        bl      phex
        PS      " r2 &"
        ldr     r0, [sp]
        ldr     r0, [r0, #8]
        bl      phex
        PS      " paged in &"
        pop     {r0}
        ldr     r0, [r0, #12]
        bl      phex
        bl      pnl
        add     r7, r7, #1
        b       691b
692:    ldr     r7, [r11, #MW_TASKS]
7:      cmp     r7, #0
        beq     8f
        PS      "  task &"
        ldr     r0, [r7, #TK_ID]
        bl      phex
        PS      " (Wimp &"
        ldr     r0, [r7, #TK_WIMP]
        bl      phex
        PS      "): "
        ldr     r0, [r7, #TK_THREADS]
        bl      pdec
        PS      " live threads, table "
        ldr     r0, [r7, #TK_NMB]
        bl      pdec
        PS      " MB, slot end &"
        ldr     r0, [r7, #TK_LIMIT]
        bl      phex
        ldr     r0, [r7, #TK_HOLD]
        tst     r0, #1
        beq     71f
        PS      ", parked"
71:     ldr     r0, [r7, #TK_HOLD]
        tst     r0, #8
        beq     72f
        PS      ", kept until its table is made again"
72:     bl      pnl
        ldr     r7, [r7, #TK_NEXT]
        b       7b
8:      ldr     r7, [r11, #MW_THREADS]
81:     cmp     r7, #0
        beq     89f
        PS      "    &"
        mov     r0, r7
        bl      phex
        PS      ": state "
        ldr     r0, [r7, #T_STATE]
        bl      pdec
        PS      ", slices "
        ldr     r0, [r7, #T_SLICES]
        bl      pdec
        PS      ", moves "
        ldr     r0, [r7, #T_MIGR]
        bl      pdec
        PS      ", cores &"
        ldr     r0, [r7, #T_CORES]
        bl      phex
        PS      ", result &"
        ldr     r0, [r7, #T_RESULT]
        bl      phex
        ldr     r0, [r7, #T_FKIND]
        cmp     r0, #0
        beq     82f
        PS      ", fault "
        bl      pdec
        PS      " at &"
        ldr     r0, [r7, #T_FPC]
        bl      phex
        PS      " FSR &"
        ldr     r0, [r7, #T_FSR]
        bl      phex
        PS      " FAR &"
        ldr     r0, [r7, #T_FAR]
        bl      phex
82:     bl      pnl
        ldr     r7, [r7, #T_LINK]
        b       81b
89:     CLRV
        pop     {r7-r11, pc}

@ *MWCInfo (b121): late aborts, by core. r10 = SC, r11 = MW. Keeps r4-r11.
info_late:
        push    {r4-r9, lr}
        mov     r9, #0                    @ any so far
        mov     r7, #1
1:      ldr     r0, [r11, #MW_WB]
        add     r0, r0, #WH_D2
        ldr     r8, [r0, r7, lsl #2]
        ldr     r0, [r8, #D2_LAN]
        cmp     r0, #0
        beq     2f
        mov     r9, #1
        PS      "  core "
        mov     r0, r7
        bl      pdec
        PS      ": late aborts found in MWC, before a thread started: "
        ldr     r0, [r8, #D2_LAN]
        bl      pdec
        add     r6, r8, #D2_LAFSR
        bl      late_when
        PS      "; the last thread here before it: "
        add     r6, r8, #D2_LAWHO
        bl      late_who
        bl      pnl
2:      ldr     r0, [r8, #D2_LLN]
        cmp     r0, #0
        beq     21f
        mov     r9, #1
        PS      "  core "
        mov     r0, r7
        bl      pdec
        PS      ": late aborts found as a thread left: "
        ldr     r0, [r8, #D2_LLN]
        bl      pdec
        add     r6, r8, #D2_LLFSR
        bl      late_when
        PS      "; the thread, most likely its own access: "
        add     r6, r8, #D2_LLWHO
        bl      late_who
        bl      pnl
21:     ldr     r0, [r8, #D2_LTN]
        cmp     r0, #0
        beq     3f
        mov     r9, #1
        PS      "  core "
        mov     r0, r7
        bl      pdec
        PS      ": late aborts that stopped a running thread: "
        ldr     r0, [r8, #D2_LTN]
        bl      pdec
        add     r6, r8, #D2_LTFSR
        bl      late_when
        PS      "; the thread: "
        add     r6, r8, #D2_LTWHO
        bl      late_who
        PS      ", slices "
        ldr     r0, [r8, #D2_LTSL]
        bl      pdec
        PS      "; the one before it here: "
        add     r6, r8, #D2_LTPREV
        bl      late_who
        bl      pnl
3:      add     r7, r7, #1
        ldr     r0, [r11, #MW_NW]
        cmp     r7, r0
        bls     1b
        cmp     r9, #0
        bne     9f
        PS      "  late aborts (b121): none"
        bl      pnl
9:      pop     {r4-r9, pc}
late_when:                                @ r6: FSR, counter low, high
        push    {lr}
        PS      ", the last "
        RDCNT   r2, r3
        ldr     r0, [r6, #4]
        ldr     r1, [r6, #8]
        subs    r0, r2, r0
        sbc     r1, r3, r1
        bl      pago
        PS      ", FSR &"
        ldr     r0, [r6]
        bl      phex
        pop     {pc}
late_who:                                 @ r6: WHO
        push    {r4, lr}
        ldr     r0, [r6]
        cmp     r0, #0
        bne     1f
        PS      "none"
        pop     {r4, pc}
1:      PS      "&"
        bl      phex
        PS      " '"
        add     r4, r6, #8
        mov     r3, #15
2:      ldrb    r0, [r4], #1
        cmp     r0, #32
        blo     3f
        swi     XOS_WriteC
        subs    r3, r3, #1
        bne     2b
3:      PS      "' (Wimp task &"
        ldr     r0, [r6, #4]
        bl      phex
        PS      ")"
        pop     {r4, pc}

@ *MWCInfo (0.10): the last 3 thread faults, newest first, kept after
@ their tasks have gone. r10 = SC, r11 = MW. Keeps r7-r11.
info_flog:
        push    {r4-r9, lr}
        ldr     r9, [r10, #SC_FLOGN]
        cmp     r9, #0
        beq     9f
        RDCNT    r4, r5       @ now
        cmp     r9, #3
        movhi   r9, #3
        ldr     r8, [r10, #SC_FLOGI]
        mov     r7, #0
1:      cmp     r7, r9
        bhs     9f
        subs    r8, r8, #1
        movlo   r8, #2
        mov     r0, #40
        mul     r6, r8, r0
        add     r6, r6, r10
        add     r6, r6, #SC_FLOG
        PS      "  thread fault: &"
        ldr     r0, [r6, #0]
        bl      phex
        PS      " (Wimp task &"
        ldr     r0, [r6, #4]
        bl      phex
        PS      "), "
        ldr     r0, [r6, #8]
        cmp     r0, #1
        bne     2f
        PS      "undefined instruction"
        b       4f
2:      cmp     r0, #3
        bne     3f
        PS      "prefetch abort"
        b       4f
3:      cmp     r0, #4
        bne     31f
        ldr     r0, [r6, #12]             @ (b121)
        movw    r1, #0x40F
        and     r0, r0, r1
        movw    r1, #0x406
        cmp     r0, r1
        movwne  r1, #0x408
        cmpne   r0, r1
        bne     32f
        PS      "late abort (from an earlier access, perhaps not this thread's)"
        b       4f
32:     PS      "data abort"
        b       4f
31:     PS      "kind "
        bl      pdec
4:      PS      " at pc &"
        ldr     r0, [r6, #20]
        bl      phex
        PS      ", address &"
        ldr     r0, [r6, #16]
        bl      phex
        PS      ", FSR &"
        ldr     r0, [r6, #12]
        bl      phex
        PS      ", lr &"
        ldr     r0, [r6, #24]
        bl      phex
        PS      ", sp &"
        ldr     r0, [r6, #28]
        bl      phex
        PS      ", "
        ldr     r0, [r6, #32]
        ldr     r1, [r6, #36]
        subs    r0, r4, r0
        sbc     r1, r5, r1
        bl      pago
        bl      pnl
        add     r7, r7, #1
        b       1b
9:      ldr     r0, [r10, #SC_FREGT]      @ (b86) the last one's registers
        cmp     r0, #0
        beq     8f
        PS      "  last thread fault's registers (r0-r12, sp, lr, pc, cpsr):"
        add     r6, r10, #SC_FREGS
        mov     r7, #0
7:      tst     r7, #7
        bne     71f
        bl      pnl
        PS      "   "
71:     PS      " "
        ldr     r0, [r6, r7, lsl #2]
        bl      phex
        add     r7, r7, #1
        cmp     r7, #17
        blo     7b
        bl      pnl
8:      pop     {r4-r9, pc}

@ Print a time in counter ticks (r0 low, r1 high) as "N ms ago" or "N s ago".
pago:   push    {r4, lr}
        ldr     r2, [r11, #MW_FREQ]
        cmp     r1, #0
        bne     1f
        movw    r3, #1000
        DIVU    r2, r2, r3
        cmp     r2, #0
        moveq   r2, #1
        DIVU    r0, r0, r2
        bl      pdec
        PS      " ms ago"
        pop     {r4, pc}
1:      lsr     r0, r0, #6
        orr     r0, r0, r1, lsl #26
        lsr     r2, r2, #6
        DIVU    r0, r0, r2
        bl      pdec
        PS      " s ago"
        pop     {r4, pc}

@ *MWCInfo (0.10): which Wimp task has core 0 now, and since when (its
@ return from Wimp_Poll). Keeps r7-r11.
info_c0:
        push    {r4-r6, lr}
        add     r4, r11, #MW_C0
        PS      "  core 0: "
        ldr     r0, [r11, #MW_HOLD]
        cmp     r0, #0
        bne     1f
        PS      "in the Wimp"
        b       8f
1:      PS      "Wimp task &"
        bl      phex
        ldr     r0, [r11, #MW_C0CLOSED]
        cmp     r0, #0
        beq     11f
        PS      " (it has called Wimp_CloseDown: it's ending)"
11:     PS      " since its Wimp_Poll returned, "
        ldr     r0, [r11, #MW_HOLDLO]
        ldr     r1, [r11, #MW_HOLDHI]
        orrs    r2, r0, r1
        beq     8f
        RDCNT    r2, r3
        subs    r0, r2, r0
        sbc     r1, r3, r1
        bl      pago
8:      PS      "; paged in &"
        bl      cur_id
        bl      phex
        bl      pnl
        bl      info_smp
        pop     {r4-r6, pc}

@ (0.13) The last user-mode pc samples, taken while one Wimp task had had
@ core 0 for over a second (newest first). Keeps r7-r11.
info_smp:
        push    {r4-r9, lr}
        ldr     r9, [r11, #MW_SMPN]
        cmp     r9, #0
        bne     0f
        PS      "  core 0's pc sampler: "
        ldr     r0, [r11, #MW_IRQTOP]
        cmp     r0, #0
        beq     01f
        PS      "on (IRQ stack top &"
        bl      phex
        PS      "), no samples yet; ticks "
        ldr     r0, [r11, #MW_SMPTK]
        bl      pdec
        PS      ", last &"
        ldr     r0, [r11, #MW_SMPWHY]
        bl      phex
        bl      pnl
        b       9f
01:     PS      "off"
        bl      pnl
        b       9f
0:      PS      "  core 0's pc while a task kept it over 1 s ("
        mov     r0, r9
        bl      pdec
        PS      " samples in all; newest first):"
        bl      pnl
        RDCNT    r4, r5
        cmp     r9, #8
        movhi   r9, #8
        ldr     r8, [r11, #MW_SMPN]
        mov     r7, #0
1:      cmp     r7, r9
        bhs     9f
        sub     r8, r8, #1
        and     r6, r8, #7
        add     r6, r11, r6, lsl #4
        add     r6, r6, #MW_SMP
        ldr     r0, [r6, #12]
        and     r0, r0, #0x1F
        cmp     r0, #0x10
        bne     2f
        PS      "    user pc &"
        ldr     r0, [r6, #0]
        bl      phex
        PS      ", lr &"
        ldr     r0, [r6, #4]
        bl      phex
        b       3f
2:      cmp     r0, #0x13
        bne     21f
        PS      "    SVC  pc &"
        b       22f
21:     PS      "    mode &"
        bl      phex
        PS      " pc &"
22:     ldr     r0, [r6, #0]
        bl      phex
3:      PS      ", "
        ldr     r0, [r6, #8]
        subs    r0, r4, r0
        mov     r1, #0
        bl      pago
        bl      pnl
        add     r7, r7, #1
        b       1b
9:      pop     {r4-r9, pc}

@ (0.13) The ticker, every 2 cs (SVC mode, IRQs off, r12 = MW): if
@ one Wimp task has had core 0 for over a second, and the interrupt being
@ handled came from user mode, keep the interrupted pc. The kernel's
@ outermost interrupt frame is at the IRQ stack's top: its SPSR at -12 and
@ the interrupted pc at -4 (found with a probe on this ROM; checked by the
@ SPSR's mode, so another layout gives no samples, not wrong ones).
smp_tick:
        push    {r0-r4, lr}
        .ifdef  PLAT_A9
        bl      a9_cntupd                 @ (A9) the counter's top word
        .endif
        ldr     r0, [r12, #MW_SMPTK]
        add     r0, r0, #1
        str     r0, [r12, #MW_SMPTK]
        bl      boost_tick                @ (b78)
        bl      watch_tick                @ (b96)
        .ifdef  PLAT_A9
        bl      volt_tick                 @ (b102)
        bl      cap_check                 @ (b103)
        bl      cap_tick
        bl      slice_track               @ (b111)
        .endif
        ldr     r0, [r12, #MW_HIST]       @ (b97) the history's clock
        cmp     r0, #0
        ldrne   r1, [r12, #MW_SMPTK]
        strne   r1, [r0, #HB_TICK]
        ldr     r0, [r12, #MW_WDON]       @ (0.25) the watchdog's record: where
        cmp     r0, #0                    @ core 0 was at each of its last ticks
        beq     29f
        ldr     r4, [r12, #MW_IRQTOP]
        mvn     r1, #0
        mvn     r2, #0
        cmp     r4, #0
        beq     28f
        SPIRQ   r0
        cmp     r0, r4
        bhs     28f
        ldr     r1, [r4, #-4]
        ldr     r2, [r4, #-12]
28:     ldr     r0, [r12, #MW_WDPCI]
        and     r3, r0, #3
        add     r0, r0, #1
        str     r0, [r12, #MW_WDPCI]
        add     r3, r12, r3, lsl #3
        add     r3, r3, #MW_WDPC-1024
        add     r3, r3, #1024
        stmia   r3, {r1, r2}
29:     ldr     r0, [r12, #MW_ANYPRB]     @ (0.28) other tasks' GPU waits are
        cmp     r0, #0                    @ tried from the callback, each tick
        beq     27f
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
27:     ldr     r0, [r12, #MW_CBPEND]     @ (0.35) a callback asked for but
        cmp     r0, #0                    @ none run for 1 s: assume it was lost,
        moveq   r1, #0                    @ ask again (a stuck CBPEND stops
        streq   r1, [r12, #MW_CBSTALL]    @ every later one being asked)
        beq     26f
        ldr     r0, [r12, #MW_CBRUNS]
        ldr     r1, [r12, #MW_CBLAST]
        cmp     r0, r1
        strne   r0, [r12, #MW_CBLAST]
        movne   r1, #0
        strne   r1, [r12, #MW_CBSTALL]
        bne     26f
        ldr     r1, [r12, #MW_CBSTALL]
        add     r1, r1, #1
        str     r1, [r12, #MW_CBSTALL]
        cmp     r1, #50
        blo     26f
        mov     r1, #0
        str     r1, [r12, #MW_CBSTALL]
        str     r1, [r12, #MW_CBPEND]
        ldr     r1, [r12, #MW_CBHEAL]
        add     r1, r1, #1
        str     r1, [r12, #MW_CBHEAL]
        push    {r11}
        mov     r11, r12
        bl      addcb
        pop     {r11}
26:
        ldr     r4, [r12, #MW_IRQTOP]     @ (0.16b) a forwarded SWI waiting
        cmp     r4, #0                    @ over 1 ms: where is core 0?
        beq     19f
        ldr     r0, [r12, #MW_SC]
        ldr     r0, [r0, #SC_FWDHEAD]
        cmp     r0, #0
        beq     19f
        ldr     r1, [r0, #T_FWDT]
        RDCNT    r2, r3
        sub     r1, r2, r1
        ldr     r2, [r12, #MW_TPMS]
        cmp     r1, r2
        blo     19f
        SPIRQ   r2
        cmp     r2, r4
        bhs     19f
        T2US    r1, r1, r2, r12
        ldr     r2, [r12, #MW_WSN]
        and     r3, r2, #3
        add     r2, r2, #1
        str     r2, [r12, #MW_WSN]
        add     r3, r12, r3, lsl #4
        add     r3, r3, #MW_WSMP
        ldr     r2, [r4, #-4]
        str     r2, [r3, #0]
        ldr     r2, [r4, #-12]
        str     r2, [r3, #4]
        str     r1, [r3, #8]
        ldr     r2, [r0, #T_SWI]
        str     r2, [r3, #12]
19:
        mov     r0, #1
        str     r0, [r12, #MW_SMPWHY]
        ldr     r4, [r12, #MW_IRQTOP]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r12, #MW_HOLD]
        cmp     r0, #0
        beq     9f
        mov     r0, #2
        str     r0, [r12, #MW_SMPWHY]
        RDCNT    r0, r1
        ldr     r2, [r12, #MW_HOLDLO]
        ldr     r3, [r12, #MW_HOLDHI]
        subs    r2, r0, r2
        sbc     r3, r1, r3
        cmp     r3, #0
        bne     1f
        ldr     r1, [r12, #MW_FREQ]
        cmp     r2, r1
        blo     9f
1:      mov     r1, #3
        str     r1, [r12, #MW_SMPWHY]
        SPIRQ   r1
        cmp     r1, r4
        bhs     9f                        @ (no interrupt frame)
        mov     r1, #0                    @ (0.14: any mode; SVC shows where a
        str     r1, [r12, #MW_SMPWHY]     @ task is stuck in a SWI or a handler)
        ldr     r2, [r12, #MW_SMPN]
        and     r3, r2, #7
        add     r2, r2, #1
        str     r2, [r12, #MW_SMPN]
        add     r3, r12, r3, lsl #4
        add     r3, r3, #MW_SMP
        ldr     r1, [r4, #-4]
        str     r1, [r3, #0]
        str     r0, [r3, #8]
        ldr     r2, [r4, #-12]
        str     r2, [r3, #12]
        and     r2, r2, #0x1F
        cmp     r2, #0x10
        .ifdef  PLAT_A9
        movne   r1, #0
        bne     .Lnolrusr
        sub     sp, sp, #4                @ lr_usr, the ARMv7-A way
        stmia   sp, {lr}^
        nop
        ldr     r1, [sp], #4
.Lnolrusr:
        .else
        mrseq   r1, lr_usr
        movne   r1, #0
        .endif
        str     r1, [r3, #4]
9:      pop     {r0-r4, pc}

cmd_kill:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldrb    r1, [r0]
        orr     r1, r1, #0x20
        cmp     r1, #'a'
        mvneq   r0, #0
        beq     1f
        mov     r1, r0
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     9f
        mov     r0, r2
1:      bl      kill_entry
        bvs     9f
        bl      pdec
        PS      " thread(s) stopped"
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
9:      SETV
        pop     {r7-r11, pc}
cmd_err:
        SETV
        pop     {r7-r11, pc}

@ (0.25) *MWCWatchdog [on [<s>] | off | test]
cmd_wdog:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r1, [r0]
        orr     r1, r1, #0x20
        cmp     r1, #'t'
        beq     4f
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'f'                  @ "off"
        beq     3f
        mov     r7, #2                    @ "on [<s>]"
        add     r1, r0, #2
6:      ldrb    r2, [r1]
        cmp     r2, #' '
        addeq   r1, r1, #1
        beq     6b
        cmp     r2, #'0'
        blo     7f
        cmp     r2, #'9'
        bhi     7f
        mov     r0, #10
        swi     XOS_ReadUnsigned
        movvc   r7, r2
        cmp     r7, #1
        movlo   r7, #1
        cmp     r7, #60
        movhi   r7, #60
7:      bl      wd_on
        PS      "MWC watchdog on: a worker draws a record on the screen if core 0's ticker stops for "
        mov     r0, r7
        bl      pdec
        PS      " s"
        bl      pnl
        b       8f
3:      bl      wd_off
        PS      "MWC watchdog off"
        bl      pnl
        b       8f
4:      ldr     r0, [r11, #MW_WDON]       @ test: draw now (turning it on first)
        cmp     r0, #0
        moveq   r7, #2
        bleq    wd_on
        mov     r0, #0
        str     r0, [r11, #MW_WDFIRED]
        mov     r0, #1
        str     r0, [r11, #MW_WDFORCE]
        dsb
        sev
        swi     XOS_ReadMonotonicTime
        add     r7, r0, #200              @ (drawing takes ~0.5 s)
41:     ldr     r1, [r11, #MW_WDFIRED]
        cmp     r1, #2                    @ drawn
        beq     42f
        swi     XOS_ReadMonotonicTime
        cmp     r0, r7
        blo     41b
42:     mov     r0, #0
        str     r0, [r11, #MW_WDFORCE]
        ldr     r7, [r11, #MW_WDFIRED]
        str     r0, [r11, #MW_WDFIRED]    @ (armed again)
        PS      "MWC watchdog test: "
        cmp     r7, #0
        bne     43f
        PS      "no worker drew the record (are the workers running?)"
        b       44f
43:     PS      "the record is on the screen (a redraw clears it); the watchdog is on"
44:     bl      pnl
        b       8f
5:      PS      "MWC watchdog "
        ldr     r0, [r11, #MW_WDON]
        cmp     r0, #0
        bne     51f
        PS      "off"
        b       52f
51:     PS      "on, limit "
        ldr     r0, [r11, #MW_WDLIM]
        ldr     r1, [r11, #MW_FREQ]
        DIVU    r0, r0, r1
        bl      pdec
        PS      " s"
        ldr     r0, [r11, #MW_WDFIRED]
        cmp     r0, #0
        beq     52f
        PS      "; it has fired"
52:     bl      pnl
8:      CLRV
        pop     {r7-r11, pc}

@ (0.28) *MWCProbe [on | off]
@ (b94) *MWCDoorbell [on | off]
cmd_db:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'n'                  @ "on"
        moveq   r1, #0
        movne   r1, #1
        ldr     r2, [r11, #MW_NODB]
        cmp     r1, r2
        beq     5f
        str     r1, [r11, #MW_NODB]       @ (the GIC can't disable an SGI:
        ldr     r0, [r11, #MW_SC]         @ the workers stop ringing instead)
        str     r1, [r0, #SC_NODB]
        dsb
        bl      addcb                     @ turned on: SWIs queued since the last
                                          @ tick didn't ring, and the ticker has
                                          @ just stopped looking for them
5:      PS      "MWC doorbell interrupt on core 0: "
        ldr     r0, [r11, #MW_NODB]
        cmp     r0, #0
        bne     1f
        PS      "on"
        b       2f
1:      PS      "off (serving from the ticker)"
2:      bl      pnl
        CLRV
        pop     {r7-r11, pc}

@ (b114) *MWCL2Prefetch [<hex>]: the L2C-310's Prefetch Control, shown or set.
cmd_l2pf:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifndef PLAT_A9
        adrl    r0, e_notimx
        b       cmd_err
        .else
        adrl    r7, a9_l2va
        ldr     r7, [r7]
        cmp     r7, #0
        beq     8f
        cmp     r1, #0
        beq     5f
        mov     r1, r0
        mov     r0, #16
        swi     XOS_ReadUnsigned          @ -> r2
        bvs     cmd_err
        bic     r2, r2, #0x40000000       @ no double linefill (erratum 752271)
        bic     r2, r2, #0x00800000       @ nor its incrementing form
        add     r3, r7, #0xF00
        mrs     r4, cpsr
        cpsid   i
        dsb
        str     r2, [r3, #0x60]           @ Prefetch Control
        dsb
        msr     cpsr_c, r4
5:      PS      "L2C-310 prefetch control &"
        add     r3, r7, #0xF00
        ldr     r0, [r3, #0x60]
        bl      phex
        PS      ", aux &"
        ldr     r0, [r7, #0x104]
        bl      phex
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
8:      PS      "MWC: no L2C-310 mapped"
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
        .endif

@ (b100) *MWCClockHold [on | off]
cmd_ch:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'n'                  @ "on"
        moveq   r1, #0
        movne   r1, #1
        str     r1, [r11, #MW_NOHOLD]     @ (the ticker puts 'slow' back)
5:      PS      "MWC CPU clock hold: "
        ldr     r0, [r11, #MW_NOHOLD]
        cmp     r0, #0
        bne     1f
        PS      "on"
        b       2f
1:      PS      "off (MWC leaves the CPU speeds alone)"
2:      PS      "; held now: "
        ldr     r0, [r11, #MW_BOOSTED]
        bl      pdec
        bl      pnl
        CLRV
        pop     {r7-r11, pc}

        .ifdef  PLAT_A9
@ (b102) r0 = PMU_REG_CORE, r1 = steps: the ARM (bits 4:0) and SoC (22:18)
@ targets raised by r1 x 25 mV, not past 1300 mV (24); fields that are off
@ (0) or bypassed (31) left alone. Result in r0; keeps r1-r12.
volt_raise:
        push    {r2-r4, lr}
        mov     r4, #0                    @ field shift: 0, then 18
1:      lsr     r2, r0, r4
        and     r2, r2, #31
        cmp     r2, #1
        blo     2f
        cmp     r2, #30
        bhi     2f
        cmp     r2, #24
        bhs     2f                        @ already at or past the cap
        add     r2, r2, r1
        cmp     r2, #24
        movhi   r2, #24
        mov     r3, #31
        bic     r0, r0, r3, lsl r4
        orr     r0, r0, r2, lsl r4
2:      cmp     r4, #18
        moveq   r4, #99
        movne   r4, #18
        cmp     r4, #18
        beq     1b
        pop     {r2-r4, pc}

@ (b102) Every 2 cs on core 0 (r12 = MW): the brownout flags, and MWC's raise
@ put back if the HAL has set the targets again. Keeps every register.
volt_tick:
        push    {r0-r6, lr}
        mrs     r6, apsr
        ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r5, [r4, #HB_VANA]
        cmp     r5, #0
        beq     9f
        ldr     r0, [r4, #HB_VTK]
        add     r0, r0, #1
        str     r0, [r4, #HB_VTK]
        mov     r3, r0
        ldr     r2, [r12, #MW_SC]         @ (b128) and those with the clock capped
        cmp     r2, #0
        ldrne   r2, [r2, #SC_CAPPED]
        cmp     r2, #0
        ldrne   r1, [r4, #HB_VTKCAP]
        addne   r1, r1, #1
        strne   r1, [r4, #HB_VTKCAP]
        ldr     r0, [r5, #0x170]          @ MISC2: brownout status bits 3, 11, 19
        movw    r1, #0x0808
        movt    r1, #0x0008
        ands    r0, r0, r1
        beq     1f
        ldr     r1, [r4, #HB_VBOOR]
        orr     r1, r1, r0
        str     r1, [r4, #HB_VBOOR]
        ldr     r1, [r4, #HB_VBO]
        add     r1, r1, #1
        str     r1, [r4, #HB_VBO]
        cmp     r2, #0                    @ (b128) capped, when, and at what clock
        ldrne   r1, [r4, #HB_VBOCAP]
        addne   r1, r1, #1
        strne   r1, [r4, #HB_VBOCAP]
        str     r3, [r4, #HB_VBOLAST]
        bl      arm_khz
        mov     r1, #1000
        DIVU    r3, r3, r1
        str     r3, [r4, #HB_VBOMHZ]
1:      ldr     r1, [r4, #HB_VSTEP]
        cmp     r1, #0
        beq     9f
        ldr     r0, [r5, #0x140]          @ PMU_REG_CORE
        ldr     r2, [r4, #HB_VMINE]
        cmp     r0, r2
        beq     9f                        @ still MWC's
        str     r0, [r4, #HB_VBASE]       @ the HAL set it again: raise it again
        bl      volt_raise
        dsb
        str     r0, [r5, #0x140]
        dsb
        str     r0, [r4, #HB_VMINE]
        ldr     r0, [r4, #HB_VFIX]
        add     r0, r0, #1
        str     r0, [r4, #HB_VFIX]
9:      msr     apsr_nzcvq, r6
        pop     {r0-r6, pc}

@ r0 = a regulator target (0-31) -> printed as mV
volt_pmv:
        push    {r0, lr}
        cmp     r0, #0
        bne     1f
        PS      "off"
        pop     {r0, pc}
1:      cmp     r0, #31
        bne     2f
        PS      "bypassed"
        pop     {r0, pc}
2:      sub     r0, r0, #1
        mov     lr, #25
        mul     r0, r0, lr
        add     r0, r0, #700
        add     r0, r0, #25
        bl      pdec
        PS      " mV"
        pop     {r0, pc}
        .endif

@ (b102) *MWCVoltage [+<mV> | off]
cmd_volt:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifndef PLAT_A9
        adrl    r0, e_notimx
        b       cmd_err
        .else
        mov     r7, r0                    @ the argument
        mov     r8, r1                    @ its count
        ldr     r9, [r11, #MW_HIST]
        cmp     r9, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldr     r10, [r9, #HB_VANA]
        cmp     r10, #0
        bne     2f
        mov     r0, #13                   @ map CCM_ANALOG/PMU
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068                   @ XOS_Memory 13
        bvs     cmd_err
        ldr     r0, [r3, #0x260]          @ DIGPROG: &0063xxxx 6Q, &0061xxxx 6DL/S
        lsr     r0, r0, #16
        cmp     r0, #0x63
        cmpne   r0, #0x61
        adrlne  r0, e_notimx
        bne     cmd_err
        mov     r10, r3
        str     r10, [r9, #HB_VANA]
2:      cmp     r8, #0
        beq     50f
        ldrb    r0, [r7]
        orr     r0, r0, #0x20
        cmp     r0, #'o'                  @ off
        bne     20f
        mrs     r3, cpsr
        cpsid   i
        ldr     r0, [r9, #HB_VSTEP]
        cmp     r0, #0
        beq     11f
        mov     r0, #0
        str     r0, [r9, #HB_VSTEP]
        ldr     r0, [r10, #0x140]
        ldr     r1, [r9, #HB_VMINE]
        cmp     r0, r1                    @ still MWC's: give the HAL's back
        ldreq   r0, [r9, #HB_VBASE]
        dsb
        streq   r0, [r10, #0x140]
        dsb
11:     msr     cpsr_c, r3
        b       50f
20:     ldrb    r0, [r7]
        cmp     r0, #'+'
        addeq   r7, r7, #1
        mov     r0, #10
        mov     r1, r7
        swi     XOS_ReadUnsigned
        bvs     cmd_err
        add     r2, r2, #12               @ to 25 mV steps, 1 to 3
        mov     r0, #25
        DIVU    r1, r2, r0
        cmp     r1, #1
        movlo   r1, #1
        cmp     r1, #3
        movhi   r1, #3
        ldr     r0, [r10, #0x140]
        and     r2, r0, #31               @ refuse off or bypassed regulators
        cmp     r2, #0
        cmpne   r2, #31
        beq     21f
        lsr     r2, r0, #18
        and     r2, r2, #31
        cmp     r2, #0
        cmpne   r2, #31
        beq     21f
        mrs     r3, cpsr
        cpsid   i
        ldr     r2, [r9, #HB_VSTEP]       @ already raising: start from the HAL's
        cmp     r2, #0
        beq     22f
        ldr     r2, [r9, #HB_VMINE]
        cmp     r0, r2
        ldreq   r0, [r9, #HB_VBASE]
22:     str     r0, [r9, #HB_VBASE]
        str     r1, [r9, #HB_VSTEP]
        bl      volt_raise
        dsb
        str     r0, [r10, #0x140]
        dsb
        str     r0, [r9, #HB_VMINE]
        msr     cpsr_c, r3
        b       50f
21:     adrl    r0, e_vbypass
        b       cmd_err
50:     PS      "i.MX6 CPU clock: PLL_ARM &"
        ldr     r0, [r10, #0]
        bl      phex
        PS      " = "
        and     r0, r0, #0x7F
        mov     r1, #12
        mul     r0, r0, r1
        bl      pdec
        PS      " MHz (before ARM_PODF)"
        bl      pnl
        PS      "Regulator targets (PMU_REG_CORE &"
        ldr     r7, [r10, #0x140]
        mov     r0, r7
        bl      phex
        PS      "): ARM "
        and     r0, r7, #31
        bl      volt_pmv
        PS      ", SoC "
        lsr     r0, r7, #18
        and     r0, r0, #31
        bl      volt_pmv
        bl      pnl
        PS      "MWC's raise: "
        ldr     r0, [r9, #HB_VSTEP]
        cmp     r0, #0
        bne     51f
        PS      "off (the HAL's values)"
        b       52f
51:     mov     r1, #25
        mul     r0, r0, r1
        PS      "+"
        bl      pdec
        PS      " mV over the HAL's (&"
        ldr     r0, [r9, #HB_VBASE]
        bl      phex
        PS      ": ARM "
        ldr     r0, [r9, #HB_VBASE]
        and     r0, r0, #31
        bl      volt_pmv
        PS      "), put back after a HAL change "
        ldr     r0, [r9, #HB_VFIX]
        bl      pdec
        PS      " times"
52:     bl      pnl
        PS      "Brownout (MISC2 &"
        ldr     r7, [r10, #0x170]
        mov     r0, r7
        bl      phex
        PS      "; detection on: ARM "
        tst     r7, #0x20
        bl      volt_yn
        PS      ", SoC "
        tst     r7, #0x200000
        bl      volt_yn
        PS      "): ticks with a status bit set "
        ldr     r0, [r9, #HB_VBO]
        bl      pdec
        PS      " of "
        ldr     r0, [r9, #HB_VTK]
        bl      pdec
        PS      " (bits seen &"
        ldr     r0, [r9, #HB_VBOOR]
        bl      phex
        PS      ")"
        bl      pnl
        PS      "  with the clock capped "  @ (b128)
        ldr     r0, [r9, #HB_VBOCAP]
        bl      pdec
        PS      " of "
        ldr     r0, [r9, #HB_VTKCAP]
        bl      pdec
        PS      ", not capped "
        ldr     r1, [r9, #HB_VBOCAP]      @ (the part first: a tick may come between)
        ldr     r0, [r9, #HB_VBO]
        sub     r0, r0, r1
        bl      pdec
        PS      " of "
        ldr     r1, [r9, #HB_VTKCAP]
        ldr     r0, [r9, #HB_VTK]
        sub     r0, r0, r1
        bl      pdec
        ldr     r0, [r9, #HB_VBOMHZ]
        cmp     r0, #0
        beq     53f
        PS      "; the last at "
        bl      pdec
        PS      " MHz, "
        ldr     r1, [r9, #HB_VBOLAST]
        ldr     r0, [r9, #HB_VTK]
        sub     r0, r0, r1
        mov     r1, #50                   @ 2 cs ticks
        DIVU    r0, r0, r1
        bl      pdec
        PS      " s ago"
53:     bl      pnl
        CLRV
        pop     {r7-r11, pc}
volt_yn:
        push    {lr}
        bne     1f
        PS      "no"
        pop     {pc}
1:      PS      "yes"
        pop     {pc}
        .endif

        .ifdef  PLAT_A9
@ (b103) Switch the ARM PLL to DIV_SELECT r0 the safe way: the cores onto
@ the step clock, the PLL reprogrammed and locked, the cores back. r5 = the
@ ANATOP mapping, r6 = the CCM's. IRQs must be off. Returns C clear if it
@ locked; C set if not (the PLL is then set back as it was). Keeps r0-r12.
cap_pll:
        push    {r0-r4, lr}
        ldr     r4, [r5, #0]              @ PLL_ARM as it is
        and     r1, r4, #0x7F
        cmp     r1, r0
        beq     8f                        @ already there
        ldr     r1, [r6, #0x0C]           @ CCSR: pll1_sw_clk_sel (bit 2) = the
        orr     r1, r1, #4                @ step clock (as Linux and U-Boot do)
        dsb
        str     r1, [r6, #0x0C]
        dsb
        ldr     r1, [r6, #0x0C]
        bic     r2, r4, #0x7F
        orr     r2, r2, r0
        str     r2, [r5, #0]
        dsb
        movw    r3, #(400000 & 0xFFFF)    @ wait for LOCK (bit 31): tens of us
        movt    r3, #(400000 >> 16)
1:      ldr     r2, [r5, #0]
        tst     r2, #0x80000000
        bne     2f
        subs    r3, r3, #1
        bne     1b
        str     r4, [r5, #0]              @ no lock: as it was
        dsb
        movw    r3, #(400000 & 0xFFFF)
        movt    r3, #(400000 >> 16)
3:      ldr     r2, [r5, #0]
        tst     r2, #0x80000000
        bne     4f
        subs    r3, r3, #1
        bne     3b
4:      bl      5f
        msr     cpsr_f, #0x20000000       @ C set: failed
        pop     {r0-r4, pc}
2:      bl      5f
8:      msr     cpsr_f, #0                @ C clear
        pop     {r0-r4, pc}
5:      ldr     r1, [r6, #0x0C]           @ the cores back onto the PLL
        bic     r1, r1, #4
        dsb
        str     r1, [r6, #0x0C]
        dsb
        ldr     r1, [r6, #0x0C]
        isb
        bx      lr

@ (b103) Wait about r0 counter ticks (EPIT2 / CNTVCT rate). Keeps r1-r12.
cap_wait:
        push    {r1-r5, lr}
        mov     r5, r0
        RDCNT   r3, r4
1:      RDCNT   r1, r2
        sub     r1, r1, r3
        cmp     r1, r5
        blo     1b
        pop     {r1-r5, pc}

@ (b103) Put the cap on: the clock down, then the regulators down to the
@ cap's step (never up). r4 = the history block, r12 = MW. IRQs off.
@ Returns C clear done, C set failed. Keeps r0-r12.
cap_on:
        push    {r0-r8, lr}
        ldr     r5, [r4, #HB_VANA]
        ldr     r6, [r4, #HB_CCM]
        RDCNT   r7, r8
        ldr     r0, [r5, #0]
        str     r0, [r4, #HB_HIPLL]
        ldr     r0, [r5, #0x140]
        ldr     r1, [r4, #HB_VSTEP]       @ (b118) with *MWCVoltage's raise on
        cmp     r1, #0                    @ it: the HAL's own value (cap_off
        beq     7f                        @ raises it again, and took the
        ldr     r1, [r4, #HB_VMINE]       @ raised one for the HAL's: a step
        cmp     r1, r0                    @ more each time)
        ldreq   r0, [r4, #HB_VBASE]
7:      str     r0, [r4, #HB_HIREG]
        ldr     r0, [r4, #HB_HIPLL]
        and     r0, r0, #0x7F
        ldr     r1, [r4, #HB_CAPDIV]
        cmp     r0, r1
        bls     6f                        @ already at or under the cap
        mov     r0, r1
        bl      cap_pll
        bcs     9f
        ldr     r0, [r5, #0x140]          @ then the regulators down to the
        ldr     r1, [r4, #HB_CAPSEL]      @ cap's step, field by field
        and     r2, r0, #31
        cmp     r2, #1
        blo     1f
        cmp     r2, #30
        bhi     1f
        cmp     r2, r1
        bichi   r0, r0, #31
        orrhi   r0, r0, r1
1:      lsr     r2, r0, #18
        and     r2, r2, #31
        cmp     r2, #1
        blo     2f
        cmp     r2, #30
        bhi     2f
        cmp     r2, r1
        bichi   r0, r0, #(31 << 18)
        orrhi   r0, r0, r1, lsl #18
2:      lsr     r2, r0, #9                @ (b105) and the PU's (GPU/VPU, bits
        and     r2, r2, #31               @ 13:9) as the HAL does at that speed
        cmp     r2, #1
        blo     3f
        cmp     r2, #30
        bhi     3f
        cmp     r2, r1
        bichi   r0, r0, #(31 << 9)
        orrhi   r0, r0, r1, lsl #9
3:      dsb
        str     r0, [r5, #0x140]
        dsb
        ldr     r1, [r4, #HB_VSTEP]       @ (*MWCVoltage: its tick sees a new
        cmp     r1, #0                    @ value and raises from this one)
6:      ldr     r0, [r4, #HB_CAPN]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPN]
        RDCNT   r0, r1
        sub     r0, r0, r7
        ldr     r1, [r4, #HB_CAPLONG]
        cmp     r0, r1
        strhi   r0, [r4, #HB_CAPLONG]
        msr     cpsr_f, #0
        pop     {r0-r8, pc}
9:      ldr     r0, [r4, #HB_CAPFAIL]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPFAIL]
        msr     cpsr_f, #0x20000000
        pop     {r0-r8, pc}

@ (b103) Take the cap off: the regulators back up first, a wait for them to
@ ramp, then the clock back up. r4 = the history block. IRQs off.
@ Keeps r0-r12.
cap_off:
        push    {r0-r8, lr}
        ldr     r5, [r4, #HB_VANA]
        ldr     r6, [r4, #HB_CCM]
        RDCNT   r7, r8
        ldr     r0, [r4, #HB_HIREG]
        ldr     r1, [r4, #HB_VSTEP]       @ *MWCVoltage on: its raise on top,
        cmp     r1, #0                    @ straight away
        blne    volt_raise
        dsb
        str     r0, [r5, #0x140]
        dsb
        cmp     r1, #0
        strne   r0, [r4, #HB_VMINE]
        ldrne   r1, [r4, #HB_HIREG]
        strne   r1, [r4, #HB_VBASE]
        ldr     r0, [r12, #MW_FREQ]       @ ~100 us for the regulators (25 mV
        movw    r1, #10000                @ per 2.7 us at the slowest step)
        DIVU    r0, r0, r1
        bl      cap_wait
        ldr     r0, [r4, #HB_HIPLL]
        and     r0, r0, #0x7F
        bl      cap_pll                   @ (a failed lock leaves the cap's
        ldrcs   r0, [r4, #HB_UNCAPFAIL]   @ clock: safe; b112 counted)
        addcs   r0, r0, #1
        strcs   r0, [r4, #HB_UNCAPFAIL]
        ldr     r0, [r4, #HB_UNCAPN]
        add     r0, r0, #1
        str     r0, [r4, #HB_UNCAPN]
        RDCNT   r0, r1
        sub     r0, r0, r7
        ldr     r1, [r4, #HB_CAPLONG]
        cmp     r0, r1
        strhi   r0, [r4, #HB_CAPLONG]
        pop     {r0-r8, pc}

@ (b128) The CPU clock now, from the CCM (as below). r12 = MW. Returns r3 = kHz,
@ or 0 before the CCM is mapped. Keeps the others; changes the flags.
arm_khz:
        push    {r0-r2, r4, lr}
        add     r4, r12, #MW_EXT
        mov     r3, #0
        ldr     r0, [r4, #EX_CCMVA]
        ldr     r1, [r4, #EX_ANAVA]
        cmp     r0, #0
        cmpne   r1, #0
        beq     9f
        ldr     r2, [r0, #0x0C]           @ CCSR
        tst     r2, #4                    @ pll1_sw_clk_sel: the step clock?
        beq     1f
        tst     r2, #0x100                @ step_sel: 0 the 24 MHz oscillator
        movweq  r3, #24000
        beq     2f
        movw    r3, #(396000 & 0xFFFF)    @ else PLL2 PFD2, 396 MHz (6Q/DL: bit 3
        movt    r3, #(396000 >> 16)       @ is reserved, the step mux only these)
        b       2f
1:      ldr     r3, [r1, #0]              @ PLL_ARM
        tst     r3, #0x10000              @ BYPASS: the 24 MHz oscillator
        movwne  r3, #24000
        bne     2f
        and     r3, r3, #0x7F             @ DIV_SELECT: 12,000 kHz each
        movw    r2, #12000
        mul     r3, r3, r2
2:      ldr     r2, [r0, #0x10]           @ CACRR: ARM_PODF, / (n + 1)
        and     r2, r2, #7
        add     r2, r2, #1
        DIVU    r3, r3, r2                @ the CPU clock, kHz
9:      pop     {r0-r2, r4, pc}

@ (b111, A9) The workers' slice follows the CPU clock. Their private timers
@ count at PERIPHCLK, half the CPU clock, so D2_SLICE (ticks a ms) set once
@ at load was 1 ms only at the load's speed: with the cap (852 MHz) or
@ Portable's idle speed it was up to 2.5x off. Every 2 cs (core 0's
@ ticker, r12 = MW) the CPU clock is worked out from the CCM: PLL_ARM
@ (24 MHz x DIV_SELECT / 2, or 24 MHz in bypass) or the step clock (CCSR
@ bit 2: 24 MHz or PLL2 PFD2 396 MHz), / (CACRR ARM_PODF + 1). A
@ new figure is used once two ticks agree (a speed change half done isn't
@ copied), written to every worker's D2_SLICE; each takes it at its next
@ slice. Keeps every register and the flags.
slice_track:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        add     r4, r12, #MW_EXT
        bl      arm_khz
        cmp     r3, #0
        beq     9f
        str     r3, [r4, #EX_ARMKHZ]
        lsr     r3, r3, #1                @ private timer ticks a ms
        movw    r2, #6000                 @ (sense: PERIPHCLK 6 to 600 MHz)
        cmp     r3, r2
        blo     9f
        movw    r2, #(600000 & 0xFFFF)
        movt    r2, #(600000 >> 16)
        cmp     r3, r2
        bhi     9f
        ldr     r2, [r4, #EX_SLICEP]
        str     r3, [r4, #EX_SLICEP]
        cmp     r2, r3                    @ two ticks agree?
        bne     9f
        ldr     r2, [r4, #EX_SLICE]
        cmp     r2, r3                    @ and it's new?
        beq     9f
        str     r3, [r4, #EX_SLICE]
        ldr     r2, [r4, #EX_SLICEN]
        add     r2, r2, #1
        str     r2, [r4, #EX_SLICEN]
        ldr     r0, [r12, #MW_WB]
        cmp     r0, #0
        beq     9f
        ldr     r1, [r12, #MW_NW]
        add     r0, r0, #WH_D2
        mov     r2, #1
3:      ldr     r4, [r0, r2, lsl #2]
        cmp     r4, #0
        strne   r3, [r4, #D2_SLICE]
        add     r2, r2, #1
        cmp     r2, r1
        bls     3b
9:      msr     cpsr_f, r5
        pop     {r0-r5, pc}

@ (b103) Core 0, from the doorbell IRQ and the ticker (r12 = MW): a worker
@ has work and the clock isn't capped yet: cap it and let the workers go.
@ A failed lock turns the cap off (the workers then run as before MWC 103).
@ Keeps every register.
cap_check:
        push    {r0-r4, lr}
        mrs     r3, cpsr
        ldr     r2, [r12, #MW_SC]
        cmp     r2, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPMODE]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        bne     9f
        ldr     r0, [r2, #SC_CAPREQ]
        cmp     r0, #0
        bne     1f
        ldr     r0, [r2, #SC_HEAD]
        ldr     r1, [r2, #SC_TAIL]
        cmp     r0, r1
        beq     9f
1:      ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        cpsid   i
        bl      cap_on
        mov     r0, #0
        movcs   r1, #0                    @ failed: cap mode off
        strcs   r1, [r2, #SC_CAPMODE]
        movcc   r1, #1
        strcc   r1, [r2, #SC_CAPPED]
        str     r0, [r4, #HB_CAPIDLE]
        str     r0, [r2, #SC_CAPREQ]
        ldr     r0, [r2, #SC_REL]         @ the workers look again
        add     r0, r0, #1
        str     r0, [r2, #SC_REL]
        dsb
        sev
9:      msr     cpsr_c, r3
        msr     cpsr_f, r3
        pop     {r0-r4, pc}

@ (b103) Core 0's ticker (r12 = MW): capped, and the workers idle with an
@ empty queue for 1 s: stop them starting anything (CAPPED = 0, checked in
@ pop under the lock), make sure no pop is in the middle, then full speed
@ back. Keeps every register.
cap_tick:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        ldr     r2, [r12, #MW_SC]
        cmp     r2, #0
        beq     9f
        ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPMODE]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        beq     9f
        ldr     r0, [r4, #HB_VANA]        @ something else moved the PLL above
        ldr     r0, [r0, #0]              @ the cap (Portable, the HAL): back
        and     r0, r0, #0x7F             @ down at once
        ldr     r1, [r4, #HB_CAPDIV]
        cmp     r0, r1
        bls     3f
        cpsid   i
        bl      cap_on
        ldr     r0, [r4, #HB_CAPRE]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPRE]
        msr     cpsr_c, r5
3:      bl      cap_idle                  @ r0 = 1 if every worker is idle
        cmp     r0, #0                    @ and the queue empty
        moveq   r0, #0
        streq   r0, [r4, #HB_CAPIDLE]
        beq     9f
        ldr     r0, [r4, #HB_CAPIDLE]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPIDLE]
        cmp     r0, #50                   @ 1 s
        blo     9f
        cpsid   i
        mov     r0, #0
        str     r0, [r2, #SC_CAPPED]
        dsb
        ldr     r0, [r2, #0]              @ the scheduler lock held? a pop may be
        cmp     r0, #0                    @ in the middle: try again next tick
        bne     7f
        dmb
        bl      cap_idle
        cmp     r0, #0
        beq     7f
        bl      cap_off
        mov     r0, #0
        str     r0, [r4, #HB_CAPIDLE]
        b       8f
7:      mov     r0, #1                    @ not now: still capped
        str     r0, [r2, #SC_CAPPED]
        ldr     r0, [r4, #HB_CAPBUSY]
        add     r0, r0, #1
        str     r0, [r4, #HB_CAPBUSY]
        dsb
        sev
8:      msr     cpsr_c, r5
9:      msr     cpsr_f, r5
        pop     {r0-r5, pc}

@ r2 = SC -> r0 = 1 if no worker runs a thread and the queue is empty.
@ Keeps r1-r12.
cap_idle:
        push    {r1, lr}
        mov     r0, #0
        ldr     r1, [r2, #SC_FWDHEAD]     @ (b104) threads waiting for core 0 to
        cmp     r1, #0                    @ run a SWI for them count as work
        bne     1f
        ldr     r1, [r2, #SC_LIVE]        @ (b105) and so does any live MWC
        cmp     r1, #0                    @ thread: a program using threads
        bne     1f                        @ stays capped till they've all ended
        ldr     r1, [r2, #SC_BUSY+4]
        cmp     r1, #0
        ldreq   r1, [r2, #SC_BUSY+8]
        cmpeq   r1, #0
        ldreq   r1, [r2, #SC_BUSY+12]
        cmpeq   r1, #0
        bne     1f
        ldr     r0, [r2, #SC_HEAD]
        ldr     r1, [r2, #SC_TAIL]
        cmp     r0, r1
        moveq   r0, #1
        movne   r0, #0
1:      pop     {r1, pc}

@ (b103) At MWC's exit (r11 = MW): cap off, full speed and Portable back.
cap_final:
        push    {r0-r5, r12, lr}
        mov     r12, r11
        ldr     r2, [r11, #MW_SC]
        ldr     r4, [r11, #MW_HIST]
        cmp     r2, #0
        cmpne   r4, #0
        beq     9f
        ldr     r0, [r4, #HB_CAPMHZ]
        cmp     r0, #0
        beq     9f
        bl      cap_stop
9:      pop     {r0-r5, r12, pc}

@ r2 = SC, r4 = history block, r12 = MW: cap mode off, the clock back if
@ capped, Portable's indices back. SVC, IRQs on at entry. Keeps r0-r12.
cap_stop:
        push    {r0-r5, lr}
        mrs     r5, cpsr
        cpsid   i
        mov     r0, #0
        str     r0, [r2, #SC_CAPMODE]
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        blne    cap_off
        mov     r0, #0
        str     r0, [r2, #SC_CAPPED]
        str     r0, [r2, #SC_CAPREQ]
        str     r0, [r4, #HB_CAPMHZ]
        dsb
        sev
        msr     cpsr_c, r5
        mov     r0, #8                    @ Portable's slow/fast indices back
        ldr     r1, [r4, #HB_SAVSLOW]
        ldr     r2, [r4, #HB_SAVFAST]
        swi     0x62FCE                   @ XPortable_Speed2
        CLRV
        pop     {r0-r5, pc}
        .endif

        .ifdef  PLAT_A9
@ (b118) *MWCVoltage's raise off, the HAL's own regulator targets back (at
@ unload and at a restart; before, a reload raised the raised value again).
@ r11 = MW. Keeps every register.
volt_final:
        push    {r0-r5, lr}
        mrs     r3, cpsr
        ldr     r4, [r11, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #HB_VSTEP]
        ldr     r5, [r4, #HB_VANA]
        cmp     r0, #0
        cmpne   r5, #0
        beq     9f
        cpsid   i
        ldr     r0, [r5, #0x140]          @ PMU_REG_CORE: still MWC's value?
        ldr     r1, [r4, #HB_VMINE]
        cmp     r0, r1
        ldreq   r0, [r4, #HB_VBASE]
        dsb
        streq   r0, [r5, #0x140]
        dsb
        mov     r0, #0
        str     r0, [r4, #HB_VSTEP]
9:      msr     cpsr_c, r3
        msr     cpsr_f, r3
        pop     {r0-r5, pc}

@ (b118) At a restart: MWC's L2 prefetch setting back to the ROM's 0 (any
@ other value isn't MWC's). Keeps every register.
l2pf_off:
        push    {r0-r2, r4, lr}
        mrs     r2, cpsr
        adrl    r4, a9_l2va
        ldr     r4, [r4]
        cmp     r4, #0
        beq     9f
        add     r4, r4, #0xF00
        ldr     r0, [r4, #0x60]
        movw    r1, #0x000F
        movt    r1, #0x1000
        cmp     r0, r1
        moveq   r0, #0
        dsb
        streq   r0, [r4, #0x60]
        dsb
9:      msr     cpsr_f, r2
        pop     {r0-r2, r4, pc}

@ (b115) At load (r11 = MW): the L2C-310's data prefetch on, offset 15
@ (Prefetch Control &1000000F). ROOL's HAL leaves it off (0), so every L1
@ miss waited the whole DRAM latency: on the ARMX6, 16 MB reads went from
@ 139 to 393 MB/s with it on, and an 8 MB memset/memcpy stream from 454 to
@ 740 rounds; the MWCTest44/46 soak had no error (20 Dec 2026). Linux's
@ i.MX6 setting also turns on instruction prefetch; that adds nothing here
@ and was on in the one unexplained JIT failure, so it stays off, as does
@ double linefill (erratum 752271 on r3p1). MWC$L2Prefetch "off" (or 0)
@ before loading: not set, and MWC's own earlier setting is put back to 0.
@ Kept at unload (like WAITEN). Keeps every register.
l2pf_load:
        push    {r0-r6, lr}
        mrs     r6, cpsr
        adrl    r0, a9_l2va
        ldr     r4, [r0]
        cmp     r4, #0
        beq     9f
        ldr     r0, [r4, #0x100]          @ the L2 on?
        tst     r0, #1
        beq     9f
        add     r5, r11, #MW_EXT
        add     r4, r4, #0xF00
        ldr     r0, [r4, #0x60]           @ Prefetch Control as found
        str     r0, [r5, #EX_L2PF0]
        str     r0, [r5, #EX_L2PF1]
        sub     sp, sp, #16
        adrl    r0, str_l2pfvar
        mov     r1, sp
        mov     r2, #15
        mov     r3, #0
        mov     r4, #3                    @ expanded to a string
        swi     XOS_ReadVarVal
        movvs   r2, #0
        cmp     r2, #0
        ldrbne  r0, [sp]
        ldrbne  r1, [sp, #1]
        add     sp, sp, #16
        adrl    r4, a9_l2va
        ldr     r4, [r4]
        add     r4, r4, #0xF00
        beq     1f                        @ unset: on
        cmp     r0, #'0'                  @ "0" or "off"
        beq     3f
        orr     r0, r0, #0x20
        orr     r1, r1, #0x20
        cmp     r0, #'o'
        cmpeq   r1, #'f'
        bne     1f
3:
        ldr     r0, [r4, #0x60]           @ off: undo an earlier MWC's setting
        movw    r1, #0x000F               @ only (anything else is the HAL's)
        movt    r1, #0x1000
        cmp     r0, r1
        bne     9f
        mov     r0, #0
        b       2f
1:      movw    r0, #0x000F               @ data prefetch, offset 15
        movt    r0, #0x1000
2:      cpsid   i
        dsb
        str     r0, [r4, #0x60]
        dsb
        msr     cpsr_c, r6
        ldr     r0, [r4, #0x60]
        str     r0, [r5, #EX_L2PF1]
9:      msr     cpsr_f, r6
        pop     {r0-r6, pc}

@ (1.06) Callback after MWC's init (r12 = MW): turn the clock cap on, as
@ "*MWCClockCap <MHz>", on an i.MX6 Quad/DualLite. MWC$ClockCap sets the
@ speed ("852" when unset; 948 from 1.18 to 1.30) or "off" (or 0) leaves it off. On anything else
@ the command's own check refuses quietly. No errors reach anyone.
cap_auto:
        push    {r0-r6, lr}
        sub     sp, sp, #64
        adrl    r0, str_capvar
        add     r1, sp, #12               @ the value after "MWCClockCap "
        mov     r2, #30
        mov     r3, #0
        mov     r4, #3                    @ expanded to a string
        swi     XOS_ReadVarVal
        movvs   r2, #0
        add     r1, sp, #12
        cmp     r2, #0
        bne     1f
        mov     r0, #'8'                  @ unset: 852 (b131)
        strb    r0, [r1]
        mov     r0, #'5'
        strb    r0, [r1, #1]
        mov     r0, #'2'
        strb    r0, [r1, #2]
        mov     r2, #3
1:      add     r5, r1, r2                @ " { > null: }" after it: no output
        adrl    r6, str_capnull
3:      ldrb    r0, [r6], #1
        strb    r0, [r5], #1
        cmp     r0, #0
        bne     3b
        ldrb    r0, [r1]
        orr     r0, r0, #0x20
        cmp     r0, #'o'                  @ off
        cmpne   r0, #'0'
        beq     9f
        adrl    r0, str_capcmd            @ "MWCClockCap " in front
        mov     r1, sp
        mov     r2, #12
2:      ldrb    r3, [r0], #1
        strb    r3, [r1], #1
        subs    r2, r2, #1
        bne     2b
        mov     r0, sp
        swi     0x20005                   @ XOS_CLI
9:      add     sp, sp, #64
        CLRV
        pop     {r0-r6, pc}
str_capnull: .asciz " { > null: }"
str_l2pfvar: .asciz "MWC$L2Prefetch"
str_capvar: .asciz "MWC$ClockCap"
str_capcmd: .ascii "MWCClockCap "
        .balign 4
        .endif

@ (b103) *MWCClockCap [<MHz> | off]
cmd_cap:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        .ifndef PLAT_A9
        adrl    r0, e_notimx
        b       cmd_err
        .else
        mov     r7, r0
        mov     r8, r1
        ldr     r9, [r11, #MW_HIST]
        cmp     r9, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        mov     r12, r11                  @ (the cap routines want r12 = MW)
        ldr     r10, [r9, #HB_VANA]       @ map ANATOP (as *MWCVoltage) and the CCM
        cmp     r10, #0
        bne     1f
        mov     r0, #13
        movw    r1, #(ANA_PHYS & 0xFFFF)
        movt    r1, #(ANA_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        bvs     cmd_err
        ldr     r0, [r3, #0x260]
        lsr     r0, r0, #16
        cmp     r0, #0x63
        cmpne   r0, #0x61
        adrlne  r0, e_notimx
        bne     cmd_err
        str     r3, [r9, #HB_VANA]
1:      ldr     r0, [r9, #HB_CCM]
        cmp     r0, #0
        bne     2f
        mov     r0, #13
        movw    r1, #(CCM_PHYS & 0xFFFF)
        movt    r1, #(CCM_PHYS >> 16)
        mov     r2, #0x1000
        swi     0x20068
        bvs     cmd_err
        str     r3, [r9, #HB_CCM]
2:      cmp     r8, #0
        beq     50f
        ldr     r2, [r11, #MW_SC]
        ldrb    r0, [r7]
        orr     r0, r0, #0x20
        cmp     r0, #'o'
        bne     20f
        ldr     r0, [r9, #HB_CAPMHZ]      @ off
        cmp     r0, #0
        beq     50f
        ldr     r0, [r2, #SC_LIVE]
        cmp     r0, #0
        adrlne  r0, e_caplive
        bne     cmd_err
        mov     r4, r9
        bl      cap_stop
        b       50f
20:     mov     r0, #10                   @ <MHz>
        mov     r1, r7
        swi     XOS_ReadUnsigned
        bvs     cmd_err
        cmp     r2, #648
        blo     29f
        movw    r0, #996
        cmp     r2, r0
        bhi     29f
        mov     r0, #12                   @ DIV_SELECT = MHz / 12 (24 MHz x DIV / 2)
        DIVU    r1, r2, r0
        cmp     r1, #54
        blo     29f
        mul     r0, r1, r0
        str     r0, [r9, #HB_CAPMHZ]
        str     r1, [r9, #HB_CAPDIV]
        movw    r3, #852                  @ the regulator step the HAL uses
        cmp     r0, r3                    @ there: 1175 mV (19) to 852 MHz,
        movls   r1, #19                   @ 1225 mV (21) to 948, else 1250 (22)
        bls     21f
        movw    r3, #948
        cmp     r0, r3
        movls   r1, #21
        movhi   r1, #22
21:     str     r1, [r9, #HB_CAPSEL]
        ldr     r2, [r11, #MW_SC]
        ldr     r0, [r2, #SC_CAPMODE]
        cmp     r0, #0
        bne     22f                       @ already on: a new cap from the next switch
        mov     r0, #9                    @ hold Portable's slow at its fast, so
        swi     0x62FCE                   @ only MWC moves the clock
        bvs     cmd_err
        str     r1, [r9, #HB_SAVSLOW]
        str     r2, [r9, #HB_SAVFAST]
        mov     r1, r2
        mov     r0, #8
        swi     0x62FCE
        ldr     r0, [r9, #HB_CCM]         @ (b104, after the hold: the HAL's slow
        ldr     r1, [r0, #0x10]           @ setting may differ) the clock must
        tst     r1, #7                    @ come straight from the PLL: CACRR
        ldreq   r1, [r0, #0x0C]           @ ARM_PODF /1, CCSR on pll1_main
        tsteq   r1, #4
        beq     23f
        mov     r0, #8                    @ no: Portable back, refuse
        ldr     r1, [r9, #HB_SAVSLOW]
        ldr     r2, [r9, #HB_SAVFAST]
        swi     0x62FCE
        mov     r0, #0
        str     r0, [r9, #HB_CAPMHZ]
        b       29f
23:     ldr     r2, [r11, #MW_SC]
        mov     r0, #0
        str     r0, [r2, #SC_CAPPED]
        str     r0, [r2, #SC_CAPREQ]
        str     r0, [r9, #HB_CAPIDLE]
        dsb
        mov     r0, #1
        str     r0, [r2, #SC_CAPMODE]
        dsb
22:     b       50f
29:     adrl    r0, e_capbad
        b       cmd_err
50:     PS      "MWC clock cap: "
        ldr     r0, [r9, #HB_CAPMHZ]
        cmp     r0, #0
        bne     51f
        PS      "off"
        b       52f
51:     bl      pdec
        PS      " MHz while the workers have work ("
        ldr     r2, [r11, #MW_SC]
        ldr     r0, [r2, #SC_CAPPED]
        cmp     r0, #0
        bne     53f
        PS      "not capped now"
        b       54f
53:     PS      "capped now"
54:     PS      "); capped "
        ldr     r0, [r9, #HB_CAPN]
        bl      pdec
        PS      " times, given back "
        ldr     r0, [r9, #HB_UNCAPN]
        bl      pdec
        PS      ", re-capped after another change "
        ldr     r0, [r9, #HB_CAPRE]
        bl      pdec
        PS      ", give-backs put off (lock held) "
        ldr     r0, [r9, #HB_CAPBUSY]
        bl      pdec
        PS      ", PLL lock failures capping "
        ldr     r0, [r9, #HB_CAPFAIL]
        bl      pdec
        PS      ", giving back "          @ (b112) left at the cap's clock
        ldr     r0, [r9, #HB_UNCAPFAIL]
        bl      pdec
        PS      "; longest switch "
        ldr     r0, [r9, #HB_CAPLONG]
        movw    r1, #1000                 @ ticks -> us (counter MHz)
        ldr     r2, [r11, #MW_FREQ]
        DIVU    r2, r2, r1
        DIVU    r2, r2, r1
        cmp     r2, #0
        moveq   r2, #1
        DIVU    r0, r0, r2
        bl      pdec
        PS      " us; Portable's slow/fast indices to restore "
        ldr     r0, [r9, #HB_SAVSLOW]
        bl      pdec
        PS      "/"
        ldr     r0, [r9, #HB_SAVFAST]
        bl      pdec
52:     bl      pnl
        ldr     r10, [r9, #HB_VANA]
        PS      "Clock now: PLL_ARM &"
        ldr     r0, [r10, #0]
        bl      phex
        PS      " = "
        and     r0, r0, #0x7F
        mov     r1, #12
        mul     r0, r0, r1
        bl      pdec
        PS      " MHz; regulators (PMU_REG_CORE &"
        ldr     r7, [r10, #0x140]
        mov     r0, r7
        bl      phex
        PS      "): ARM "
        and     r0, r7, #31
        bl      volt_pmv
        PS      ", SoC "
        lsr     r0, r7, #18
        and     r0, r0, #31
        bl      volt_pmv
        bl      pnl
        CLRV
        pop     {r7-r11, pc}
        .endif

@ (b96) *MWCWatch [<address> <length> | off | save <file>]
cmd_watch:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     50f
        ldrb    r2, [r0]
        orr     r2, r2, #0x20
        cmp     r2, #'o'                  @ off
        bne     10f
        bl      watch_free
        PS      "MWC watch off"
        bl      pnl
        b       90f
10:     cmp     r2, #'s'                  @ save <file>
        bne     20f
11:     ldrb    r2, [r0], #1              @ skip the word and spaces
        cmp     r2, #' '
        bhi     11b
12:     ldrb    r2, [r0]
        cmp     r2, #' '
        addeq   r0, r0, #1
        beq     12b
        mov     r1, r0
        ldr     r4, [r11, #MW_WBLK]
        cmp     r4, #0
        beq     50f
        mov     r0, #10
        movw    r2, #0xFFD
        add     r5, r4, #0x4000           @ the header and the 4 pages
        add     r5, r5, #WB_CAP
        swi     XOS_File
        bvs     99f
        b       90f
20:     mov     r1, r0                    @ <address> <length>
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     99f
        mov     r7, r2
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     99f
        mov     r8, r2
        bl      watch_free
        bic     r7, r7, #0xFF0
        bic     r7, r7, #0x00F
        add     r8, r8, #0xFF0
        add     r8, r8, #0x00F
        lsr     r8, r8, #12               @ pages
        cmp     r8, #0
        beq     50f
        mov     r0, #6
        mov     r3, r8, lsl #2
        add     r3, r3, #WB_SUMS
        swi     XOS_Module
        bvs     99f
        mov     r4, r2
        mov     r0, #0
        mov     r1, #0
13:     str     r0, [r4, r1]
        add     r1, r1, #4
        cmp     r1, #WB_SUMS
        blo     13b
        str     r7, [r4, #WB_BASE]
        str     r8, [r4, #WB_NP]
        mov     r6, #0                    @ the sums now
14:     add     r0, r7, r6, lsl #12
        bl      watch_sum
        add     r1, r4, #WB_SUMS
        str     r0, [r1, r6, lsl #2]
        add     r6, r6, #1
        cmp     r6, r8
        blo     14b
        str     r4, [r11, #MW_WBLK]
50:     PS      "MWC watch: "             @ the counts
        ldr     r4, [r11, #MW_WBLK]
        cmp     r4, #0
        bne     51f
        PS      "off"
        bl      pnl
        b       90f
51:     PS      "&"
        ldr     r0, [r4, #WB_BASE]
        bl      phex
        PS      ", "
        ldr     r0, [r4, #WB_NP]
        bl      pdec
        PS      " pages; sweeps "
        ldr     r0, [r4, #WB_SWEEPS]
        bl      pdec
        PS      ", pages changed "
        ldr     r0, [r4, #WB_BAD]
        bl      pdec
        PS      ", checks skipped (not mapped) "
        ldr     r0, [r4, #WB_SKIP]
        bl      pdec
        ldr     r0, [r4, #WB_BAD]
        cmp     r0, #0
        beq     52f
        PS      "; first &"
        ldr     r0, [r4, #WB_FADDR]
        bl      phex
        PS      " at "
        ldr     r0, [r4, #WB_FTIME]
        bl      pdec
        PS      " cs, last &"
        ldr     r0, [r4, #WB_LADDR]
        bl      phex
        PS      " at "
        ldr     r0, [r4, #WB_LTIME]
        bl      pdec
        PS      " cs (monotonic); captured "
        ldr     r0, [r4, #WB_NCAP]
        bl      pdec
52:     bl      pnl
90:     CLRV
        pop     {r7-r11, pc}
99:     SETV
        pop     {r7-r11, pc}

@ (b96) r0 = a page's address -> r0 its sum, or &FFFFFFFF if it isn't
@ mapped (privileged read). IRQs off around the ATS/PAR. Keeps r1-r12.
watch_sum:
        push    {r1-r6, lr}
        mov     r5, r0
        mrs     r6, cpsr
        cpsid   i
        mcr     p15, 0, r5, c7, c8, 0     @ ATS1CPR
        isb
        mrc     p15, 0, r1, c7, c4, 0     @ PAR
        msr     cpsr_c, r6
        tst     r1, #1
        mvnne   r0, #0
        bne     9f
        mov     r0, #0
        add     r6, r5, #4096
1:      ldmia   r5!, {r1-r4}
        add     r0, r1, r0, ror #31
        add     r0, r2, r0, ror #31
        add     r0, r3, r0, ror #31
        add     r0, r4, r0, ror #31
        cmp     r5, r6
        blo     1b
        cmn     r0, #1                    @ (the 'not mapped' value)
        moveq   r0, #0
9:      pop     {r1-r6, pc}

@ (b96) From smp_tick (SVC, IRQs off; r12 = MW): check the next 16 pages.
@ Keeps every register and the flags.
watch_tick:
        push    {r0-r11, lr}
        mrs     r11, apsr
        ldr     r4, [r12, #MW_WBLK]
        cmp     r4, #0
        beq     9f
        mov     r7, #16
1:      ldr     r6, [r4, #WB_NEXT]
        ldr     r8, [r4, #WB_NP]
        cmp     r6, r8
        blo     2f
        mov     r6, #0
        ldr     r0, [r4, #WB_SWEEPS]
        add     r0, r0, #1
        str     r0, [r4, #WB_SWEEPS]
2:      add     r0, r6, #1
        str     r0, [r4, #WB_NEXT]
        ldr     r5, [r4, #WB_BASE]
        add     r5, r5, r6, lsl #12       @ the page
        mov     r0, r5
        bl      watch_sum
        cmn     r0, #1
        ldreq   r1, [r4, #WB_SKIP]
        addeq   r1, r1, #1
        streq   r1, [r4, #WB_SKIP]
        beq     8f
        add     r2, r4, #WB_SUMS
        ldr     r1, [r2, r6, lsl #2]
        cmp     r1, r0
        beq     8f
        str     r0, [r2, r6, lsl #2]      @ changed (or newly mapped)
        cmn     r1, #1
        beq     8f
        ldr     r1, [r4, #WB_BAD]
        add     r1, r1, #1
        str     r1, [r4, #WB_BAD]
        str     r5, [r4, #WB_LADDR]
        ldr     r0, [r12, #MW_SMPTK]      @ (2 cs ticks; *2 for cs)
        lsl     r0, r0, #1
        str     r0, [r4, #WB_LTIME]
        cmp     r1, #1
        streq   r5, [r4, #WB_FADDR]
        streq   r0, [r4, #WB_FTIME]
        ldr     r1, [r4, #WB_NCAP]
        cmp     r1, #4
        bhs     8f
        add     r2, r4, #WB_CAPA
        str     r5, [r2, r1, lsl #2]
        add     r2, r4, #WB_CAP
        add     r2, r2, r1, lsl #12
        add     r1, r1, #1
        str     r1, [r4, #WB_NCAP]
        mov     r3, #0
3:      ldr     r0, [r5, r3]
        str     r0, [r2, r3]
        add     r3, r3, #4
        cmp     r3, #4096
        blo     3b
8:      subs    r7, r7, #1
        bne     1b
9:      msr     apsr_nzcvq, r11
        pop     {r0-r11, pc}

@ (b96) Stop watching: the block freed. r11 = MW. Keeps every register.
watch_free:
        push    {r0-r3, lr}
        ldr     r2, [r11, #MW_WBLK]
        cmp     r2, #0
        beq     9f
        mov     r0, #0
        str     r0, [r11, #MW_WBLK]
        mov     r0, #7
        swi     XOS_Module
9:      pop     {r0-r3, pc}

@ (b98) Core 0's interrupt history. Build 97 put veneers on the processor
@ vectors (OS_ClaimProcessorVector), and the abort chain broke behind them
@ (0 A.D. died committing a stack page, then the Filer went wrong): a
@ module that claims and releases a vector itself can't release under a
@ later claimant. Now no vector is claimed: the centisecond ticker
@ (TickerV, in the timer interrupt) and MWC's doorbell interrupt each
@ record where core 0 will return to (the kernel's frame at the top of the
@ IRQ stack), the mode it came from and MWC's tick, in the 4096-entry ring.

@ (b98) Record the interrupted pc and PSR from the IRQ stack's top frame.
@ r0 = type (1 timer, 5 doorbell), r12 = MW. IRQ mode, IRQs off. Keeps
@ every register and the flags.
hist_rec:
        push    {r0-r5, lr}
        mrs     r5, apsr
        ldr     r4, [r12, #MW_HIST]
        cmp     r4, #0
        beq     9f
        ldr     r1, [r4, #HB_FROZEN]
        cmp     r1, #0
        bne     9f
        ldr     r3, [r12, #MW_IRQTOP]
        cmp     r3, #0
        beq     9f
        ldr     r1, [r4, #HB_IDX]
        add     r1, r1, #1
        ubfx    r1, r1, #0, #12
        str     r1, [r4, #HB_IDX]
        add     r2, r4, #HB_RING
        add     r2, r2, r1, lsl #3
        ldr     r1, [r3, #-4]             @ the return pc
        str     r1, [r2]
        ldr     r1, [r3, #-12]            @ the interrupted PSR
        and     r1, r1, #0xFF
        orr     r1, r1, r0, lsl #8
        ldr     r0, [r12, #MW_SMPTK]
        orr     r1, r1, r0, lsl #16
        str     r1, [r2, #4]
        ldr     r1, [r4, #HB_TOTAL]
        add     r1, r1, #1
        str     r1, [r4, #HB_TOTAL]
9:      msr     apsr_nzcvq, r5
        pop     {r0-r5, pc}

@ (b98) The ring. r11 = MW. Keeps every register; no error.
hist_on:
        push    {r0-r4, lr}
        mov     r0, #6
        movw    r3, #(HB_SIZE & 0xFFFF)
        movt    r3, #(HB_SIZE >> 16)
        swi     XOS_Module
        bvs     9f
        mov     r4, r2
        mov     r0, #0
        mov     r1, #0
1:      str     r0, [r4, r1]
        add     r1, r1, #4
        cmp     r1, #HB_RING
        blo     1b
        movw    r0, #0x4948               @ "HIST"
        movt    r0, #0x5453
        str     r0, [r4, #HB_MAGIC]
        str     r4, [r11, #MW_HIST]
        ldr     r1, [r11, #MW_SC]         @ (b103) no cap from an earlier load:
        cmp     r1, #0                    @ the workers run freely
        movne   r0, #0
        strne   r0, [r1, #SC_CAPMODE]
        strne   r0, [r1, #SC_CAPPED]
        strne   r0, [r1, #SC_CAPREQ]
9:      CLRV
        pop     {r0-r4, pc}

@ (b98) Free the ring. r11 = MW. Keeps every register.
hist_off:
        push    {r0-r3, lr}
        ldr     r2, [r11, #MW_HIST]
        cmp     r2, #0
        beq     9f
        mov     r0, #0
        str     r0, [r11, #MW_HIST]
        mov     r0, #7
        swi     XOS_Module
9:      CLRV
        pop     {r0-r3, pc}

@ (b99) MWC$HistFrozen: the tick of the freeze, or 0 when recording, so a
@ program's fault handler can read back that its freeze arrived.
@ r4 = the block, r11 = MW. Keeps every register; no error.
hist_var:
        push    {r0-r4, lr}
        sub     sp, sp, #16
        mov     r0, #0
        ldr     r1, [r4, #HB_FROZEN]
        cmp     r1, #0
        ldrne   r0, [r4, #HB_FRZTK]
        mov     r1, sp
        mov     r2, #16
        swi     XOS_ConvertCardinal4
        bvs     9f
        sub     r2, r1, r0                @ its length
        adr     r0, str_hfvar
        mov     r1, sp
        mov     r3, #0
        mov     r4, #0
        swi     XOS_SetVarVal
9:      add     sp, sp, #16
        CLRV
        pop     {r0-r4, pc}
str_hfvar: .asciz "MWC$HistFrozen"
        .balign 4

@ (b97) *MWCHist [<n> | freeze | on | find <address>]
cmd_hist:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        ldr     r4, [r11, #MW_HIST]
        cmp     r4, #0
        bne     1f
        PS      "MWC interrupt history: not running"
        bl      pnl
        b       90f
1:      ldr     r2, [r4, #HB_CMDS]        @ (b99)
        add     r2, r2, #1
        str     r2, [r4, #HB_CMDS]
        mov     r7, #32                   @ entries to show
        mvn     r8, #0                    @ find: none
        cmp     r1, #0
        beq     20f
        ldrb    r2, [r0]
        orr     r2, r2, #0x20
        cmp     r2, #'f'
        bne     10f
        ldrb    r3, [r0, #1]
        orr     r3, r3, #0x20
        cmp     r3, #'r'                  @ freeze
        bne     11f
        mov     r3, #1                    @ (b99) latched: only *MWCHist on
        str     r3, [r4, #HB_FROZEN]      @ (or a reload) records again
        ldr     r3, [r11, #MW_SMPTK]
        str     r3, [r4, #HB_FRZTK]
        ldr     r3, [r4, #HB_FRZN]
        add     r3, r3, #1
        str     r3, [r4, #HB_FRZN]
        bl      hist_var                  @ MWC$HistFrozen = the tick
        b       20f
11:     ldrb    r2, [r0], #1              @ find <address>
        cmp     r2, #' '
        bhi     11b
        mov     r1, r0
        mov     r0, #16
        swi     XOS_ReadUnsigned
        bvs     99f
        mov     r8, r2
        movw    r7, #4096
        b       20f
10:     cmp     r2, #'o'                  @ on
        bne     12f
        mov     r3, #0
        str     r3, [r4, #HB_FROZEN]
        bl      hist_var                  @ (b99) MWC$HistFrozen = 0
        b       20f
12:
        mov     r1, r0                    @ <n>
        mov     r0, #10
        swi     XOS_ReadUnsigned
        bvs     99f
        cmp     r2, #4096
        movhi   r2, #4096
        mov     r7, r2
20:     PS      "MWC interrupt history (core 0: timer and doorbell): entries "
        ldr     r0, [r4, #HB_TOTAL]
        bl      pdec
        ldr     r0, [r4, #HB_FROZEN]
        cmp     r0, #0
        beq     21f
        PS      " (frozen at tick "
        ldr     r0, [r4, #HB_FRZTK]
        bl      pdec
        PS      ")"
21:     PS      "; freezes asked "
        ldr     r0, [r4, #HB_FRZN]
        bl      pdec
        PS      ", commands "
        ldr     r0, [r4, #HB_CMDS]
        bl      pdec
        PS      "; tick now "
        ldr     r0, [r11, #MW_SMPTK]
        bl      pdec
        PS      " (2 cs)"
        bl      pnl
        PS      "  CPU speed changes by MWC: "    @ (b100)
        ldr     r0, [r4, #HB_SPIDX]
        bl      pdec
        ldr     r0, [r11, #MW_NOHOLD]
        cmp     r0, #0
        beq     27f
        PS      " (clock hold off)"
27:     ldr     r5, [r4, #HB_SPIDX]
        mov     r6, #0
28:     cmp     r6, #4                    @ the newest 4
        bhs     29f
        cmp     r6, r5
        bhs     29f
        sub     r0, r5, r6
        sub     r0, r0, #1
        and     r0, r0, #15
        add     r9, r4, r0, lsl #3
        PS      "; tick "
        ldr     r0, [r9, #HB_SPLOG]
        bl      pdec
        ldr     r10, [r9, #HB_SPLOG+4]
        and     r0, r10, #0xFF
        cmp     r0, #1
        bne     30f
        PS      " held 'fast' "
        b       31f
30:     PS      " 'slow' back "
31:     lsr     r0, r10, #8
        bl      pdec
        PS      " MHz"
        add     r6, r6, #1
        b       28b
29:     bl      pnl
        PS      "  newest first:"
        bl      pnl
        ldr     r5, [r4, #HB_IDX]         @ newest
        mov     r6, #0                    @ shown/looked
        ldr     r9, [r4, #HB_TOTAL]
        cmp     r9, #4096
        movhi   r9, #4096
22:     cmp     r6, r7
        bhs     90f
        cmp     r6, r9
        bhs     90f
        add     r2, r4, #HB_RING
        add     r2, r2, r5, lsl #3
        ldr     r0, [r2]
        ldr     r10, [r2, #4]
        cmn     r8, #1                    @ find: only near the address
        beq     23f
        sub     r3, r0, r8
        add     r3, r3, #16
        cmp     r3, #32
        bhi     25f
23:     PS      "  &"
        bl      phex
        and     r0, r10, #0xF00
        cmp     r0, #0x100
        bne     24f
        PS      " timer IRQ"
        b       26f
24:     PS      " doorbell IRQ"
26:     PS      " from mode &"
        and     r0, r10, #0x1F
        bl      phex
        PS      " tick "
        lsr     r0, r10, #16
        bl      pdec
        PS      " (#"
        mov     r0, r6
        bl      pdec
        PS      " back)"
        bl      pnl
25:     add     r6, r6, #1
        sub     r5, r5, #1
        ubfx    r5, r5, #0, #12
        b       22b
90:     CLRV
        pop     {r7-r11, pc}
99:     SETV
        pop     {r7-r11, pc}

cmd_prb:
        push    {r7-r11, lr}
        ldr     r11, [r12]
        cmp     r11, #0
        adrleq  r0, e_noinit
        beq     cmd_err
        cmp     r1, #0
        beq     5f
        ldrb    r2, [r0]
        orr     r2, r2, #0x20
        ldrb    r1, [r0, #1]
        orr     r1, r1, #0x20
        cmp     r1, #'n'
        moveq   r1, #1
        movne   r1, #0
        cmp     r2, #'a'                  @ (0.31) auto
        moveq   r1, #2
        str     r1, [r11, #MW_ANYPRB]
        ldr     r1, [r11, #MW_SMPTK]      @ (look again now)
        sub     r1, r1, #50
        str     r1, [r11, #MW_V3DCHK]
5:      ldr     r1, [r11, #MW_SMPTK]
        sub     r1, r1, #50
        str     r1, [r11, #MW_V3DCHK]
        PS      "MWC probe of other tasks' GPU waits: "
        ldr     r0, [r11, #MW_ANYPRB]
        cmp     r0, #0
        bne     1f
        PS      "off"
        b       2f
1:      cmp     r0, #2
        beq     3f
        PS      "on"
        b       2f
3:      bl      v3d_check
        PS      "auto: "
        ldr     r0, [r11, #MW_V3DOK]
        cmp     r0, #0
        bne     4f
        PS      "off (V3DRender 0.59 or later isn't loaded)"
        b       2f
4:      PS      "on (V3DRender 0.59 or later is loaded)"
2:      PS      "; answered at once "
        ldr     r0, [r11, #MW_ANYOK]
        bl      pdec
        PS      ", not done yet "
        ldr     r0, [r11, #MW_ANYN]
        bl      pdec
        PS      "; idle workers moved off a freed table "
        ldr     r0, [r11, #MW_TTBDROP]
        bl      pdec
        PS      "; callbacks run "         @ (0.35)
        ldr     r0, [r11, #MW_CBRUNS]
        bl      pdec
        PS      ", pending now "
        ldr     r0, [r11, #MW_CBPEND]
        bl      pdec
        PS      ", lost and asked again "
        ldr     r0, [r11, #MW_CBHEAL]
        bl      pdec
        bl      pnl
        CLRV
        pop     {r7-r11, pc}

@ (0.25) Watchdog on, limit r7 seconds: note the screen, arm, tell the workers.
wd_on:  push    {r0-r6, lr}
        sub     sp, sp, #48
        adr     r0, wd_vars
        mov     r1, sp
        swi     XOS_ReadVduVariables
        ldmvcia sp, {r0-r4}
        movvs   r0, #0
        str     r0, [r11, #MW_WDSCR]
        str     r1, [r11, #MW_WDLL]
        str     r2, [r11, #MW_WDBPP]
        add     r3, r3, #1
        add     r4, r4, #1
        str     r3, [r11, #MW_WDW]
        str     r4, [r11, #MW_WDH]
        add     sp, sp, #48
        ldr     r0, [r11, #MW_FREQ]
        mul     r0, r7, r0
        str     r0, [r11, #MW_WDLIM]
        ldr     r0, [r11, #MW_SMPTK]
        str     r0, [r11, #MW_WDSEEN]
        RDCNT    r0, r1
        str     r0, [r11, #MW_WDT0]
        mov     r0, #0
        str     r0, [r11, #MW_WDFIRED]
        mov     r0, #1
        str     r0, [r11, #MW_WDON]
        mov     r0, r11
        bl      wd_tell
        pop     {r0-r6, pc}
wd_vars: .word  148, 6, 9, 11, 12, -1     @ ScreenStart, LineLength, Log2BPP, XWindLimit, YWindLimit

@ (0.25) Watchdog off (also at finalisation).
wd_off: push    {r0-r2, lr}
        mov     r0, #0
        str     r0, [r11, #MW_WDON]
        bl      wd_tell
        swi     XOS_ReadMonotonicTime     @ (0.35) a worker may be drawing (up
        add     r2, r0, #200              @ to about 0.5 s) into MW: wait for it,
1:      ldr     r1, [r11, #MW_WDFIRED]    @ as finalisation frees MW next
        cmp     r1, #1
        bne     2f
        swi     XOS_ReadMonotonicTime
        cmp     r0, r2
        blo     1b
2:      pop     {r0-r2, pc}

@ r0 -> each worker's D2_WDMW, then wake them.
wd_tell:
        push    {r1-r4, lr}
        ldr     r1, [r11, #MW_WB]
        cmp     r1, #0
        beq     9f
        ldr     r2, [r11, #MW_NW]
        mov     r3, #1
1:      cmp     r3, r2
        bhi     8f
        add     r4, r1, #WH_D2
        ldr     r4, [r4, r3, lsl #2]
        cmp     r4, #0
        strne   r0, [r4, #D2_WDMW]
        add     r3, r3, #1
        b       1b
8:      dsb
        sev
9:      pop     {r1-r4, pc}

@ =========================================================================
@ The worker image: copied into the worker block, run by the worker cores
@ (and its sc_ routines by core 0 too). Position independent; each worker
@ finds its own data through TPIDRPRW.
        .balign 32
wk_start:
        .word   wk_entry - wk_start
        .word   wk_vtab - wk_start
        .word   wk_exit - wk_start
        .word   sc_lock - wk_start
        .word   sc_unlock - wk_start
        .word   sc_push - wk_start
        .word   sc_wake - wk_start
        .word   sc_reap - wk_start
        .word   sc_qremove - wk_start
        .word   sc_unlink_wait - wk_start
        .word   sc_unlink_fwd - wk_start
        .word   wk_adopt - wk_start

@ From stage 1, MMU on with the temporary table: r2 = stage 1 data
@ (logical), r3 = this core's D2, r4 = the OS's TTBR0.
wk_entry:
        mcr     p15, 0, r4, c2, c0, 0
        isb
        mov     r0, #0
        mcr     p15, 0, r0, c8, c7, 0     @ TLBIALL
        mcr     p15, 0, r0, c7, c5, 0     @ ICIALLU
        mcr     p15, 0, r0, c7, c5, 6     @ BPIALL
        dsb
        isb
        mov     r0, #5
        str     r0, [r2, #D1_PROG]
        mov     r5, r2
        b       wk_common

@ From an older worker image (a reload of MWC): SVC mode, IRQs off, MMU on,
@ r3 = this core's D2 in the new block.
wk_adopt:
        mov     r5, #0
@ r3 = this core's D2, r5 = stage 1's progress word (0 when adopting).
wk_common:
        mcr     p15, 0, r3, c13, c0, 4    @ TPIDRPRW = this core's data
        mov     r12, r3
        str     r5, [r12, #D2_PROGLOG]
        ldr     r0, [r12, #D2_STK_ABT]
        cps     #0x17
        mov     sp, r0
        ldr     r0, [r12, #D2_STK_UND]
        cps     #0x1b
        mov     sp, r0
        ldr     r0, [r12, #D2_STK_IRQ]
        cps     #0x12
        mov     sp, r0
        ldr     r0, [r12, #D2_STK_FIQ]
        cps     #0x11
        mov     sp, r0
        cps     #0x13
        ldr     sp, [r12, #D2_STK_SVC]
        adrl    r0, wk_vtab
        mcr     p15, 0, r0, c12, c0, 0    @ VBAR: this image's vectors
        isb
        mov     r0, #0xf00000
        mcr     p15, 0, r0, c1, c0, 2     @ CPACR: VFP/NEON
        isb
        mov     r0, #0x40000000
        vmsr    fpexc, r0
        vmrs    r0, fpexc
        str     r0, [r12, #D2_FPEXC]
        .ifndef PLAT_A9
        mov     r0, #0xF7                 @ CNTKCTL: user mode may read the counters;
        mcr     p15, 0, r0, c14, c1, 0    @ an event every 2^16 ticks (deadlines)
        .endif
        mrc     p15, 0, r0, c1, c0, 0
        str     r0, [r12, #D2_SCTLR]
        mrc     p15, 0, r0, c2, c0, 0
        str     r0, [r12, #D2_TTBR0]
        mrc     p15, 0, r0, c0, c0, 5
        str     r0, [r12, #D2_MPIDR]
        mrs     r0, cpsr
        str     r0, [r12, #D2_CPSR]
        mov     r0, #0
        TMRCTL     r0    @ timer off
        ldr     r0, [r12, #D2_TIMERDEV]   @ this core's timer PPI (banked: enabled here)
        ldr     r9, [r12, #D2_HALSB]
        ldr     r3, [r12, #D2_IRQEN]
        blx     r3
        mrc     p15, 0, r12, c13, c0, 4
        str     r0, [r12, #D2_ENRES]
        ldr     r0, [r12, #D2_DBDEV]      @ (b65) and its doorbell (SGI 0;
        cmp     r0, #0                    @ b109 the Pi's too, for holds)
        ble     1f
        ldr     r9, [r12, #D2_HALSB]
        ldr     r3, [r12, #D2_IRQEN]
        blx     r3
        mrc     p15, 0, r12, c13, c0, 4
1:
        movw    r0, #(MAGIC & 0xFFFF)
        movt    r0, #(MAGIC >> 16)
        str     r0, [r12, #D2_READY]
        dsb                               @ (b118) then this, the last thing done
        mov     r0, #6                    @ to the bootstrap page: core 0 frees it
        cmp     r5, #0
        strne   r0, [r5, #D1_PROG]
        dsb
        sev

@ Look for a thread. SVC mode, IRQs off.
sched_idle:
        cpsid   if, #0x13                 @ (0.45: FIQ too)
        mrc     p15, 0, r12, c13, c0, 4
        ldr     sp, [r12, #D2_STK_SVC]
        mov     r0, #0
        TMRCTL     r0    @ timer off
        isb
        str     r0, [r12, #D2_CUR]
        str     r0, [r12, #D2_STATE]
        ldr     r10, [r12, #D2_SCHED]
        ldr     r1, [r12, #D2_CORE]
        add     r1, r10, r1, lsl #2
        str     r0, [r1, #SC_CUR]
        ldr     r1, [r10, #SC_PUSHES]     @ look at the queue once whatever we
        mvn     r1, r1                    @ saw last time: we may have taken
        str     r1, [r12, #D2_SEENP]      @ one thread and left ours queued
1:      ldr     r1, [r10, #SC_MOVETO]     @ a newer MWC wants this core
        cmp     r1, #0
        bne     rehome
        ldr     r1, [r10, #SC_NDLLO]      @ a futex deadline passed?
        ldr     r2, [r10, #SC_NDLHI]
        orrs    r3, r1, r2
        beq     2f
        RDCNT    r3, r4
        subs    r3, r3, r1
        sbcs    r4, r4, r2
        blo     2f
        bl      sc_lock
        bl      sc_expire
        bl      sc_unlock
2:      ldr     r1, [r10, #SC_HOLD]       @ look without the lock first: taking
        cmp     r1, #0                    @ it (LDREX/STREX) sets the event
        bne     3f                        @ register, so WFE wouldn't sleep
        ldr     r1, [r10, #SC_HEAD]
        ldr     r2, [r10, #SC_TAIL]
        cmp     r1, r2
        beq     3f
        ldr     r1, [r10, #SC_CAPMODE]    @ (b103) work, but the clock isn't
        cmp     r1, #0                    @ at the cap yet: ask core 0 for it
        beq     23f                       @ and wait (it sevs when it's done)
        ldr     r1, [r10, #SC_CAPPED]
        cmp     r1, #0
        bne     23f
        ldr     r1, [r10, #SC_CAPREQ]
        cmp     r1, #0
        bne     3f
        mov     r1, #1
        str     r1, [r10, #SC_CAPREQ]
        dsb
        ldr     r1, [r10, #SC_NODB]       @ (doorbell off: core 0's ticker sees it)
        cmp     r1, #0
        bne     3f
        ldr     r0, [r12, #D2_DBELL]      @ ring core 0
        mov     r1, #1
        DBRING
        mrc     p15, 0, r12, c13, c0, 4
        b       3f
23:
        ldr     r1, [r10, #SC_PUSHES]     @ anything new since our last look?
        ldr     r2, [r10, #SC_REL]
        ldr     r3, [r12, #D2_SEENP]
        ldr     r4, [r12, #D2_SEENR]
        cmp     r1, r3
        cmpeq   r2, r4
        beq     3f
        str     r1, [r12, #D2_SEENP]
        str     r2, [r12, #D2_SEENR]
        bl      pop
        cmp     r0, #0
        bne     run
3:      ldr     r1, [r12, #D2_TTBDROP]    @ (0.28) core 0 is freeing the
        cmp     r1, #0                    @ private table we're on: the OS's
        beq     4f
        mov     r1, #0
        bl      setttb
        str     r1, [r12, #D2_CURTTB]
        dsb
        str     r1, [r12, #D2_TTBDROP]
4:      bl      l1_answer                 @ (b120: an idle Pi worker takes no IRQs)
        LATEABT D2_LAN                    @ (b121)
        bl      wd_check                  @ (0.25)
        ldr     r1, [r10, #SC_NDLLO]      @ (0.33) the timer's event stream
        ldr     r2, [r10, #SC_NDLHI]      @ (a wake about every 1.2 ms) only
        orr     r1, r1, r2                @ while a futex deadline is pending
        ldr     r2, [r12, #D2_WDMW]       @ or the watchdog is on: otherwise
        orr     r1, r1, r2                @ sleep until a SEV (new work, a
        .ifdef  PLAT_A9                   @ deadline, a hold released, a move)
        @ (A9) No event stream: the private timer, 1 ms, with IRQs let in
        @ (the tick SEVs when idle, so one just before the WFE isn't lost).
        @ And on the ARMX6 something keeps setting the event register (WFE
        @ came back about 5 million times a second, first load): after 64
        @ wakes in a row that found nothing, WFI with the 1 ms timer instead,
        @ until there's work again (new work waits up to 1 ms then).
        ldr     r2, [r12, #D2_EMPTY]
        add     r2, r2, #1
        str     r2, [r12, #D2_EMPTY]
        cmp     r2, #64
        bhs     .Lidle_wfi
        cmp     r1, #0
        beq     .Lidle_nowake
        ldr     r1, [r12, #D2_SLICE]
        TMRVAL  r1
        mov     r1, #1
        TMRCTL  r1
.Lidle_nowake:
        ldr     r1, [r12, #D2_WFES]
        add     r1, r1, #1
        str     r1, [r12, #D2_WFES]
        cpsie   i
        wfe
        cpsid   i
        b       1b
.Lidle_wfi:
        mov     r3, r1                    @ (b118) idle for over a second, with no
        ldr     r1, [r12, #D2_SLICE]      @ deadline and no watchdog: a tick each
        cmp     r3, #0                    @ 10 ms, not 1. New work and a table
        bne     .Lidle_t1                 @ drop ring this core's doorbell
        movw    r3, #1064
        cmp     r2, r3
        addhs   r1, r1, r1, lsl #2
        lslhs   r1, r1, #1
.Lidle_t1:
        TMRVAL  r1
        mov     r1, #1
        TMRCTL  r1
        ldr     r1, [r12, #D2_WFES]
        add     r1, r1, #1
        str     r1, [r12, #D2_WFES]
        @ (b65) Asleep in WFI: say so (SC_WFIB, this core's byte), so new
        @ work rings this core's doorbell (sc_push), then look at the queue
        @ once more (work pushed before the byte was seen).
        ldr     r2, [r12, #D2_CORE]
        add     r2, r2, #SC_WFIB
        mov     r1, #1
        strb    r1, [r10, r2]
        dsb
        ldr     r1, [r10, #SC_HEAD]
        ldr     r3, [r10, #SC_TAIL]
        cmp     r1, r3
        bne     .Lidle_up
        ldr     r3, [r12, #D2_TICKS]      @ (b64) WFI comes back early on the
        ldr     r4, [r12, #D2_DBW]        @ ARMX6 too (about 450 times a tick,
.Lidle_w2:                                @ nothing pending: b63's record). So
        dsb                               @ sleep again, looking only at this
        wfi                               @ core's own data, until the timer
        cpsie   i                         @ has ticked or the doorbell rang.
        isb                               @ (b124) IRQs masked at the WFI (one
        cpsid   i                         @ that waits still wakes it): let in
                                          @ before, a doorbell could be taken
                                          @ just ahead of the WFI, which then
                                          @ slept to the timer, up to 10 ms
        ldr     r1, [r12, #D2_WAKEW]
        add     r1, r1, #1                @ (WFI returns, for *MWCInfo)
        str     r1, [r12, #D2_WAKEW]
        ldr     r1, [r12, #D2_DBW]
        cmp     r1, r4
        bne     .Lidle_up
        ldr     r1, [r12, #D2_TICKS]
        cmp     r1, r3
        beq     .Lidle_w2
.Lidle_up:
        ldr     r2, [r12, #D2_CORE]
        add     r2, r2, #SC_WFIB
        mov     r1, #0
        strb    r1, [r10, r2]
        b       1b
        .else
        mrc     p15, 0, r2, c14, c1, 0
        cmp     r1, #0
        biceq   r3, r2, #4                @ CNTKCTL.EVNTEN
        orrne   r3, r2, #4
        cmp     r3, r2
        mcrne   p15, 0, r3, c14, c1, 0
        isb
        ldr     r1, [r12, #D2_WFES]
        add     r1, r1, #1
        str     r1, [r12, #D2_WFES]
        wfe
        b       1b
        .endif

@ Move to a newer worker block (r1): its image adopts this core.
rehome: ldr     r2, [r12, #D2_CORE]
        add     r3, r1, #WH_D2
        ldr     r3, [r3, r2, lsl #2]
        ldr     r4, [r1, #WH_IMG]
        ldr     r5, [r4, #IMG_ADOPT]
        add     r5, r4, r5
        bx      r5

@ (b121) A late abort. The processor reports an access that the memory system
@ refused some time after it (an asynchronous external abort). MWC's own code
@ runs with these masked, so one that comes while this core is idle or in MWC
@ waits; the next thread would take it in its first instructions and be
@ stopped for it. LATEABT looks (ISR.A) as a thread leaves the core (acct:
@ then it's most likely that thread's), as the core idles and before a thread
@ starts (then it's MWC's own, or came in between), and late_take takes it
@ here. r12 = D2, r1 = the record's offset in it; any mode but user's, IRQs
@ off. (In abort mode, from tfault: v_dabt nests, and lr_abt and spsr_abt
@ are saved by then.) Corrupts r1-r3.
late_take:
        push    {r0, r1, r4-r6, lr}
        mov     r1, #0
        str     r1, [r12, #D2_LAGOT]
        dsb
        cpsie   a                         @ v_dabt sees it came in here, puts
late_from:                                @ its FSR in D2_LAGOT and comes back
        isb                               @ with them masked again
        nop
        nop
late_to:
        cpsid   a
        ldr     r1, [r12, #D2_LAGOT]
        cmp     r1, #0
        beq     9f
        ldr     r3, [sp, #4]
        bl      late_note
9:      pop     {r0, r1, r4-r6, pc}

@ (b121) A late abort, FSR r1, counted at the record r3 (an offset in D2,
@ r12). Any mode. Corrupts r0-r6.
late_note:
        push    {lr}
        add     r3, r12, r3
        str     r1, [r3, #(D2_LAFSR - D2_LAN)]
        RDCNT   r1, r2
        str     r1, [r3, #(D2_LALO - D2_LAN)]
        str     r2, [r3, #(D2_LAHI - D2_LAN)]
        ldr     r1, [r3]
        add     r1, r1, #1
        str     r1, [r3]
        add     r0, r12, #D2_LAST
        add     r1, r3, #(D2_LAWHO - D2_LAN)
        bl      who_copy
        pop     {pc}

@ (b121) A late abort has stopped the running thread (r3 = TCB, r12 = D2).
@ It's most likely from an earlier access: the thread's own, or that of the
@ one before it. Corrupts r0-r2, r4-r6; keeps the rest.
late_thr:
        push    {r3, lr}
        ldr     r0, [r3, #T_FSR]
        str     r0, [r12, #D2_LTFSR]
        ldr     r0, [r3, #T_SLICES]
        str     r0, [r12, #D2_LTSL]
        RDCNT   r1, r2
        str     r1, [r12, #D2_LTLO]
        str     r2, [r12, #D2_LTHI]
        ldr     r0, [r12, #D2_LTN]
        add     r0, r0, #1
        str     r0, [r12, #D2_LTN]
        add     r0, r12, #D2_LAST
        add     r1, r12, #D2_LTWHO
        bl      who_copy
        add     r0, r12, #D2_PREV
        add     r1, r12, #D2_LTPREV
        bl      who_copy
        pop     {r3, pc}

@ (b121) Thread r0 is to run on this core (r12 = D2), and isn't the one that
@ ran last: note who it is. Corrupts r1-r6.
who_set:
        push    {r0, lr}
        add     r0, r12, #D2_LAST
        add     r1, r12, #D2_PREV
        bl      who_copy
        ldr     r0, [sp]
        ldr     r2, [r0, #T_TASK]
        cmp     r2, #0
        ldrne   r2, [r2, #TK_WIMP]
        str     r0, [r12, #D2_LAST]
        str     r2, [r12, #D2_LAST+4]
        add     r1, r0, #T_NAME
        ldmia   r1, {r3-r6}
        add     r1, r12, #D2_LAST+8
        stmia   r1, {r3-r6}
        pop     {r0, pc}

@ A WHO from r0 to r1. Corrupts r0-r6.
who_copy:
        ldmia   r0, {r0, r2-r6}
        stmia   r1, {r0, r2-r6}
        bx      lr

@ r0 = TCB (state 1). Install it and drop to user mode.
run:    LATEABT D2_LAN                           @ (b121) not for this thread to take
        ldr     r1, [r12, #D2_LAST]       @ another thread than the last one
        cmp     r1, r0                    @ here (or a new one at its address)?
        bne     1f
        ldr     r1, [r0, #T_SLICES]
        cmp     r1, #0
        bne     2f
1:      bl      who_set
2:      str     r0, [r12, #D2_CUR]
        .ifdef  PLAT_A9
        mov     r1, #0                    @ (A9) back to WFE when next idle
        str     r1, [r12, #D2_EMPTY]
        .endif
        mov     r1, #1
        str     r1, [r12, #D2_STATE]
        ldr     r1, [r12, #D2_RUNS]
        add     r1, r1, #1
        str     r1, [r12, #D2_RUNS]
        ldr     r1, [r12, #D2_CORE]
        ldr     r2, [r0, #T_LAST]
        cmp     r2, r1
        beq     2f
        cmn     r2, #1
        ldrne   r3, [r0, #T_MIGR]
        addne   r3, r3, #1
        strne   r3, [r0, #T_MIGR]
        str     r1, [r0, #T_LAST]
2:      mov     r3, #1
        ldr     r2, [r0, #T_CORES]
        orr     r2, r2, r3, lsl r1
        str     r2, [r0, #T_CORES]
        ldr     r2, [r0, #T_SLICES]
        add     r2, r2, #1
        str     r2, [r0, #T_SLICES]
        ldr     r1, [r0, #T_TTB]
        ldr     r2, [r12, #D2_CURTTB]
        ldr     r3, [r10, #SC_GEN]
        ldr     r5, [r12, #D2_GEN]
        cmp     r3, r5
        cmpeq   r1, r2
        beq     3f
        str     r3, [r12, #D2_GEN]
        mov     r4, r0
        bl      setttb
        mov     r0, r4
        str     r1, [r12, #D2_CURTTB]
3:      ldr     r1, [r12, #D2_TTBDROP]    @ (b124) asked to leave a table: this
        cmp     r1, #0                    @ thread's is another (else it stayed
        movne   r1, #0                    @ set, and every tick went the long way)
        strne   r1, [r12, #D2_TTBDROP]
        ldr     r1, [r0, #T_TP]
        mcr     p15, 0, r1, c13, c0, 3    @ TPIDRURO: the thread pointer
        ldr     r1, [r0, #T_TPRW]
        mcr     p15, 0, r1, c13, c0, 2    @ TPIDRURW: as the thread left it
        ldr     r1, [r12, #D2_SLICE]
        TMRVAL     r1    @ CNTP_TVAL = slice
        mov     r1, #1
        TMRCTL     r1    @ timer on
        isb
        RDCNT    r1, r2       @ when it started (for its time)
        str     r1, [r12, #D2_RUNSTLO]
        str     r2, [r12, #D2_RUNSTHI]
        ldr     r3, [r0, #T_PUSHT]        @ (b74) queued while a worker was
        tst     r3, #1                    @ idle: how long until it ran
        beq     .Lqw9
        bic     r3, r3, #1
        sub     r3, r1, r3
        mov     r4, #0
        str     r4, [r0, #T_PUSHT]
        ldr     r2, [r12, #D2_CORE]
        add     r2, r10, r2, lsl #4
        add     r2, r2, #SC_QW
        ldr     r4, [r2, #0]
        add     r4, r4, #1
        str     r4, [r2, #0]
        ldr     r4, [r2, #4]
        ldr     r5, [r2, #8]
        adds    r4, r4, r3
        adc     r5, r5, #0
        str     r4, [r2, #4]
        str     r5, [r2, #8]
        ldr     r4, [r2, #12]
        cmp     r3, r4
        strhi   r3, [r2, #12]
.Lqw9:
        add     r11, r0, #T_CTX
        add     r1, r11, #80
        vldmia  r1!, {d0-d15}
        vldmia  r1, {d16-d31}
        ldr     r1, [r11, #68]
        vmsr    fpscr, r1
        ldr     r1, [r11, #64]
        msr     spsr_cxsf, r1
        add     r1, r11, #52
        ldmia   r1, {r13, r14}^
        nop
        ldr     r1, [r11, #60]
        stmfd   sp!, {r1}                 @ pc
        ldr     r1, [r11, #48]
        stmfd   sp!, {r1}                 @ r12
        ldr     r1, [r11, #44]
        stmfd   sp!, {r1}                 @ r11
        ldmia   r11, {r0-r10}
        ldmfd   sp!, {r11, r12, pc}^

@ r1 = TTBR0 for application space (0 = the OS's own table). Corrupts r2.
setttb: cmp     r1, #0
        bne     1f
        ldr     r2, [r12, #D2_OSTTBR]     @ (b124) TTBR0 first: with N = 0 it
        mcr     p15, 0, r2, c2, c0, 0     @ covers everything, and the private
        isb                               @ table is only 2K
        mov     r2, #0
        mcr     p15, 0, r2, c2, c0, 2
        b       2f
1:      ldr     r2, [r12, #D2_OSTTBR]
        mcr     p15, 0, r2, c2, c0, 1     @ TTBR1 = the OS's table
        isb
        mov     r2, #3
        mcr     p15, 0, r2, c2, c0, 2     @ TTBCR.N = 3: TTBR0 covers 0-512 MB
        isb
        mcr     p15, 0, r1, c2, c0, 0
2:      isb
        mov     r2, #0
        mcr     p15, 0, r2, c8, c7, 0
        mcr     p15, 0, r2, c7, c5, 0
        mcr     p15, 0, r2, c7, c5, 6
        dsb
        isb
        bx      lr

@ The run queue, with hot-core preference: take the first thread that last
@ ran here, has never run, whose own core is busy, or that has been passed
@ over 4 times. Threads of a held task stay where they are. r12 = D2,
@ r10 = SC -> r0 = TCB (now running here) or 0. Keeps r4-r12.
pop:    push    {r4-r9, lr}
        ldr     r0, [r12, #D2_POPS]
        add     r0, r0, #1
        str     r0, [r12, #D2_POPS]
        bl      sc_lock
        ldr     r5, [r12, #D2_CORE]
        add     r1, r10, r5               @ (b118) this core chooses now
        mov     r0, #0
        strb    r0, [r1, #SC_PREB]
        ldr     r0, [r10, #SC_HOLD]
        cmp     r0, #0
        bne     9f
        ldr     r0, [r10, #SC_CAPMODE]    @ (b103) under the lock: no thread
        cmp     r0, #0                    @ starts while the clock may be
        beq     92f
        ldr     r0, [r10, #SC_CAPPED]     @ above the cap
        cmp     r0, #0
        beq     9f
92:
        ldr     r2, [r10, #SC_HEAD]
        ldr     r3, [r10, #SC_TAIL]
        ldr     r6, [r10, #SC_MASK]
        add     r4, r10, #SC_Q
        mov     lr, #0x80000000           @ (b117) the highest priority queued
        mov     r7, r2                    @ (of a task not held): only those
        ldr     r8, [r10, #SC_PRIOS]      @ (b118: none has one: any thread)
        cmp     r8, #0
        beq     74f
70:     cmp     r7, r3                    @ are taken, unless passed over 16
        beq     74f                       @ times, or none of them suits this
        ldr     r8, [r4, r7, lsl #2]      @ core (then any, as before)
        ldr     r9, [r8, #T_TASK]
        ldr     r9, [r9, #TK_HOLD]
        cmp     r9, #0
        bne     72f
        ldr     r9, [r8, #T_PRIO]
        cmp     r9, lr
        movgt   lr, r9
72:     add     r7, r7, #1
        and     r7, r7, r6
        b       70b
74:     mvn     r0, #0                    @ first thread that last ran here
        mvn     r1, #0                    @ first whose own core is busy
        mov     r7, r2
1:      cmp     r7, r3
        beq     4f
        ldr     r8, [r4, r7, lsl #2]
        ldr     r9, [r8, #T_TASK]
        ldr     r9, [r9, #TK_HOLD]
        cmp     r9, #0
        bne     5f                        @ its task is held
        ldr     r9, [r8, #T_PRIO]         @ (b117) below the highest: only if
        cmp     r9, lr                    @ passed over 16 times
        bge     73f
        ldr     r9, [r8, #T_SKIP]
        cmp     r9, #16
        blt     5f
        b       61f
73:     ldr     r9, [r8, #T_SKIP]         @ passed over 4 times: its turn
        cmp     r9, #4
        bge     61f
        ldr     r9, [r8, #T_LAST]
        cmp     r9, r5
        beq     51f
        cmn     r9, #1
        beq     51f                       @ never run: anywhere
        cmn     r1, #1
        bne     5f
        add     r9, r10, r9, lsl #2
        ldr     r9, [r9, #SC_BUSY]
        cmp     r9, #0
        bne     52f
        ldr     r9, [r8, #T_LAST]         @ (0.35) its own core stopped with a
        sub     r9, r9, #1                @ fault: then any core may take it
        add     r9, r10, r9, lsl #D2_SHIFT @ (D2 = SC + SC_SIZE + (core-1) * D2_SIZE)
        add     r9, r9, #SC_SIZE
        ldr     r9, [r9, #D2_FAULT]
        cmp     r9, #0
        beq     5f
52:     mov     r1, r7
        b       5f
51:     mov     r0, r7                    @ prefer this: warm caches
        b       4f
5:      add     r7, r7, #1
        and     r7, r7, r6
        b       1b
4:      cmn     r0, #1
        movne   r7, r0
        bne     62f
        cmn     r1, #1
        bne     75f
        cmp     lr, #0x80000000           @ (b117) nothing at the top priority
        movne   lr, #0x80000000           @ for this core: any priority then
        bne     74b
        b       9f                        @ nothing for this core
75:
        mov     r7, r1
62:     mov     r1, r2                    @ age the ones passed over
63:     cmp     r1, r7
        beq     61f
        ldr     r8, [r4, r1, lsl #2]
        ldr     r9, [r8, #T_SKIP]
        add     r9, r9, #1
        str     r9, [r8, #T_SKIP]
        add     r1, r1, #1
        and     r1, r1, r6
        b       63b
61:     ldr     r0, [r4, r7, lsl #2]
        mov     r9, #0
        str     r9, [r0, #T_SKIP]
2:      add     r8, r7, #1                @ close the gap
        and     r8, r8, r6
        cmp     r8, r3
        beq     3f
        ldr     r9, [r4, r8, lsl #2]
        str     r9, [r4, r7, lsl #2]
        mov     r7, r8
        b       2b
3:      str     r7, [r10, #SC_TAIL]
        cmp     r2, r7                    @ more left: the others look again
        ldrne   r9, [r10, #SC_REL]        @ (one whose own core is now busy is
        addne   r9, r9, #1                @ theirs to take)
        strne   r9, [r10, #SC_REL]
        mov     r9, #1
        str     r9, [r0, #T_STATE]
        add     r8, r10, r5, lsl #2
        str     r9, [r8, #SC_BUSY]
        str     r0, [r8, #SC_CUR]
        b       8f
9:      add     r8, r10, r5, lsl #2
        mov     r9, #0
        str     r9, [r8, #SC_BUSY]
        mov     r0, #0
8:      mov     r4, r0
        bl      sc_unlock
        cmp     r4, #0
        beq     1f
        ldr     r1, [r10, #SC_HEAD]
        ldr     r2, [r10, #SC_TAIL]
        cmp     r1, r2
        sevne
1:      mov     r0, r4
        pop     {r4-r9, pc}

@ ---- Shared scheduler routines (r10 = SC; core 0 calls them too)
sc_lock:
        push    {r4, r5}                  @ (0.45) the word says who holds it:
        mrc     p15, 0, r4, c0, c0, 5     @ core + 1 (MPIDR), so a stuck lock
        and     r4, r4, #3                @ names its holder (watchdog record)
        add     r4, r4, #1
        mov     r5, #0x10000
1:      ldrex   r2, [r10]
        cmp     r2, #0
        bne     3f
        strex   r3, r4, [r10]
        cmp     r3, #0
        bne     1b
        dmb     ish                       @ (b82: inner shareable)
        cmp     r4, #1                    @ (0.45) core 0: not waiting now
        moveq   r3, #0
        streq   r3, [r11, #MW_LKT0]
        pop     {r4, r5}
        bx      lr
3:      subs    r5, r5, #1                @ (0.45) a worker spinning here a
        bne     1b                        @ long time looks at the watchdog,
        mov     r5, #0x10000              @ so a lock held for ever (a core
        cmp     r4, #1                    @ stopped holding it) still draws
        beq     sc_lock0                  @ the record (core 0: sc_lock0)
        push    {r12, lr}
        mrc     p15, 0, r12, c13, c0, 4
        bl      wd_check
        pop     {r12, lr}
        b       1b

@ (0.45) Core 0 (r11 = MW, IRQs off) has waited for the lock a long time.
@ After 125 ms its holder is taken to be stuck (a worker stopped in MWC's
@ code holding it): what that core recorded is kept for *MWCInfo, and core
@ 0 takes the lock (its lists may be half changed, but the machine goes on
@ and can say why, instead of a lock with the clock stopped).
sc_lock0:
        push    {r0-r3}
        RDCNT    r0, r1
        ldr     r2, [r11, #MW_LKT0]
        cmp     r2, #0
        streq   r0, [r11, #MW_LKT0]
        beq     8f
        sub     r0, r0, r2
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1, lsr #3
        blo     8f
        ldr     r0, [r10]                 @ the holder
        str     r0, [r11, #MW_LKOWN]
        ldr     r1, [r11, #MW_LKN]
        add     r1, r1, #1
        str     r1, [r11, #MW_LKN]
        sub     r0, r0, #1                @ its core's record
        cmp     r0, #1
        blo     6f
        cmp     r0, #3
        bhi     6f
        ldr     r1, [r11, #MW_WB]
        add     r1, r1, #WH_D2
        ldr     r1, [r1, r0, lsl #2]
        ldr     r0, [r1, #D2_FAULT]
        str     r0, [r11, #MW_LKFLT]
        ldr     r0, [r1, #D2_F_LR]
        str     r0, [r11, #MW_LKLR]
        ldr     r0, [r1, #D2_DFAR]
        str     r0, [r11, #MW_LKFAR]
        ldr     r0, [r1, #D2_F_SPSR]
        str     r0, [r11, #MW_LKSPSR]
6:      mov     r0, #0
        str     r0, [r11, #MW_LKT0]
        mov     r0, #1                    @ taken: core 0 holds it
        str     r0, [r10]
        dmb
        pop     {r0-r3}
        pop     {r4, r5}
        bx      lr
8:      pop     {r0-r3}
        b       1b
sc_unlock:
        dmb     ish                       @ (b82) normal memory, these cores
        mov     r2, #0
        str     r2, [r10]
        dsb     ish
        bx      lr
@ (b118) r0 = TCB, woken or new, onto the queue (lock held). If more wait
@ there than cores are about to look (idle, or asked already) and a core runs
@ a thread of lower priority, that core's doorbell: it puts its thread back
@ on the queue and chooses again, now, instead of at the end of its slice
@ (up to 1 ms). Only once a priority has been set, and not for a thread
@ that's held. A core that stopped with a fault doesn't count.
@ Corrupts r2, r3.
sc_push:
        push    {r0, lr}
        bl      sc_pushq
        pop     {r0, lr}
        ldr     r2, [r10, #SC_PRIOS]
        cmp     r2, #0
        bxeq    lr
        ldr     r2, [r0, #T_STATE]        @ suspended: not queued
        cmp     r2, #0
        bxne    lr
        ldr     r2, [r0, #T_TASK]         @ held: no core may take it now
        ldr     r2, [r2, #TK_HOLD]
        ldr     r3, [r10, #SC_HOLD]
        orrs    r2, r2, r3
        bxne    lr
        push    {r0, r1, r4-r9, r12, lr}
        ldr     r4, [r0, #T_PRIO]         @ the lowest running, below this one
        mov     r5, #0
        mov     r6, #1
        ldr     r8, [r10, #SC_NWK]
        ldr     r9, [r10, #SC_TAIL]       @ r9 = how many wait
        ldr     r2, [r10, #SC_HEAD]
        sub     r9, r9, r2
        ldr     r2, [r10, #SC_MASK]
        and     r9, r9, r2
1:      cmp     r6, r8
        bhi     3f
        sub     r2, r6, #1                @ (D2 = SC + SC_SIZE + (core-1) * D2_SIZE)
        add     r2, r10, r2, lsl #D2_SHIFT
        add     r2, r2, #SC_SIZE
        ldr     r2, [r2, #D2_FAULT]
        cmp     r2, #0                    @ stopped for good
        bne     2f
        add     r7, r10, r6
        ldrb    r2, [r7, #SC_PREB]        @ asked already: it takes one
        cmp     r2, #0
        subne   r9, r9, #1
        bne     2f
        add     r2, r10, r6, lsl #2
        ldr     r3, [r2, #SC_BUSY]        @ idle: so does this one
        cmp     r3, #0
        subeq   r9, r9, #1
        beq     2f
        ldr     r2, [r2, #SC_CUR]
        cmp     r2, #0
        beq     2f
        ldr     r3, [r2, #T_PRIO]
        cmp     r3, r4
        movlt   r4, r3
        movlt   r5, r6
2:      add     r6, r6, #1
        b       1b
3:      cmp     r9, #0
        ble     9f
        cmp     r5, #0
        ldrne   r0, [r10, #SC_DBDEV]
        cmpne   r0, #0
        beq     9f
        add     r7, r10, r5
        mov     r1, #1
        strb    r1, [r7, #SC_PREB]
        ldr     r2, [r10, #SC_PREN]
        add     r2, r2, #1
        str     r2, [r10, #SC_PREN]
        dsb
        lsl     r1, r1, r5
        DBRING
9:      pop     {r0, r1, r4-r9, r12, pc}

@ r0 = TCB onto the back of the queue (lock held). Corrupts r2, r3.
sc_pushq:
        ldr     r2, [r0, #T_SUSP]         @ suspended (level 6): kept off the
        cmp     r2, #0                    @ queue until MWC_ThreadResume
        movne   r2, #8
        strne   r2, [r0, #T_STATE]
        bxne    lr
        RDCNT   r2, r3                    @ (b74) when queued, and whether a
        bic     r2, r2, #1                @ worker was idle then (for the
        ldr     r3, [r10, #SC_BUSY+4]     @ start-latency figures)
        cmp     r3, #0
        ldrne   r3, [r10, #SC_BUSY+8]
        cmpne   r3, #0
        ldrne   r3, [r10, #SC_BUSY+12]
        cmpne   r3, #0
        orreq   r2, r2, #1
        str     r2, [r0, #T_PUSHT]
        ldr     r2, [r10, #SC_TAIL]
        add     r3, r10, #SC_Q
        str     r0, [r3, r2, lsl #2]
        add     r2, r2, #1
        ldr     r3, [r10, #SC_MASK]
        and     r2, r2, r3
        str     r2, [r10, #SC_TAIL]
        ldr     r2, [r10, #SC_PUSHES]
        add     r2, r2, #1
        str     r2, [r10, #SC_PUSHES]
        dsb                               @ (0.33) idle workers may be asleep
        sev                               @ without the timer's events
        .ifdef  PLAT_A9                   @ (b65) and workers in WFI: their
        ldr     r2, [r10, #SC_WFIB]       @ doorbells, SGI 0 straight to the
        cmp     r2, #0                    @ GIC (GICD_SGIR), as the HAL's
        bxeq    lr                        @ doorbell device does
        push    {r0, r1, r12, lr}         @ (b76) one core: the thread's own
        ldr     r3, [r0, #T_LAST]         @ if it sleeps (the queue leaves a
        sub     r1, r3, #1                @ thread for its own idle core), else
        cmp     r1, #2                    @ the first that sleeps
        bhi     .Lpk_any
        add     r1, r10, r3
        ldrb    r1, [r1, #SC_WFIB]
        cmp     r1, #0
        bne     .Lpk_go
.Lpk_any:
        mov     r3, #1
.Lpk_l: add     r1, r10, r3
        ldrb    r1, [r1, #SC_WFIB]
        cmp     r1, #0
        bne     .Lpk_go
        add     r3, r3, #1
        cmp     r3, #3
        bls     .Lpk_l
        b       .Lpk_9
.Lpk_go:
        add     r1, r10, r3               @ rung: the next push picks another
        mov     r2, #0
        strb    r2, [r1, #SC_WFIB]
        mov     r2, #1
        lsl     r1, r2, r3
        ldr     r0, [r10, #SC_DBDEV]
        DBRING                            @ (b111: A9 straight to GICD_SGIR, with NSATT;
                                          @ b65's write lacked it, b75-b110 used the HAL)
.Lpk_9:
        pop     {r0, r1, r12, lr}
        .endif
        bx      lr
@ Wake up to r1 threads sleeping on address r0 (lock held) -> r0 woken.
@ (b124) r2 = the waker's task: below 512 MB every task has its own memory
@ at the same addresses, so only its threads (another copy of a program
@ sleeps at the same address: its thread was woken, and the right one slept
@ on). 0, or from 512 MB up: any task's. Corrupts r1-r6.
sc_wake:
        push    {r7-r9, r11, lr}
        mov     r6, #0
        mov     r7, r0
        mov     r11, r2
        cmp     r7, #0x20000000
        movhs   r11, #0
        cmp     r1, #4
        bhi     10f
@ (b118) A few: the highest priority first, and of those the one that has
@ waited longest (the list has the newest first, so the last one found).
@ Before, the newest was woken, whatever its priority.
        mov     r8, r1
1:      cmp     r6, r8
        bhs     3f
        mov     r9, #0                    @ the link word of the best so far
        mov     r3, #0x80000000
        add     r4, r10, #SC_WAITHEAD
2:      ldr     r5, [r4]
        cmp     r5, #0
        beq     22f
        ldr     r2, [r5, #T_WADDR]
        cmp     r2, r7
        bne     21f
        cmp     r11, #0                   @ (b124)
        ldrne   r2, [r5, #T_TASK]
        cmpne   r2, r11
        bne     21f
        ldr     r2, [r5, #T_PRIO]
        cmp     r2, r3
        movge   r3, r2
        movge   r9, r4
21:     add     r4, r5, #T_NEXT
        b       2b
22:     cmp     r9, #0
        beq     3f
        ldr     r5, [r9]
        ldr     r2, [r5, #T_NEXT]
        str     r2, [r9]
        mov     r2, #0
        str     r2, [r5, #T_STATE]
        mov     r0, r5
        bl      sc_push
        add     r6, r6, #1
        b       1b
@ Many (a broadcast): all in one pass; the queue sorts them out.
10:     add     r4, r10, #SC_WAITHEAD     @ r4 = the link word
11:     cmp     r6, r1
        bhs     3f
        ldr     r5, [r4]
        cmp     r5, #0
        beq     3f
        ldr     r2, [r5, #T_WADDR]
        cmp     r2, r7
        addne   r4, r5, #T_NEXT
        bne     11b
        cmp     r11, #0                   @ (b124)
        ldrne   r2, [r5, #T_TASK]
        cmpne   r2, r11
        addne   r4, r5, #T_NEXT
        bne     11b
        ldr     r2, [r5, #T_NEXT]
        str     r2, [r4]
        mov     r2, #0
        str     r2, [r5, #T_STATE]
        mov     r0, r5
        bl      sc_push
        add     r6, r6, #1
        b       11b
3:      ldr     r2, [r10, #SC_WAKES]
        add     r2, r2, r6
        str     r2, [r10, #SC_WAKES]
        mov     r0, r6
        pop     {r7-r9, r11, pc}
@ Thread r0 has ended with state r1 (3 finished, 4 killed, 5 faulted): count
@ it and wake anyone waiting on its state word (lock held). Corrupts r0-r6.
sc_reap:
        push    {lr}
        str     r1, [r0, #T_STATE]
        ldr     r2, [r10, #SC_LIVE]
        subs    r2, r2, #1
        str     r2, [r10, #SC_LIVE]
        streq   r2, [r10, #SC_PRIOS]      @ (b118) no thread left, no priorities
        cmp     r1, #3
        addeq   r3, r10, #SC_DONE
        cmp     r1, #4
        addeq   r3, r10, #SC_KILLS
        cmp     r1, #5
        addeq   r3, r10, #SC_FAULTS
        ldr     r2, [r3]
        add     r2, r2, #1
        str     r2, [r3]
        ldr     r2, [r0, #T_TASK]
        ldr     r3, [r2, #TK_THREADS]
        sub     r3, r3, #1
        str     r3, [r2, #TK_THREADS]
        add     r0, r0, #T_STATE
        mvn     r1, #0
        mov     r2, #0                    @ (b124: the RMA's: any task)
        bl      sc_wake
        pop     {pc}
@ Take TCB r0 off the run queue if it's there (lock held). r0 = 1 if it was.
@ Corrupts r1-r3.
sc_qremove:
        push    {r4-r6}
        ldr     r2, [r10, #SC_HEAD]
        ldr     r3, [r10, #SC_TAIL]
        ldr     r6, [r10, #SC_MASK]
        add     r4, r10, #SC_Q
1:      cmp     r2, r3
        beq     8f
        ldr     r5, [r4, r2, lsl #2]
        cmp     r5, r0
        beq     2f
        add     r2, r2, #1
        and     r2, r2, r6
        b       1b
2:      add     r5, r2, #1
        and     r5, r5, r6
        cmp     r5, r3
        beq     3f
        ldr     r1, [r4, r5, lsl #2]
        str     r1, [r4, r2, lsl #2]
        mov     r2, r5
        b       2b
3:      str     r2, [r10, #SC_TAIL]
        mov     r0, #1
        pop     {r4-r6}
        bx      lr
8:      mov     r0, #0
        pop     {r4-r6}
        bx      lr
@ Take TCB r0 off the futex wait list (lock held). Corrupts r2, r3.
sc_unlink_wait:
        add     r2, r10, #SC_WAITHEAD
1:      ldr     r3, [r2]
        cmp     r3, #0
        bxeq    lr
        cmp     r3, r0
        addne   r2, r3, #T_NEXT
        bne     1b
        ldr     r3, [r0, #T_NEXT]
        str     r3, [r2]
        bx      lr
@ Take TCB r0 off the list waiting for core 0 (lock held). Corrupts r1-r3.
sc_unlink_fwd:
        push    {r4}
        add     r2, r10, #SC_FWDHEAD
        mov     r4, #0
1:      ldr     r3, [r2]
        cmp     r3, #0
        beq     9f
        cmp     r3, r0
        movne   r4, r3
        addne   r2, r3, #T_NEXT
        bne     1b
        ldr     r3, [r0, #T_NEXT]
        str     r3, [r2]
        ldr     r1, [r10, #SC_FWDTAIL]
        cmp     r1, r0
        streq   r4, [r10, #SC_FWDTAIL]
9:      pop     {r4}
        bx      lr

@ Wake the futex waiters whose deadline has passed (lock held): they return
@ 4. Recomputes the earliest deadline. Keeps r4-r12.
sc_expire:
        push    {r4-r9, lr}
        ldr     r4, [r10, #SC_NDLLO]
        ldr     r5, [r10, #SC_NDLHI]
        orrs    r0, r4, r5
        beq     9f
        RDCNT    r6, r7       @ now
        subs    r0, r6, r4
        sbcs    r0, r7, r5
        blo     9f
        mov     r8, #0                    @ the next earliest
        mov     r9, #0
        add     r4, r10, #SC_WAITHEAD
1:      ldr     r5, [r4]
        cmp     r5, #0
        beq     8f
        ldr     r0, [r5, #T_DLLO]
        ldr     r1, [r5, #T_DLHI]
        orrs    r2, r0, r1
        beq     3f
        subs    r2, r6, r0
        sbcs    r2, r7, r1
        bhs     2f
        orrs    r2, r8, r9                @ still waiting: the earliest?
        beq     21f
        subs    r2, r0, r8
        sbcs    r2, r1, r9
        bhs     3f
21:     mov     r8, r0
        mov     r9, r1
3:      add     r4, r5, #T_NEXT
        b       1b
2:      ldr     r0, [r5, #T_NEXT]         @ passed: off the list, returns 4
        str     r0, [r4]
        mov     r0, #4
        str     r0, [r5, #T_CTX+0]
        mov     r0, #0
        str     r0, [r5, #T_DLLO]
        str     r0, [r5, #T_DLHI]
        str     r0, [r5, #T_STATE]
        mov     r0, r5
        bl      sc_push
        ldr     r0, [r10, #SC_TIMEOUTS]
        add     r0, r0, #1
        str     r0, [r10, #SC_TIMEOUTS]
        b       1b
8:      str     r8, [r10, #SC_NDLLO]
        str     r9, [r10, #SC_NDLHI]
        dsb                               @ (0.33)
        sev
9:      pop     {r4-r9, pc}

@ A thread that returns ends here.
wk_exit:
        svc     #(SWIBASE + 0x20000 + 2)  @ XMWC_ThreadExit (r0 = its result)

@ Unlock, mark this core free, wake the others, and look for work.
rel_idle:
        ldr     r1, [r12, #D2_CORE]
        add     r1, r10, r1, lsl #2
        mov     r0, #0
        str     r0, [r1, #SC_BUSY]
        bl      sc_unlock
        ldr     r1, [r10, #SC_HEAD]       @ wake the others only if there's work
        ldr     r2, [r10, #SC_TAIL]
        cmp     r1, r2
        sevne
        b       sched_idle

@ Save the thread from a frame on this mode's stack (r0-r12, pc) into CUR's
@ TCB, and drop the frame. Keeps r7, r12; corrupts r0-r6, r8-r11.
savectx:
        mov     r10, lr
        ldr     r3, [r12, #D2_CUR]
        add     r11, r3, #T_CTX
        ldmia   sp!, {r0-r6}
        stmia   r11!, {r0-r6}
        ldmia   sp!, {r0-r5}
        stmia   r11!, {r0-r5}
        ldmia   sp!, {r2}
        stmia   r11, {r13, r14}^
        nop
        ldr     r3, [r12, #D2_CUR]
        add     r11, r3, #T_CTX
        str     r2, [r11, #60]
        mrs     r0, spsr
        str     r0, [r11, #64]
        vmrs    r0, fpscr
        str     r0, [r11, #68]
        mrc     p15, 0, r0, c13, c0, 2    @ TPIDRURW
        str     r0, [r3, #T_TPRW]
        add     r0, r11, #80
        vstmia  r0!, {d0-d15}
        vstmia  r0, {d16-d31}
        bl      acct
        bx      r10

@ Add the time CUR has run since it started here to it and to this core's
@ busy time (r12 = D2). Corrupts r0-r3.
acct:   ldr     r3, [r12, #D2_CUR]
        cmp     r3, #0
        bxeq    lr
        push    {r3-r5, lr}
        LATEABT D2_LLN                    @ (b121) this thread's, most likely
        pop     {r3-r5, lr}
        push    {r4, r5}
        ldr     r4, [r12, #D2_RUNSTLO]
        ldr     r5, [r12, #D2_RUNSTHI]
        orrs    r2, r4, r5
        beq     9f
        RDCNT    r0, r1
        subs    r0, r0, r4
        sbc     r1, r1, r5
        ldr     r4, [r3, #T_TIMELO]
        ldr     r5, [r3, #T_TIMEHI]
        adds    r4, r4, r0
        adc     r5, r5, r1
        str     r4, [r3, #T_TIMELO]
        str     r5, [r3, #T_TIMEHI]
        ldr     r2, [r12, #D2_CORE]       @ and on this core
        sub     r2, r2, #1
        cmp     r2, #4
        bhs     1f
        add     r2, r3, r2, lsl #3
        ldr     r4, [r2, #T_CTIME]
        ldr     r5, [r2, #T_CTIME+4]
        adds    r4, r4, r0
        adc     r5, r5, r1
        str     r4, [r2, #T_CTIME]
        str     r5, [r2, #T_CTIME+4]
1:
        ldr     r4, [r12, #D2_BUSYLO]
        ldr     r5, [r12, #D2_BUSYHI]
        adds    r4, r4, r0
        adc     r5, r5, r1
        str     r4, [r12, #D2_BUSYLO]
        str     r5, [r12, #D2_BUSYHI]
        mov     r4, #0
        str     r4, [r12, #D2_RUNSTLO]
        str     r4, [r12, #D2_RUNSTHI]
9:      pop     {r4, r5}
        bx      lr

        .balign 32
wk_vtab:
        b       v_reset
        b       v_und
        b       v_svc
        b       v_pabt
        b       v_dabt
        b       v_resv
        b       v_irq
        b       v_fiq

@ SVC from a thread. MWC's ThreadExit, FutexWait, FutexWake and Yield are
@ done here; any other SWI goes to core 0 (the thread waits off the core).
v_svc:  cpsid   af                        @ (0.45) no SError or FIQ in MWC's code
        push    {r0-r12, lr}
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r10, [r12, #D2_SCHED]
        mrs     r9, spsr
        tst     r9, #0x20
        bne     svc_thumb
        ldr     r11, [lr, #-4]
        bic     r11, r11, #0xff000000
        bic     r11, r11, #0x20000
        cmp     r11, #0x71                @ OS_CallASWIR12: the SWI is in its r12
        ldreq   r11, [sp, #48]
        beq     1f
        cmp     r11, #0x6F                @ OS_CallASWI: the SWI is in its r10
        ldreq   r11, [sp, #40]
1:      bic     r11, r11, #0xff000000
        bic     r11, r11, #0x20000
        cmp     r11, #0x6E                @ (0.38) OS_SynchroniseCodeAreas: done
        beq     f_sync                    @ here, for this core's caches
        cmp     r11, #0x42                @ (b107) OS_ReadMonotonicTime: the
        bne     .Lnomono                  @ kernel's own word, read here
        ldr     r9, [r12, #D2_MONO]       @ (forwarded as before if the
        cmp     r9, #0                    @ kernel didn't give its address)
        bne     f_mono
.Lnomono:
        sub     r9, r11, #0x40000         @ (0.47) Wimp_Poll and Wimp_PollIdle
        cmp     r9, #0xC7                 @ from a worker: refused. Served in a
        cmpne   r9, #0xE1                 @ callback they'd switch tasks there
        beq     f_nopoll                  @ and stall the program
        cmp     r11, #0x11                @ (b119) OS_Exit, OS_ExitAndDie and
        cmpne   r11, #0x50                @ OS_LeaveOS: on core 0 they'd end
        cmpne   r11, #0x7C                @ whichever program it is running
        beq     f_noexit
        ldr     r9, [r12, #D2_SWIBASE]
        sub     r9, r11, r9
        cmp     r9, #64
        bhs     fwd
        mrs     r8, spsr                  @ (0.38) MWC's own SWIs done here
        bic     r3, r8, #0x10000000       @ return V clear unless an error
        msr     spsr_cxsf, r3             @ (a woken FutexWait included). (b124)
                                          @ r8 = the PSR as it was, for a SWI
                                          @ that's to be done again (r3 is in
                                          @ the frame)
        cmp     r9, #2
        beq     t_exit
        cmp     r9, #3
        beq     f_wait
        cmp     r9, #4
        beq     f_wake
        cmp     r9, #5
        beq     f_yield
        cmp     r9, #20
        beq     f_cache
        cmp     r9, #21
        beq     f_c0only
        cmp     r9, #25
        beq     f_curcore
        cmp     r9, #14                   @ (b61) MWC_ReadCounter
        beq     f_counter
        cmp     r9, #27
        beq     f_rctx
        b       fwd

@ (0.38) OS_SynchroniseCodeAreas from a worker thread (a JIT), done on this
@ core instead of core 0, whose caches aren't the ones that hold the new
@ code. V clear, registers kept.
@ (0.39) r0 bit 0 set, r1-r2 (inclusive), up to 1 MB: by address only
@ (DCCMVAU, ICIMVAU, BPIMVA, broadcast), so no core loses the rest of its
@ instruction cache or predictor. A bigger range, or one with a page USR
@ can't read: cleaned by address as far as it can be, then the whole
@ form's ICIALLUIS. r0 bit 0 clear: this core's L1 data cache cleaned by
@ set/way, then ICIALLUIS and BPIALLIS (every core). Counted for *MWCInfo.
@ (b124) By address it stops at a page boundary when an interrupt waits, as
@ MWC_CacheOp does: it used to run to the end with interrupts off, however
@ big the range, so this core answered no doorbell (MWC_CacheOp 4 gave up on
@ it after 5 ms). And the whole form also goes to core 0, which has every
@ core clean its L1 (serve_body): the code may have been written on another
@ core, by another thread or before this one moved, and set/way operations
@ reach only this core's.
f_sync: ldmia   sp, {r0-r2}
        mrs     r8, spsr
        ldr     r11, [r12, #D2_CUR]
        tst     r0, #1
        beq     1f
        add     r2, r2, #1                @ (cacheop's end is exclusive)
        sub     r3, r2, r1
        cmp     r3, #0x100000
        movls   r0, #3                    @ code sync by address
        movhi   r0, #1                    @ too big: clean by address (PoC),
        movls   r4, #4                    @ then the whole form's ICIALLUIS
        movhi   r4, #5                    @ r4 = the tag (T_COP)
        mov     r5, r1
        bl      cres_get
        mov     r3, #1                    @ stop for interrupts
        bl      cacheop
        cmp     r0, #1
        ldreq   r2, [sp, #8]
        addeq   r2, r2, #1
        beq     cres_stop
        mov     r3, #0
        str     r3, [r11, #T_COP]
        cmp     r0, #0
        bne     8f
        cmp     r4, #5
        beq     81f
        ldr     r0, [r10, #SC_SYNCR]
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCR]
        dsb     ish
        isb
        b       9f
81:     ldr     r0, [r10, #SC_SYNCX]
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCX]
        b       3f
8:      bl      stale_try                 @ a page not in this table yet: again
        ldr     r0, [r10, #SC_SYNCX]      @ (else the whole form)
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCX]
        b       21f
1:      ldr     r0, [r10, #SC_SYNCW]
        add     r0, r0, #1
        str     r0, [r10, #SC_SYNCW]
21:     bl      l1_clean                  @ this core's L1 (review: whatever the
        movw    r11, #0x6E                @ others say), then (b124) every
                                          @ core's, through core 0
        b       fwd
3:      dsb
        mov     r0, #0
        mcr     p15, 0, r0, c7, c1, 0     @ ICIALLUIS
        mcr     p15, 0, r0, c7, c1, 6     @ BPIALLIS
        dsb
        isb
9:      mrs     r9, spsr
        bic     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ MWC_CurrentCore on a worker (level 9): r0 this core (1-3), r1 the thread.
f_curcore:
        ldr     r0, [r12, #D2_CORE]
        ldr     r1, [r12, #D2_CUR]
        stmia   sp, {r0, r1}
        mrs     r9, spsr
        bic     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ (b107) OS_ReadMonotonicTime on a worker: the kernel's MetroGnome (r9 =
@ its address), which is all the kernel's own SWI returns. Core 0's timer
@ interrupt adds to it, so a worker never sees a later time than core 0.
f_mono: ldr     r0, [r9]
        str     r0, [sp]
        ldr     r0, [r12, #D2_MONON]
        add     r0, r0, #1
        str     r0, [r12, #D2_MONON]
        mrs     r9, spsr
        bic     r9, r9, #0x10000000       @ V clear
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ (b61) MWC_ReadCounter on a worker: r0, r1 the counter, r2 its rate.
f_counter:
        RDCNT   r0, r1
        ldr     r2, [r12, #D2_FREQ]
        stmia   sp, {r0-r2}
        ldmfd   sp!, {r0-r12, pc}^

@ MWC_Core0Wait from a worker thread: an error (it would hold core 0).
f_nopoll:                                 @ (0.47)
        adrl    r0, e_nopoll
        b       1f
f_c0only:
        adrl    r0, e_c0only
        b       1f
@ (b119) OS_Exit and its like from a worker thread: an error for the X form;
@ without the X the caller expects no return, so the thread ends (as the
@ Linux build has done since 1.18). lr is still the SVC's.
f_noexit:
        ldr     r9, [lr, #-4]
        bic     r8, r9, #0xff000000
        bic     r8, r8, #0x20000
        mov     r0, #0
        cmp     r8, #0x71                 @ through OS_CallASWIR12 or OS_CallASWI:
        ldreq   r0, [sp, #48]             @ either's X will do
        cmp     r8, #0x6F
        ldreq   r0, [sp, #40]
        orr     r9, r9, r0
        tst     r9, #0x20000
        moveq   r0, #0                    @ its result
        streq   r0, [sp]
        beq     t_exit
        adrl    r0, e_noexit
1:
        str     r0, [sp]
        mrs     r9, spsr
        orr     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

@ MWC_CacheOp on a worker: done here, without core 0. It stops at a page
@ boundary when an interrupt is waiting (the timer, or core 0 parking the
@ workers), and returns to the SWI instruction with r1 moved on, so the
@ interrupt is taken in USR mode as usual and the SWI then carries on.
f_cache:
        ldr     r11, [r12, #D2_CUR]
        ldmia   sp, {r0-r2}
        mov     r5, r1
        add     r4, r0, #1
        bl      cres_get                  @ stopped part way through this range?
        .ifdef  PLAT_A9
@ (b65) and the outer cache: before the L1 for an invalidate (so the L1
@ can't refill from stale L2 lines after), after it for a clean. (b118) In
@ pieces of up to 64 KB, each done in both caches before the next: the L2's
@ part of the whole range used to be done again after every interruption,
@ so a large range hardly got on. r4-r5 = this piece.
        cmp     r0, #3
        bhs     6f                        @ (sync, or a bad op: cacheop says)
        cmp     r2, r1
        bls     6f
        sub     r3, r2, r1
        cmp     r3, #0x10000000           @ over 256 MB: cacheop refuses it
        bhi     6f
4:      mov     r4, r1
        sub     r3, r2, r1
        cmp     r3, #0x10000
        movls   r5, r2
        addhi   r5, r1, #0x10000
        lsrhi   r5, r5, #12
        lslhi   r5, r5, #12
        cmp     r0, #2
        moveq   r2, r5
        bleq    a9_l2op                   @ (keeps every register)
        mov     r2, r5
        mov     r3, #1
        bl      cacheop
        cmp     r0, #1
        bhi     5f                        @ an error
        ldr     r3, [sp]
        cmp     r3, #2
        beq     41f
        push    {r0, r1}                  @ a clean: the L2 for what's done
        cmp     r0, #1
        moveq   r2, r1                    @ stopped: up to here
        movne   r2, r5
        mov     r1, r4
        mov     r0, r3
        bl      a9_l2op
        pop     {r0, r1}
41:     cmp     r0, #1
        beq     5f                        @ stopped at r1
        ldr     r2, [sp, #8]
        cmp     r5, r2
        bhs     5f                        @ all done (r0 = 0)
        mov     r1, r5
        mrc     p15, 0, r3, c12, c1, 0    @ ISR: an interrupt waiting?
        tst     r3, #0x80
        movne   r0, #1
        bne     5f
        ldr     r0, [sp]
        b       4b
6:
        .endif
        mov     r3, #1
        bl      cacheop
5:
        cmp     r0, #1
        ldreq   r4, [sp]                  @ (its tag again: r4 and r5 were a
        addeq   r4, r4, #1                @ piece of the range)
        ldreq   r5, [sp, #4]
        ldreq   r2, [sp, #8]
        beq     cres_stop
        mov     r3, #0
        str     r3, [r11, #T_COP]
        cmp     r0, #0
        beq     2f                        @ done (V is clear already)
        mov     r4, r0
        adrl    r3, e_cachemem            @ (b124) can't be read: or is this
        cmp     r0, r3                    @ table behind the slot? Asked once
        bleq    stale_try
        str     r4, [sp]                  @ an error: r0 and V set
        mrs     r9, spsr
        orr     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
2:      ldmfd   sp!, {r0-r12, pc}^

@ (b124) A cache operation (r4 = its tag, r5 = the range's start, r2 = its end,
@ exclusive) that this thread (r11) stopped part way, at this SWI? Then r1
@ moves on to where it stopped. Corrupts r3.
cres_get:
        ldr     r3, [r11, #T_COP]
        cmp     r3, r4
        ldreq   r3, [r11, #T_CSTA]
        cmpeq   r3, r5
        ldreq   r3, [r11, #T_CEND]
        cmpeq   r3, r2
        bxne    lr
        ldr     r3, [sp, #52]             @ the SWI's return address
        push    {r4}
        ldr     r4, [r11, #T_CPC]
        cmp     r3, r4
        pop     {r4}
        bxne    lr
        ldr     r3, [r11, #T_CRES]
        cmp     r3, r1
        bxls    lr
        cmp     r3, r2
        movlo   r1, r3
        bx      lr

@ (b124) Stopped at r1 for an interrupt: note where (r4, r5, r2 as cres_get),
@ and back to the SWI instruction with the thread's registers and flags as
@ they were (V too: v_svc cleared it, and a conditional SWI wasn't done
@ again). r8 = its PSR.
cres_stop:
        dsb                               @ (it may go on on another core)
        str     r4, [r11, #T_COP]
        str     r5, [r11, #T_CSTA]
        str     r2, [r11, #T_CEND]
        str     r1, [r11, #T_CRES]
        ldr     r2, [sp, #52]
        str     r2, [r11, #T_CPC]
        sub     r2, r2, #4                @ (the SWI again)
        str     r2, [sp, #52]
        msr     spsr_cxsf, r8
        ldmfd   sp!, {r0-r12, pc}^

@ (b124) A SWI done here (its frame at sp, r8 = the thread's PSR, the lock not
@ held) can't read address r1 in its slot. That may only mean the slot has
@ grown since the private table was made, as for tfchk: the first time at an
@ address, core 0 is asked for a new table and the SWI is done again. Comes
@ back, r1 and r4-r12 kept, if it isn't that.
stale_try:
        cmp     r1, #0x20000000
        bxhs    lr
        ldr     r3, [r12, #D2_CUR]
        ldr     r0, [r3, #T_RTRY]
        cmp     r0, r1                    @ asked already: an error, then. And
        moveq   r0, #0                    @ (review) forgotten, or tfchk would
        streq   r0, [r3, #T_RTRY]         @ take a fault there for a real one
        bxeq    lr                        @ after the slot has grown
        ldr     r0, [r3, #T_TASK]
        cmp     r0, #0
        bxeq    lr
        str     r1, [r3, #T_RTRY]
        mvn     r0, #0
        str     r0, [r3, #T_SWI]          @ -1: refresh only, then retry
        ldr     r0, [sp, #52]
        sub     r0, r0, #4                @ (the SWI again)
        str     r0, [sp, #52]
        msr     spsr_cxsf, r8
        mov     r0, #0
        TMRCTL  r0
        bl      savectx
        b       fwdq

@ Cache maintenance by address, to the point of coherency, on this core:
@ broadcast to every core (RISC OS maps memory Shareable on a multicore
@ chip, and every worker has SMPEN set). r0 = 0 clean and invalidate,
@ 1 clean, 2 invalidate; r1 start, r2 end (exclusive); r3 = 1 to stop at a
@ page boundary when an interrupt is waiting (a worker). Each page is
@ checked first (ATS1CUR, or ATS1CUW for 2): USR must be able to read it
@ (write it, for 2), so a bad range gives an error, not an abort. Partial
@ lines at the ends of an invalidate are cleaned too. -> r0 = 0 done, 1
@ stopped (r1 = where to go on), or an error. Corrupts r1-r3.
cacheop:
        push    {r4-r11, lr}
        mov     r8, r3
        cmp     r0, #3
        bhi     8f
        cmp     r2, r1
        bls     7f
        sub     r3, r2, r1
        cmp     r3, #0x10000000           @ 256 MB at most
        bhi     8f
        mrc     p15, 0, r3, c0, c0, 1     @ CTR: DminLine
        ubfx    r3, r3, #16, #4
        mov     r6, #4
        lsl     r6, r6, r3                @ r6 = bytes a line
        cmp     r0, #3                    @ (0.39) sync: the smaller of the
        bne     10f                       @ data and instruction lines
        mrc     p15, 0, r3, c0, c0, 1
        and     r3, r3, #15
        mov     r5, #4
        lsl     r5, r5, r3
        cmp     r5, r6
        movlo   r6, r5
10:     sub     r5, r6, #1
        mov     r4, r1
        mov     r9, #0                    @ (no page done yet)
        mrs     r7, cpsr
1:      cmp     r4, r2
        bhs     6f
        cmp     r8, #0
        cmpne   r9, #0
        beq     2f
        mrc     p15, 0, r11, c12, c1, 0   @ ISR: an IRQ waiting?
        tst     r11, #0x80
        beq     2f
        dsb                               @ (b124) what's done, before the L2's part
        mov     r1, r4
        mov     r0, #1
        b       9f
2:      cpsid   i                         @ (PAR is this core's: no IRQ between)
        cmp     r0, #2
        mcrne   p15, 0, r4, c7, c8, 2     @ ATS1CUR
        mcreq   p15, 0, r4, c7, c8, 3     @ ATS1CUW
        isb
        mrc     p15, 0, r11, c7, c4, 0    @ PAR
        msr     cpsr_c, r7
        tst     r11, #1
        bne     5f
        bic     r3, r4, #0xFF0
        bic     r3, r3, #0xF
        add     r3, r3, #0x1000           @ r3 = the end of this page,
        cmp     r3, r2
        movhi   r3, r2                    @ or of the range
        bic     r10, r4, r5               @ r10 = the first line
        dsb     ish                       @ (b99) 764369: stores before the
        cmp     r0, #3                    @ maintenance by address
        beq     22f
        cmp     r0, #1
        bhi     3f
        beq     21f
co_first:                                 @ (b124) an abort from here to co_last:
20:     mcr     p15, 0, r10, c7, c14, 1   @ DCCIMVAC       (co_bad)
        add     r10, r10, r6
        cmp     r10, r3
        blo     20b
        b       4f
21:     mcr     p15, 0, r10, c7, c10, 1   @ DCCMVAC
        add     r10, r10, r6
        cmp     r10, r3
        blo     21b
        b       4f
22:     mov     r11, r10                  @ (0.39) code: clean to the point
23:     mcr     p15, 0, r10, c7, c11, 1   @ of unification (DCCMVAU), then
        add     r10, r10, r6              @ invalidate the instruction cache
        cmp     r10, r3                   @ and branch predictor by address
        blo     23b                       @ (ICIMVAU, BPIMVA): all broadcast
        dsb     ish                       @ to every core, and nothing else
24:     mcr     p15, 0, r11, c7, c5, 1    @ in their caches is thrown away
        mcr     p15, 0, r11, c7, c5, 7
        add     r11, r11, r6
        cmp     r11, r3
        blo     24b
        b       4f
3:      tst     r4, r5                    @ invalidate: a partial first line
        mcrne   p15, 0, r10, c7, c14, 1   @ is cleaned and invalidated
        addne   r10, r10, r6
        bic     r11, r3, r5               @ r11 = the last line's start
        b       31f
30:     mcr     p15, 0, r10, c7, c6, 1    @ DCIMVAC
        add     r10, r10, r6
31:     cmp     r10, r11
        blo     30b
        tst     r3, r5                    @ a partial last line
        beq     4f
        cmp     r11, r10
        mcrhs   p15, 0, r11, c7, c14, 1
co_last:
4:      mov     r4, r3
        mov     r9, #1
        b       1b
co_bad: msr     cpsr_c, r7                @ (b124) from v_dabt: the page went
                                          @ after it was checked (core 0 gave up
                                          @ a dynamic area)
5:      adr     r0, e_cachemem
        mov     r1, r4                    @ (b124) where
        b       9f
6:      dsb
7:      mov     r0, #0
        b       9f
8:      adr     r0, e_cachebad
9:      pop     {r4-r11, pc}
e_cachebad:
        .word   ERRBASE + 20
        .asciz  "MWC: bad cache operation or range"
        .balign 4
e_cachemem:
        .word   ERRBASE + 21
        .asciz  "MWC: that memory can't be read (or written) by this program"
        .balign 4
e_c0only:
        .word   ERRBASE + 22
        .asciz  "MWC: this SWI is only for core 0"
        .balign 4
e_nopoll:                                 @ (0.47: in the worker image)
        .word   ERRBASE + 27
        .asciz  "MWC: Wimp_Poll can't be called from a worker thread (poll from a core-0 thread)"
        .balign 4
e_noexit:                                 @ (b119) the number of e_fromaux
        .word   ERRBASE + 17
        .asciz  "MWC: a thread can't end its own task"
        .balign 4
wd_zero:                                  @ (0.45) stands in for the IRQ stack
        .space  96                        @ when there's no MW_IRQTOP
wd_zero_top:
e_rctx:                                   @ (0.45: in the worker image, which
        .word   ERRBASE + 26              @ is copied: not by the header's)
        .asciz  "MWC: bad context block for ResumeContext"
        .balign 4

svc_thumb:
        mov     r0, #6
        mov     r1, #0
        ldr     r2, [sp, #52]
        sub     r2, r2, #2
        str     r2, [sp, #52]
        b       tfault

t_exit: mov     r0, #0
        TMRCTL     r0    @ timer off
        bl      acct
        ldr     r3, [r12, #D2_CUR]
        ldr     r0, [sp, #0]
        str     r0, [r3, #T_RESULT]
        bl      sc_lock
        ldr     r0, [r12, #D2_CUR]
        mov     r1, #3
        bl      sc_reap
        b       rel_idle

@ Futex wait: sleep if the word at r0 still holds r1 (checked under the lock,
@ so a wake can't be lost). Returns 0 when woken, 1 if the value differed,
@ 3 if the address isn't readable.
f_wait: bl      sc_lock
        ldr     r3, [r12, #D2_CUR]
        ldr     r2, [r3, #T_FLAGS]
        tst     r2, #1
        bne     killself
        ldr     r2, [sp, #0]
        ldr     r1, [sp, #4]
fw_ld:  ldrt    r0, [r2]                  @ as the thread (an abort comes back at fw_bad)
        cmp     r0, r1
        bne     8f
        ldr     r0, [sp, #8]              @ deadline (CNTVCT; 0 = none)
        ldr     r1, [sp, #12]
        str     r0, [r3, #T_DLLO]
        str     r1, [r3, #T_DLHI]
        orrs    r4, r0, r1
        beq     5f
        RDCNT    r4, r5       @ already passed?
        subs    r6, r4, r0
        sbcs    r6, r5, r1
        bhs     7f
        ldr     r4, [r10, #SC_NDLLO]      @ the earliest deadline
        ldr     r5, [r10, #SC_NDLHI]
        orrs    r6, r4, r5
        beq     4f
        subs    r6, r0, r4
        sbcs    r6, r1, r5
        bhs     5f
4:      str     r0, [r10, #SC_NDLLO]
        str     r1, [r10, #SC_NDLHI]
        dsb                               @ (0.33) idle workers asleep without
        sev                               @ the timer's events: look again
5:      str     r2, [r3, #T_WADDR]
        mov     r0, #2
        str     r0, [r3, #T_STATE]
        ldr     r0, [r10, #SC_WAITHEAD]
        str     r0, [r3, #T_NEXT]
        str     r3, [r10, #SC_WAITHEAD]
        ldr     r0, [r10, #SC_WAITS]
        add     r0, r0, #1
        str     r0, [r10, #SC_WAITS]
        mov     r0, #0
        str     r0, [sp, #0]              @ returns 0 when woken
        TMRCTL     r0    @ timer off
        bl      savectx
        ldr     r10, [r12, #D2_SCHED]
        b       rel_idle
8:      ldr     r0, [r10, #SC_FWNE]       @ (0.37) counted, for *MWCInfo
        add     r0, r0, #1
        str     r0, [r10, #SC_FWNE]
        bl      sc_unlock
        mov     r0, #1
        str     r0, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^
fw_bad: bl      sc_unlock
        ldr     r1, [sp]                  @ (b124) or not in this table yet
        bl      stale_try
        ldr     r0, [r10, #SC_FWBAD]      @ (0.37)
        add     r0, r0, #1
        str     r0, [r10, #SC_FWBAD]
        mov     r0, #3
        str     r0, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^
7:      ldr     r0, [r10, #SC_FWPAST]     @ (0.37)
        add     r0, r0, #1
        str     r0, [r10, #SC_FWPAST]
        bl      sc_unlock                 @ the deadline has passed
        mov     r0, #4
        str     r0, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^
killself:                                 @ lock held, frame on the SVC stack
        mov     r0, #0
        TMRCTL     r0
        bl      acct
        add     sp, sp, #56
        ldr     r0, [r12, #D2_CUR]
        mov     r1, #4
        bl      sc_reap
        b       rel_idle

f_wake: bl      sc_lock
        ldr     r0, [sp, #0]
        ldr     r1, [r12, #D2_CUR]        @ (b124) this thread's task's
        ldr     r2, [r1, #T_TASK]
        ldr     r1, [sp, #4]
        bl      sc_wake
        mov     r4, r0
        bl      sc_unlock
        cmp     r4, #0
        sevne
        dmb                               @ (the caller's store to the word first)
        ldr     r2, [r10, #SC_C0WADDR]    @ core 0 waiting on this word?
        ldr     r0, [sp, #0]
        cmp     r2, r0
        bne     1f
        mov     r2, #1
        str     r2, [r10, #SC_C0WOKE]
        dsb
        ldr     r0, [r10, #SC_NODB]       @ (b93)
        cmp     r0, #0
        bne     1f
        ldr     r0, [r12, #D2_DBELL]      @ ring core 0
        mov     r1, #1
        DBRING
1:      str     r4, [sp, #0]
        ldmfd   sp!, {r0-r12, pc}^

@ (0.45, level 14) MWC_ResumeContext on a worker: r0 = a fault block (as
@ MWC_SetFaultEntry describes; read as the thread). The thread goes on with
@ its r0-r15, CPSR (flags, GE, IT and T only; USR mode), FPSCR and D0-D31.
@ A block it can't read: V set, error.
f_rctx: ldr     r6, [sp]
        tst     r6, #3
        bne     fr_err
        sub     sp, sp, #FB_SIZE          @ read it here first
        mov     r4, sp
        mov     r7, #(FB_SIZE / 4)
1:
fr_ld:  ldrt    r5, [r6], #4
        str     r5, [r4], #4
        subs    r7, r7, #1
        bne     1b
        ldr     r0, [sp, #80]             @ CPSR: USR mode, no A/I/F/E/J
        movw    r1, #0xFC20
        movt    r1, #0xFE0F
        and     r0, r0, r1
        orr     r0, r0, #0x10
        tst     r0, #0x20                 @ ARM: no IT bits, pc word-aligned
        biceq   r0, r0, #0x06000000
        biceq   r0, r0, #0xFC00
        ldreq   r1, [sp, #76]
        biceq   r1, r1, #3
        streq   r1, [sp, #76]
        str     r0, [sp, #80]
        ldr     r0, [sp, #84]             @ FPSCR: no Len/Stride, no traps
        movw    r1, #0x009F
        movt    r1, #0xFFC0
        and     r0, r0, r1
        str     r0, [sp, #84]
        mov     r0, #0
        TMRCTL     r0    @ timer off
        bl      acct
        ldr     r3, [r12, #D2_CUR]
        mrc     p15, 0, r0, c13, c0, 2    @ TPIDRURW: as it is
        str     r0, [r3, #T_TPRW]
        add     r4, sp, #16               @ r0-r15, CPSR, FPSCR
        add     r6, r3, #T_CTX
        mov     r7, #18
2:      ldr     r5, [r4], #4
        str     r5, [r6], #4
        subs    r7, r7, #1
        bne     2b
        add     r4, sp, #88               @ D0-D31
        add     r6, r3, #T_CTX+80
        mov     r7, #64
3:      ldr     r5, [r4], #4
        str     r5, [r6], #4
        subs    r7, r7, #1
        bne     3b
        add     sp, sp, #(FB_SIZE + 56)   @ the copy and the SWI's frame
        clrex
        ldr     r10, [r12, #D2_SCHED]
        b       requeue
fr_bad: add     sp, sp, #FB_SIZE
        mov     r1, r6                    @ (b124) or not in this table yet
        bl      stale_try
fr_err: adrl    r0, e_rctx
        str     r0, [sp]
        mrs     r9, spsr
        orr     r9, r9, #0x10000000
        msr     spsr_cxsf, r9
        ldmfd   sp!, {r0-r12, pc}^

f_yield:
        mov     r0, #0
        TMRCTL     r0
        bl      savectx
        ldr     r10, [r12, #D2_SCHED]
requeue:                                  @ (saved) back on the queue, or reaped if killed
        bl      sc_lock
        bl      sc_expire
        ldr     r0, [r12, #D2_CUR]
        ldr     r1, [r0, #T_FLAGS]
        tst     r1, #1
        beq     1f
        mov     r1, #4
        bl      sc_reap
        b       rel_idle
1:      mov     r1, #0
        str     r1, [r0, #T_STATE]
        bl      sc_pushq                  @ (this core chooses next: no doorbell)
        b       rel_idle

@ Any other SWI: core 0 runs it (X form) in the task's turn.
fwd:    orr     r11, r11, #0x20000
        ldr     r3, [r12, #D2_CUR]
        str     r11, [r3, #T_SWI]
        mov     r0, #0
        TMRCTL     r0
        bl      savectx
fwdq:   RDCNT    r0, r1       @ (0.16) when it was sent
        ldr     r2, [r12, #D2_CUR]
        str     r0, [r2, #T_FWDT]
        ldr     r10, [r12, #D2_SCHED]     @ (0.15: a fault for a refresh joins here)
        bl      sc_lock
        ldr     r0, [r12, #D2_CUR]
        ldr     r1, [r0, #T_FLAGS]
        tst     r1, #1
        beq     1f
        mov     r1, #4
        bl      sc_reap
        b       rel_idle
1:      mov     r1, #6
        str     r1, [r0, #T_STATE]
        mov     r1, #0
        str     r1, [r0, #T_NEXT]
        ldr     r2, [r10, #SC_FWDTAIL]
        cmp     r2, #0
        streq   r0, [r10, #SC_FWDHEAD]
        strne   r0, [r2, #T_NEXT]
        str     r0, [r10, #SC_FWDTAIL]
        ldr     r1, [r10, #SC_FWDS]
        add     r1, r1, #1
        str     r1, [r10, #SC_FWDS]
        ldr     r1, [r12, #D2_FWDS]
        add     r1, r1, #1
        str     r1, [r12, #D2_FWDS]
        ldr     r1, [r12, #D2_CORE]
        add     r1, r10, r1, lsl #2
        mov     r0, #0
        str     r0, [r1, #SC_BUSY]
        ldr     r4, [r12, #D2_CUR]        @ (level 7) the task's poll word. (b124)
        ldr     r4, [r4, #T_TASK]         @ Its address under the lock: core 0
        cmp     r4, #0                    @ may have the thread from here on
        ldrne   r4, [r4, #TK_FWDW]
        bl      sc_unlock
        cmp     r4, #0
        movne   r1, #1
        strne   r1, [r4]
        dmb
        ldr     r0, [r10, #SC_NODB]       @ (b93) doorbell off: core 0's ticker
        cmp     r0, #0                    @ serves it
        bne     sched_idle
        ldr     r0, [r12, #D2_DBELL]      @ ring core 0
        mov     r1, #1
        DBRING
        b       sched_idle

@ The current thread's task's forward word (an RMA word, checked when it was
@ set), if any, made non-zero, for the task's Wimp_Poll poll word. Corrupts
@ r0-r2.
set_fwdw:
        ldr     r0, [r12, #D2_CUR]
        ldr     r0, [r0, #T_TASK]
        cmp     r0, #0
        ldrne   r2, [r0, #TK_FWDW]
        cmpne   r2, #0
        movne   r1, #1
        strne   r1, [r2]
        dmb
        bx      lr

@ (0.15) A translation fault in application space may only mean the task's
@ slot grew (on core 0, or by a SWI this thread forwarded) after its private
@ table was captured. The first time at an address, send the thread to core 0
@ as if for a SWI (T_SWI = -1): in the task's turn core 0 refreshes the table
@ if the slot changed, and the thread retries the instruction. A second fault
@ at the same address with no SWI in between is a real one. r0 kind, r1 FSR,
@ r2 FAR, frame on this mode's stack (as tfault).
tfchk:  and     r3, r1, #0x400
        and     r12, r1, #0xF
        orr     r3, r12, r3, lsr #6       @ FS[4:0]
        cmp     r3, #5                    @ translation fault: section
        cmpne   r3, #7                    @ or page
        bne     tfault
        cmp     r2, #0x20000000           @ application space (TTBR0) only
        bhs     tfault
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r3, [r12, #D2_CUR]
        ldr     r12, [r3, #T_RTRY]
        cmp     r12, r2
        beq     tfault                    @ the second time: a real fault
        ldr     r12, [r3, #T_TASK]
        cmp     r12, #0
        beq     tfault
        str     r2, [r3, #T_RTRY]
        mvn     r0, #0
        str     r0, [r3, #T_SWI]          @ -1: refresh only, then retry
        mrc     p15, 0, r12, c13, c0, 4
        mov     r0, #0
        TMRCTL     r0    @ timer off
        bl      savectx                   @ (pc = the faulting instruction)
        cps     #0x13
        ldr     sp, [r12, #D2_STK_SVC]
        b       fwdq

@ A thread fault: r0 kind, r1 FSR, r2 FAR; the frame (r0-r12, faulting pc)
@ is on this mode's stack. The thread stops; the core carries on.
tfault: mrc     p15, 0, r12, c13, c0, 4
        ldr     r3, [r12, #D2_CUR]
        str     r0, [r3, #T_FKIND]
        str     r1, [r3, #T_FSR]
        str     r2, [r3, #T_FAR]
        ldr     r0, [sp, #52]
        str     r0, [r3, #T_FPC]
        bl      savectx
        cps     #0x13
        ldr     sp, [r12, #D2_STK_SVC]
        ldr     r3, [r12, #D2_CUR]
        ldr     r0, [r3, #T_FKIND]        @ (b121) a late abort: noted apart
        cmp     r0, #4
        bne     1f
        ldr     r0, [r3, #T_FSR]
        movw    r1, #0x40F
        and     r0, r0, r1
        movw    r1, #0x406                @ asynchronous external abort, or
        cmp     r0, r1
        movwne  r1, #0x408                @ parity error
        cmpne   r0, r1
        bleq    late_thr
1:                                        @ (0.45) a fault entry: the thread
        ldr     r2, [r3, #T_TASK]         @ handles it itself
        cmp     r2, #0
        ldrne   r8, [r2, #TK_FENTRY]
        cmpne   r8, #0
        beq     fd_bad
        ldr     r0, [r3, #T_FKIND]
        cmp     r0, #6                    @ (not a SWI from Thumb)
        beq     fd_bad
        ldr     r0, [r3, #T_FLAGS]        @ (nor a thread being killed)
        tst     r0, #1
        bne     fd_bad
        ldr     r4, [r3, #T_CTX+52]       @ the thread's sp
        sub     r4, r4, #FB_SIZE
        bic     r4, r4, #7
        mov     r9, r4
        add     r6, r3, #T_FKIND          @ kind, FSR, FAR, pc
        mov     r7, #4
        bl      fd_copy
        add     r6, r3, #T_CTX            @ r0-r15, CPSR, FPSCR
        mov     r7, #18
        bl      fd_copy
        add     r6, r3, #T_CTX+80         @ D0-D31
        mov     r7, #64
        bl      fd_copy
        add     r1, r3, #T_CTX            @ written: the thread goes on at the
        str     r9, [r1, #0]              @ entry, r0 = the block,
        str     r3, [r1, #4]              @ r1 = its handle,
        str     r9, [r1, #52]             @ sp = the block,
        mov     r0, #0
        str     r0, [r1, #56]             @ lr = 0
        mov     r0, #0x10                 @ USR, ARM (Thumb if bit 0)
        tst     r8, #1
        orrne   r0, r0, #0x20
        bicne   r8, r8, #1
        str     r8, [r1, #60]
        str     r0, [r1, #64]
        ldr     r0, [r3, #T_FKIND]        @ (0.45) an abort: known real now:
        cmp     r0, #3                    @ a fault at it again goes straight
        ldrhs   r0, [r3, #T_FAR]          @ to the thread (no refresh round
        strhs   r0, [r3, #T_RTRY]         @ trip)
        mov     r0, #0
        TMRCTL     r0    @ timer off
        ldr     r0, [r12, #D2_FDELIV]
        add     r0, r0, #1
        str     r0, [r12, #D2_FDELIV]
        clrex
        ldr     r10, [r12, #D2_SCHED]
        b       requeue

@ Copy r7 words from r6 (RMA) to r4 in the thread's memory, as the thread
@ (an abort there comes back at fd_bad, which ends the thread as before).
@ Moves r4 and r6; corrupts r5, r7.
fd_copy:
1:      ldr     r5, [r6], #4
fd_st:  strt    r5, [r4], #4
        subs    r7, r7, #1
        bne     1b
        bx      lr

fd_bad: mov     r0, #0
        TMRCTL     r0
        ldr     r0, [r12, #D2_TFAULTS]
        add     r0, r0, #1
        str     r0, [r12, #D2_TFAULTS]
        ldr     r10, [r12, #D2_SCHED]
        bl      sc_lock
        ldr     r3, [r12, #D2_CUR]        @ log it (0.10): kept after the task
        ldr     r0, [r10, #SC_FLOGI]      @ and its TCB have gone
        add     r1, r0, #1
        cmp     r1, #3
        movhs   r1, #0
        str     r1, [r10, #SC_FLOGI]
        mov     r1, #40
        mul     r0, r0, r1
        add     r0, r0, r10
        add     r0, r0, #SC_FLOG
        str     r3, [r0, #0]
        ldr     r1, [r3, #T_TASK]
        cmp     r1, #0
        ldrne   r1, [r1, #TK_WIMP]
        str     r1, [r0, #4]
        ldr     r1, [r3, #T_FKIND]
        str     r1, [r0, #8]
        ldr     r1, [r3, #T_FSR]
        str     r1, [r0, #12]
        ldr     r1, [r3, #T_FAR]
        str     r1, [r0, #16]
        ldr     r1, [r3, #T_FPC]
        str     r1, [r0, #20]
        ldr     r1, [r3, #T_CTX+56]
        str     r1, [r0, #24]
        ldr     r1, [r3, #T_CTX+52]
        str     r1, [r0, #28]
        RDCNT    r1, r2
        str     r1, [r0, #32]
        str     r2, [r0, #36]
        add     r0, r10, #SC_FREGS        @ (b86) every register, as saved
        add     r1, r3, #T_CTX            @ at the fault (r0-r12, sp, lr, pc,
        mov     r2, #17                   @ cpsr)
.Lfr1:  ldr     r4, [r1], #4
        str     r4, [r0], #4
        subs    r2, r2, #1
        bne     .Lfr1
        str     r3, [r10, #SC_FREGT]
        ldr     r1, [r10, #SC_FLOGN]
        add     r1, r1, #1
        str     r1, [r10, #SC_FLOGN]
        ldr     r3, [r12, #D2_CUR]        @ (b121, from UnixLib) its state first,
        mov     r0, #5                    @ then the word: core 0, told of a fault,
        str     r0, [r3, #T_STATE]        @ could look before the state said so.
        dmb                               @ (Freeing it waits for the lock.)
        ldr     r2, [r3, #T_TASK]         @ Tell the task: its fault word gets
        ldr     r2, [r2, #TK_FAULTW]      @ this thread's handle (written as the
        cmp     r2, #0                    @ thread, through its own table)
ff_st:  strtne  r3, [r2]
ff_done:
        bl      set_fwdw
        ldr     r0, [r12, #D2_CUR]
        mov     r1, #5
        bl      sc_reap
        b       rel_idle

v_und:  cpsid   af                        @ (0.45, as v_svc)
        .ifdef  PLAT_A9
        @ (b69) A thread reading the generic timer's counter (MRRC p15, 1,
        @ Rt, Rt2, c14: CNTVCT, as UnixLib does) on a Cortex-A9, which has
        @ none: answered here with MWC's counter, and the thread goes on.
        push    {r0-r12, lr}
        mrs     r0, spsr                  @ USR, ARM or Thumb, not in an IT block
        and     r1, r0, #0x1F
        cmp     r1, #0x10
        bne     .Lwu_no
        movw    r1, #0xFC00
        movt    r1, #0x0600
        tst     r0, r1
        bne     .Lwu_no
        tst     r0, #0x20
        bne     .Lwu_t
        ldr     r2, [lr, #-4]             @ ARM: MRRC p15, 1, Rt, Rt2, c14
        movw    r3, #0x0FFF
        movt    r3, #0x0FF0
        and     r3, r2, r3
        movw    r1, #0x0F1E
        movt    r1, #0x0C50
        cmp     r3, r1
        bne     .Lwu_no
        lsr     r7, r2, #28               @ (b80) its condition: AL, or
        cmp     r7, #0xE                  @ tested against the caller's flags
        beq     .Lwuc_go                 @ (a conditional MRRC that fails
        cmp     r7, #0xF                  @ may still trap: then it does
        beq     .Lwu_no                  @ nothing). &F: not this instruction
        mov     r9, #0
        msr     cpsr_f, r0
        adr     r8, .Lwuc_tab
        add     pc, r8, r7, lsl #3
.Lwuc_tab:
        moveq   r9, #1
        b       .Lwuc_chk
        movne   r9, #1
        b       .Lwuc_chk
        movhs   r9, #1
        b       .Lwuc_chk
        movlo   r9, #1
        b       .Lwuc_chk
        movmi   r9, #1
        b       .Lwuc_chk
        movpl   r9, #1
        b       .Lwuc_chk
        movvs   r9, #1
        b       .Lwuc_chk
        movvc   r9, #1
        b       .Lwuc_chk
        movhi   r9, #1
        b       .Lwuc_chk
        movls   r9, #1
        b       .Lwuc_chk
        movge   r9, #1
        b       .Lwuc_chk
        movlt   r9, #1
        b       .Lwuc_chk
        movgt   r9, #1
        b       .Lwuc_chk
        movle   r9, #1
        b       .Lwuc_chk
.Lwuc_chk:
        cmp     r9, #0
        ldmfdeq sp!, {r0-r12, pc}^      @ condition failed: on to the next
.Lwuc_go:
        ubfx    r4, r2, #12, #4
        ubfx    r5, r2, #16, #4
        mov     r6, #0
        b       .Lwu_go
.Lwu_t:    ldrh    r2, [lr, #-2]             @ Thumb-2: EC5x xF1E
        ldrh    r3, [lr]
        bic     r1, r2, #0xF
        movw    r7, #0xEC50
        cmp     r1, r7
        bne     .Lwu_no
        movw    r1, #0x0FFF
        and     r1, r3, r1
        movw    r7, #0x0F1E
        cmp     r1, r7
        bne     .Lwu_no
        and     r5, r2, #0xF
        ubfx    r4, r3, #12, #4
        mov     r6, #2
.Lwu_go:   cmp     r4, #13                   @ r0-r12 only, two different ones
        bhs     .Lwu_no
        cmp     r5, #13
        bhs     .Lwu_no
        cmp     r4, r5
        beq     .Lwu_no
        bl      a9_rdcnt
        str     r0, [sp, r4, lsl #2]
        str     r1, [sp, r5, lsl #2]
        ldr     lr, [sp, #52]
        add     lr, lr, r6
        str     lr, [sp, #52]
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r0, [r12, #D2_CNTEMU]
        add     r0, r0, #1
        str     r0, [r12, #D2_CNTEMU]
        ldmfd   sp!, {r0-r12, pc}^
.Lwu_no:
        pop     {r0-r12, lr}
        .endif
        push    {r0-r3}
        mrs     r0, spsr
        and     r1, r0, #0x1f
        cmp     r1, #0x10
        bne     1f
        tst     r0, #0x20
        subne   lr, lr, #2
        subeq   lr, lr, #4
        pop     {r0-r3}
        push    {r0-r12, lr}
        mov     r0, #1
        mov     r1, #0
        ldr     r2, [sp, #52]
        b       tfault
1:      pop     {r0-r3}
        mov     r0, #2
        b       fault
v_pabt: cpsid   f                         @ (0.45)
        push    {r0-r3}
        mrs     r0, spsr
        and     r1, r0, #0x1f
        cmp     r1, #0x10
        bne     1f
        pop     {r0-r3}
        sub     lr, lr, #4
        push    {r0-r12, lr}
        mov     r0, #3
        mrc     p15, 0, r1, c5, c0, 1     @ IFSR
        mrc     p15, 0, r2, c6, c0, 2     @ IFAR
        b       tfchk
1:      pop     {r0-r3}
        mov     r0, #4
        b       fault
v_dabt: cpsid   f                         @ (0.45)
        push    {r0-r3}
        mrs     r0, spsr
        and     r1, r0, #0x1f
        cmp     r1, #0x10
        beq     6f
        sub     r2, lr, #8                @ (b121) one late_take let in?
        adrl    r3, late_from
        sub     r3, r2, r3
        cmp     r3, #(late_to - late_from)
        bhi     7f
        mrc     p15, 0, r1, c5, c0, 0     @ DFSR
        mrc     p15, 0, r3, c13, c0, 4
        str     r1, [r3, #D2_LAGOT]
        orr     r0, r0, #0x100            @ back there with them masked
        msr     spsr_cxsf, r0
        pop     {r0-r3}
        sub     lr, lr, #8
        movs    pc, lr
@ (b121, review) Another late abort in our own code? They're masked there,
@ but for the first instructions of v_svc and v_und, which the processor
@ enters with them as the thread had them. Note it (that thread's, most
@ likely) and go back with them masked, instead of stopping the core.
7:      mrc     p15, 0, r2, c5, c0, 0     @ DFSR
        movw    r3, #0x40F
        and     r3, r2, r3
        cmp     r3, #0x400
        blo     6f
        and     r3, r3, #0xF
        cmp     r3, #6                    @ external abort, or
        cmpne   r3, #8                    @ parity error
        bne     6f
        orr     r0, r0, #0x100
        msr     spsr_cxsf, r0
        pop     {r0-r3}
        sub     lr, lr, #8
        push    {r0-r6, r12, lr}
        mrc     p15, 0, r1, c5, c0, 0
        mrc     p15, 0, r12, c13, c0, 4
        mov     r3, #D2_LLN
        bl      late_note
        pop     {r0-r6, r12, lr}
        movs    pc, lr
6:      cmp     r1, #0x13
        bne     2f
        sub     r2, lr, #8                @ the futex word read?
        adrl    r3, fw_ld
        cmp     r2, r3
        bne     3f
        pop     {r0-r3}
        adrl    lr, fw_bad
        movs    pc, lr                    @ back to SVC mode at fw_bad
3:      adrl    r3, ff_st                @ the fault word write?
        cmp     r2, r3
        bne     4f
        pop     {r0-r3}
        adr     lr, ff_done
        movs    pc, lr
4:      adrl    r3, fd_st                 @ (0.45) a fault block written?
        cmp     r2, r3
        bne     5f
        pop     {r0-r3}
        adrl    lr, fd_bad
        movs    pc, lr
5:      adrl    r3, co_first              @ (b124) a cache operation by address?
        sub     r1, r2, r3
        cmp     r1, #(co_last - co_first)
        bhs     51f
        pop     {r0-r3}
        adrl    lr, co_bad
        movs    pc, lr
51:     adrl    r3, fr_ld                 @ (0.45) a context block read?
        cmp     r2, r3
        bne     1f
        pop     {r0-r3}
        adrl    lr, fr_bad
        movs    pc, lr
2:      cmp     r1, #0x10
        bne     1f
        pop     {r0-r3}
        sub     lr, lr, #8
        push    {r0-r12, lr}
        mov     r0, #4
        mrc     p15, 0, r1, c5, c0, 0     @ DFSR
        mrc     p15, 0, r2, c6, c0, 0     @ DFAR
        b       tfchk
1:      pop     {r0-r3}
        mov     r0, #5
        b       fault

@ IRQ (only taken in user mode): the timer preempts.
v_irq:  cpsid   f                         @ (0.45)
        sub     lr, lr, #4
        push    {r0-r12, lr}
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r9, [r12, #D2_HALSB]
        ldr     r3, [r12, #D2_IRQSRC]
        blx     r3
        mrc     p15, 0, r12, c13, c0, 4
        cmn     r0, #1
        beq     8f
        ldr     r1, [r12, #D2_TIMERDEV]
        cmp     r0, r1
        beq     tick
        ldr     r1, [r12, #D2_DBDEV]      @ (b65) the doorbell: new work.
        cmp     r1, #0                    @ EOI it; the idle loop sees
        ble     .Lnotdb                   @ D2_DBW move and looks again
        cmp     r0, r1                    @ (b109: the Pi's too)
        bne     .Lnotdb
        ldr     r1, [r12, #D2_DBW]
        add     r1, r1, #1
        str     r1, [r12, #D2_DBW]
        .ifndef PLAT_A9
        push    {r0, r1}                  @ (b109) the device's own clear
        ldr     r0, [r12, #D2_DBELL]      @ first, as core 0's hub_irq (the
        ldr     r2, [r0, #56]             @ BCM2836 kind is a mailbox, level:
        blx     r2                        @ this core's, HALDevice_ClearIRQ)
        mrc     p15, 0, r12, c13, c0, 4
        pop     {r0, r1}                  @ (8 bytes: the stack stays aligned)
        .endif
        ldr     r9, [r12, #D2_HALSB]
        ldr     r2, [r12, #D2_IRQCLR]
        blx     r2
        mrc     p15, 0, r12, c13, c0, 4
        .ifdef  PLAT_A9
        ldr     r1, [r12, #D2_SCHED]      @ (b72) the restart's doorbell?
        ldr     r1, [r1, #SC_RSTPARK]
        cmp     r1, #0
        bne     a9_resetpark
        .endif
        bl      l1_answer                 @ (b120) core 0 wants our L1 cleaned?
        ldr     r3, [r12, #D2_CUR]        @ (b109) a hold (pages moving, a
        cmp     r3, #0                    @ park, a table drop or a new table)
        beq     .Ldb9                     @ wants this thread off now: as its
        ldr     r10, [r12, #D2_SCHED]     @ tick would, without waiting for
        ldr     r0, [r10, #SC_HOLD]       @ it. Other doorbells (new work)
        ldr     r1, [r3, #T_TASK]         @ leave it running, as before
        ldr     r1, [r1, #TK_HOLD]
        orr     r0, r0, r1
        ldr     r1, [r12, #D2_TTBDROP]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_FLAGS]        @ (review) killed, suspended
        orr     r0, r0, r1
        ldr     r1, [r3, #T_SUSP]
        orr     r0, r0, r1
        ldr     r1, [r10, #SC_GEN]
        ldr     r2, [r12, #D2_GEN]
        eor     r1, r1, r2
        orr     r0, r0, r1
        ldr     r2, [r12, #D2_CORE]       @ (b118) a higher thread waits
        add     r2, r10, r2
        ldrb    r1, [r2, #SC_PREB]
        orrs    r0, r0, r1
        beq     .Ldb9
        mov     r1, #0
        TMRCTL  r1                        @ its slice timer off, as a tick's
        isb
        b       .Ltick_pre
.Ldb9:  pop     {r0-r12, lr}
        movs    pc, lr
.Lnotdb:
        str     r0, [r12, #D2_OTHERDEV]   @ not ours: just EOI it
        ldr     r1, [r12, #D2_OTHER]
        add     r1, r1, #1
        str     r1, [r12, #D2_OTHER]
        ldr     r9, [r12, #D2_HALSB]
        ldr     r2, [r12, #D2_IRQCLR]
        blx     r2
        pop     {r0-r12, lr}
        movs    pc, lr
8:      ldr     r1, [r12, #D2_SPUR]
        add     r1, r1, #1
        str     r1, [r12, #D2_SPUR]
        pop     {r0-r12, lr}
        movs    pc, lr
tick:   mov     r1, #0
        TMRCTL     r1    @ timer off (level-triggered)
        isb
        ldr     r9, [r12, #D2_HALSB]
        ldr     r2, [r12, #D2_IRQCLR]
        blx     r2                        @ EOI
        mrc     p15, 0, r12, c13, c0, 4
        ldr     r1, [r12, #D2_TICKS]
        add     r1, r1, #1
        str     r1, [r12, #D2_TICKS]
        bl      wd_check                  @ (0.25)
        .ifdef  PLAT_A9
        ldr     r3, [r12, #D2_SCHED]      @ (b72) restarting: stop here
        ldr     r3, [r3, #SC_RSTPARK]
        cmp     r3, #0
        bne     a9_resetpark
        .endif
        ldr     r3, [r12, #D2_CUR]
        cmp     r3, #0
        bne     1f
        .ifdef  PLAT_A9                   @ (b61) idle (the A9's 1 ms wake):
        sev                               @ the WFE wakes whenever this came
        .endif
        pop     {r0-r12, lr}
        movs    pc, lr
1:      ldr     r10, [r12, #D2_SCHED]     @ (0.47b) nothing else could run here
        ldr     r0, [r10, #SC_HEAD]       @ (empty queue, no hold, no deadline,
        ldr     r1, [r10, #SC_TAIL]       @ no reload, no table change, the
        cmp     r0, r1                    @ thread not killed, suspended or
        bne     2f                        @ held): let it run on, without the
        ldr     r0, [r10, #SC_HOLD]       @ save, the queue and the lock. A
        ldr     r1, [r10, #SC_NDLLO]      @ requeue let an idle core take it,
        ldr     r2, [r10, #SC_NDLHI]      @ moving it every tick, cold caches
        orrs    r4, r1, r2                @ and all (GearDox's JIT: 1.4x
        beq     .Ltk_nd                   @ slower than core 0). (b118) A
        RDCNT   r4, r5                    @ deadline only when it has passed:
        subs    r4, r4, r1                @ one pending, however far off, used
        sbcs    r5, r5, r2                @ to make every tick the long way
        orrhs   r0, r0, #1
.Ltk_nd:
        ldr     r1, [r10, #SC_MOVETO]
        orr     r0, r0, r1
        ldr     r1, [r12, #D2_TTBDROP]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_FLAGS]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_SUSP]
        orr     r0, r0, r1
        ldr     r1, [r3, #T_TASK]
        ldr     r1, [r1, #TK_HOLD]
        orr     r0, r0, r1
        ldr     r1, [r10, #SC_GEN]
        ldr     r2, [r12, #D2_GEN]
        eor     r1, r1, r2
        orrs    r0, r0, r1
        bne     2f
        bl      acct                      @ its time so far, then a new slice
        RDCNT    r1, r2
        str     r1, [r12, #D2_RUNSTLO]
        str     r2, [r12, #D2_RUNSTHI]
        ldr     r1, [r12, #D2_FASTT]
        add     r1, r1, #1
        str     r1, [r12, #D2_FASTT]
        ldr     r1, [r12, #D2_SLICE]
        TMRVAL     r1    @ CNTP_TVAL = slice
        mov     r1, #1
        TMRCTL     r1    @ timer on
        isb
        pop     {r0-r12, lr}
        movs    pc, lr
2:
.Ltick_pre:                               @ (b109) a hold's doorbell too
        bl      savectx                   @ from the IRQ stack
        cpsid   if, #0x13                 @ (0.45: FIQ too)
        ldr     sp, [r12, #D2_STK_SVC]
        ldr     r10, [r12, #D2_SCHED]
        b       requeue

v_reset: mov    r0, #1
        b       fault
v_resv: mov     r0, #6
        b       fault
v_fiq:  mov     r0, #8
@ An exception in our own code: record it and stop this core.
fault:  mrc     p15, 0, r12, c13, c0, 4
        str     lr, [r12, #D2_F_LR]
        mrs     r1, spsr
        str     r1, [r12, #D2_F_SPSR]
        mrc     p15, 0, r1, c5, c0, 0
        str     r1, [r12, #D2_DFSR]
        mrc     p15, 0, r1, c6, c0, 0
        str     r1, [r12, #D2_DFAR]
        mrc     p15, 0, r1, c5, c0, 1
        str     r1, [r12, #D2_IFSR]
        mrc     p15, 0, r1, c6, c0, 2
        str     r1, [r12, #D2_IFAR]
        dsb
        str     r0, [r12, #D2_FAULT]      @ (0.45: the scheduler lock is kept
        dsb                               @ if held: its lists may be half
                                          @ changed. The lock word names this
                                          @ core, and the other workers draw
                                          @ the watchdog record while they
                                          @ wait for it)
        sev
2:      wfe
        .ifdef  PLAT_A9                   @ (b118) a restart: this core too
        ldr     r0, [r12, #D2_SCHED]
        ldr     r0, [r0, #SC_RSTPARK]
        cmp     r0, #0
        bne     a9_resetpark
        .endif
        b       2b

@ (b120) A worker (r12 = D2): core 0 wants every L1 data cache cleaned
@ (MWC_CacheOp 4)? Do ours, say so, and wait until every core has: no line
@ may move to one that's done. From its doorbell's interrupt, or the idle
@ loop. IRQs are off. Corrupts r0-r6, r8, r9.
l1_answer:
        ldr     r9, [r12, #D2_SCHED]
        ldr     r8, [r9, #SC_L1REQ]
        cmp     r8, #0
        bxeq    lr
        push    {r7, lr}
        bl      l1_clean
        ldr     r0, [r12, #D2_CORE]
        add     r0, r9, r0, lsl #2
        str     r8, [r0, #SC_L1ACK]
        dsb
1:      ldr     r0, [r9, #SC_L1REQ]
        cmp     r0, r8
        beq     1b
        dmb
        pop     {r7, pc}

@ (b120) This core's L1 data cache cleaned and invalidated, by set and way.
@ IRQs are off. On a worker and on core 0. Corrupts r0-r6.
l1_clean:
        push    {r7}
        mrc     p15, 2, r7, c0, c0, 0     @ (b121, review) CSSELR, put back: this
        mov     r0, #0                    @ may interrupt whoever set it
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4                @ log2 of the line's bytes
        ubfx    r2, r0, #3, #10           @ ways - 1
        ubfx    r3, r0, #13, #15          @ sets - 1
        clz     r4, r2
        dsb
1:      mov     r5, r3
2:      lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c14, 2    @ DCCISW
        subs    r5, r5, #1
        bge     2b
        subs    r2, r2, #1
        bge     1b
        dsb
        mcr     p15, 2, r7, c0, c0, 0
        isb
        pop     {r7}
        bx      lr

@ (0.25) The watchdog, on a worker (r12 = D2). Keeps every register. With
@ D2_WDMW set: the generic timer's event stream wakes idle workers (about
@ every 1.2 ms), and if core 0's ticker (MW_SMPTK, every 2 cs) hasn't moved
@ for MW_WDLIM, one worker draws the record on the screen, once.
wd_check:
        push    {r0-r11, lr}
        ldr     r11, [r12, #D2_WDMW]
        cmp     r11, #0
        beq     9f
        ldr     r0, [r11, #MW_WDON]
        cmp     r0, #0
        beq     9f
        RDCNT    r3, r4
        ldr     r0, [r12, #D2_WDLC]       @ (0.26) the longest gap between looks
        str     r3, [r12, #D2_WDLC]
        cmp     r0, #0
        beq     2f
        sub     r0, r3, r0
        ldr     r1, [r11, #MW_WDGAP]
        cmp     r0, r1
        strhi   r0, [r11, #MW_WDGAP]
2:      ldr     r0, [r11, #MW_WDFORCE]
        cmp     r0, #0
        mvnne   r5, #0                    @ (a test: MW_WDSIL -1)
        bne     5f
        ldr     r1, [r11, #MW_SMPTK]
        ldr     r2, [r11, #MW_WDSEEN]
        cmp     r1, r2
        beq     1f
        str     r1, [r11, #MW_WDSEEN]
        str     r3, [r11, #MW_WDT0]
        b       9f
1:      ldr     r5, [r11, #MW_WDT0]
        dmb                               @ (0.26) read the counter after WDT0:
        isb                               @ (0.29) and really after: a counter
        RDCNT    r3, r4       @ read isn't ordered by DMB alone
        sub     r5, r3, r5
        cmp     r5, #0                    @ (0.29) behind another core's reading
        blt     9f                        @ (by a tick): not a stop
        ldr     r6, [r11, #MW_WDLIM]
        cmp     r5, r6
        blo     9f
        ldr     r0, [r11, #MW_WDFIRED]    @ (0.26) drawn already: again each
        cmp     r0, #2                    @ second while core 0 stays stopped
        bne     5f                        @ (a window may have covered it)
        ldr     r0, [r11, #MW_WDLAST]
        sub     r0, r3, r0
        ldr     r1, [r11, #MW_FREQ]
        cmp     r0, r1
        blo     9f
        mov     r7, #2
        b       6f
5:      mov     r7, #0
6:      add     r0, r11, #MW_WDFIRED
7:      ldrex   r1, [r0]
        cmp     r1, r7
        bne     8f
        mov     r1, #1
        strex   r2, r1, [r0]
        cmp     r2, #0
        bne     7b
        dmb
        str     r5, [r11, #MW_WDSIL]
        bl      wd_draw
        RDCNT    r3, r4
        str     r3, [r11, #MW_WDLAST]
        mov     r0, #2                    @ drawn
        dmb
        str     r0, [r11, #MW_WDFIRED]
        b       9f
8:      clrex
9:      pop     {r0-r11, pc}

@ (0.26) Two copies: at the top and near the bottom (a GPU plane over part
@ of the screen hides what's under it).
wd_draw:
        push    {r0, r1, lr}
        mov     r0, #8
        str     r0, [r11, #MW_WDY]
        bl      wd_draw1
        ldr     r0, [r11, #MW_WDH]
        sub     r0, r0, #13*24+96
        cmp     r0, #13*24+16
        strge   r0, [r11, #MW_WDY]
        blge    wd_draw1
        pop     {r0, r1, pc}

@ Draw the record (r11 = MW) at y MW_WDY. Lines of text built in MW_WDBUF.
wd_draw1:
        push    {r0-r10, lr}
        ldr     r0, [r11, #MW_WDBPP]
        cmp     r0, #5
        cmpne   r0, #4
        bne     99f
        mov     r10, #0                   @ the row
        @ line 0
        add     r8, r11, #0x800           @ MW_WDBUF
        add     r8, r8, #MW_WDBUF-0x800
        mov     r9, r8
        adrl    r0, wds_title
        bl      wd_put
        ldr     r0, [r11, #MW_WDDRAWS]    @ (0.30) the draw number: if it stops
        add     r0, r0, #1                @ going up, the workers stopped too
        str     r0, [r11, #MW_WDDRAWS]
        bl      wd_dec
        mov     r0, #' '
        strb    r0, [r9], #1
        ldr     r0, [r11, #MW_WDSIL]
        cmn     r0, #1
        adrleq  r0, wds_test
        beq     1f
        adrl    r0, wds_stop
        bl      wd_put
        ldr     r0, [r11, #MW_WDSIL]
        ldr     r1, [r11, #MW_FREQ]
        mov     r2, #1000
        DIVU    r1, r1, r2
        DIVU    r0, r0, r1
        bl      wd_dec
        adrl    r0, wds_ms
1:      bl      wd_put
        bl      wd_line
        @ line 1: core 0's pcs at its last 4 ticks, newest first
        mov     r9, r8
        adrl    r0, wds_pcs
        bl      wd_put
        ldr     r4, [r11, #MW_WDPCI]
        mov     r5, #4
2:      sub     r4, r4, #1
        and     r1, r4, #3
        add     r1, r11, r1, lsl #3
        add     r1, r1, #MW_WDPC-1024
        add     r1, r1, #1024
        ldr     r0, [r1]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r1, #4]
        and     r0, r0, #0xFF
        bl      wd_hex2
        mov     r0, #' '
        strb    r0, [r9], #1
        subs    r5, r5, #1
        bne     2b
        bl      wd_line
        @ line 2: what MWC was serving
        mov     r9, r8
        adrl    r0, wds_serv
        bl      wd_put
        ldr     r4, [r11, #MW_SERVING]
        mov     r0, r4
        bl      wd_hex
        cmp     r4, #0
        beq     3f
        adrl    r0, wds_swi
        bl      wd_put
        ldr     r0, [r4, #T_SWI]
        bl      wd_hex
        adrl    r0, wds_r1
        bl      wd_put
        ldr     r0, [r4, #T_CTX+4]
        bl      wd_hex
3:      adrl    r0, wds_inup
        bl      wd_put
        ldr     r0, [r11, #MW_INUPC]
        bl      wd_hex2
        adrl    r0, wds_cbp
        bl      wd_put
        ldr     r0, [r11, #MW_CBPEND]
        bl      wd_hex2
        adrl    r0, wds_def
        bl      wd_put
        ldr     r0, [r11, #MW_DEFER]
        bl      wd_hex2
        bl      wd_line
        @ line 3: the task and the scheduler lock
        mov     r9, r8
        adrl    r0, wds_hold
        bl      wd_put
        ldr     r0, [r11, #MW_HOLD]
        bl      wd_hex
        adrl    r0, wds_lock
        bl      wd_put
        ldr     r4, [r11, #MW_SC]
        ldr     r0, [r4, #SC_LOCK]
        bl      wd_hex
        adrl    r0, wds_fwd
        bl      wd_put
        ldr     r0, [r4, #SC_FWDHEAD]
        bl      wd_hex
        bl      wd_line
        @ lines 4 and 5: the last 8 served inside GPU waits, newest first
        ldr     r4, [r11, #MW_INLOGN]
        mov     r6, #2
4:      mov     r9, r8
        adrl    r0, wds_in
        bl      wd_put
        mov     r5, #4
41:     sub     r4, r4, #1
        and     r1, r4, #7
        add     r1, r11, r1, lsl #3
        add     r1, r1, #MW_INLOG-1024
        add     r1, r1, #1024
        ldr     r0, [r1]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r1, #4]
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
        subs    r5, r5, #1
        bne     41b
        bl      wd_line
        subs    r6, r6, #1
        bne     4b
        @ (0.26) line 6: each worker's thread, and how long since it looked
        mov     r9, r8
        adrl    r0, wds_wk
        bl      wd_put
        RDCNT    r6, r7
        ldr     r7, [r11, #MW_FREQ]
        mov     r0, #1000
        DIVU    r7, r7, r0                @ ticks a ms
        mov     r5, #1
5:      ldr     r0, [r11, #MW_NW]
        cmp     r5, r0
        bhi     6f
        ldr     r4, [r11, #MW_WB]
        add     r4, r4, #WH_D2
        ldr     r4, [r4, r5, lsl #2]
        mov     r0, #'C'
        strb    r0, [r9], #1
        add     r0, r5, #'0'
        strb    r0, [r9], #1
        mov     r0, #' '
        strb    r0, [r9], #1
        ldr     r0, [r4, #D2_CUR]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r4, #D2_WDLC]
        cmp     r0, #0                    @ (not looked yet)
        moveq   r0, #'-'
        strbeq  r0, [r9], #1
        beq     7f
        sub     r0, r6, r0
        DIVU    r0, r0, r7
        bl      wd_dec
7:
        mov     r0, #' '
        strb    r0, [r9], #1
        strb    r0, [r9], #1
        add     r5, r5, #1
        b       5b
6:      adrl    r0, wds_gap
        bl      wd_put
        ldr     r0, [r11, #MW_WDGAP]
        DIVU    r0, r0, r7
        bl      wd_dec
        adrl    r0, wds_ms
        bl      wd_put
        bl      wd_line
        @ (0.27) line 7: the IRQ stack's last frame now, the SVC stack's top
        mov     r9, r8
        adrl    r0, wds_irqf
        bl      wd_put
        ldr     r4, [r11, #MW_IRQTOP]
        cmp     r4, #0                    @ (0.45) none (OS_CallEvery failed)
        adrleq  r4, wd_zero_top
        ldr     r0, [r4, #-4]
        bl      wd_hex
        mov     r0, #'/'
        strb    r0, [r9], #1
        ldr     r0, [r4, #-12]
        and     r0, r0, #0xFF
        bl      wd_hex2
        adrl    r0, wds_svct
        bl      wd_put
        ldr     r0, [r11, #MW_SVCTOP]
        bl      wd_hex
        bl      wd_line
        @ lines 8 and 9: SWI calls still on the SVC stack, outermost first
        bl      wd_svcscan
        mov     r4, #0                    @ frame index
        mov     r6, #2
8:      mov     r9, r8
        adrl    r0, wds_swis
        bl      wd_put
        mov     r5, #5
81:     ldr     r0, [r11, #MW_WDFRN]
        cmp     r4, r0
        bhs     82f
        add     r1, r11, #0x800
        add     r1, r1, #MW_WDFR-0x800
        add     r1, r1, r4, lsl #3
        ldr     r0, [r1]
        bl      wd_hex
        mov     r0, #':'
        strb    r0, [r9], #1
        ldr     r0, [r1, #4]
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
        add     r4, r4, #1
        subs    r5, r5, #1
        bne     81b
82:     bl      wd_line
        subs    r6, r6, #1
        bne     8b
        @ (0.30) line 10: the GIC's active and pending interrupts 32-255
        @ (the words for 0-31 are each core's own; not shown)
        mov     r9, r8
        adrl    r0, wds_gic
        bl      wd_put
        ldr     r4, [r11, #MW_GICD]
        cmp     r4, #0
        beq     87f
        add     r5, r4, #0x300            @ GICD_ISACTIVERn
        bl      wd_gicw
        adrl    r0, wds_pend
        bl      wd_put
        add     r5, r4, #0x200            @ GICD_ISPENDRn
        bl      wd_gicw
87:     bl      wd_line
        @ lines 11 and 12: the top 20 words of the IRQ stack, newest frame at
        @ the top: lr and spsr of the interrupted code, and what IRQ handlers
        @ have pushed
        ldr     r4, [r11, #MW_IRQTOP]
        cmp     r4, #0                    @ (0.45) none: zeros
        adrleq  r4, wd_zero_top
        mov     r6, #2
88:     mov     r9, r8
        adrl    r0, wds_irqs
        bl      wd_put
        mov     r5, #10
89:     ldr     r0, [r4, #-4]!
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
        subs    r5, r5, #1
        bne     89b
        bl      wd_line
        subs    r6, r6, #1
        bne     88b
        dsb
99:     pop     {r0-r10, pc}

@ (0.30) Append "n:word " for each non-zero GIC word n (1-7) at r5.
wd_gicw:
        push    {r0-r2, lr}
        mov     r1, #1
1:      ldr     r2, [r5, r1, lsl #2]
        cmp     r2, #0
        beq     2f
        add     r0, r1, #'0'
        strb    r0, [r9], #1
        mov     r0, #':'
        strb    r0, [r9], #1
        mov     r0, r2
        bl      wd_hex
        mov     r0, #' '
        strb    r0, [r9], #1
2:      add     r1, r1, #1
        cmp     r1, #8
        blo     1b
        pop     {r0-r2, pc}

@ (0.27) Find SWI entry frames on core 0's SVC stack: the kernel pushes
@ {SWI number, return address, r10, r11, r12}. A frame counts when the word
@ before its return address can be read here and is that SWI instruction.
@ Up to 10, from the top (outermost) down, into MW_WDFR.
wd_svcscan:
        push    {r0-r8, lr}
        mov     r8, #0
        ldr     r4, [r11, #MW_SVCTOP]
        cmp     r4, #0
        beq     9f
        sub     r5, r4, #0x1000           @ the bottom: one page, or two if
        sub     r0, r4, #0x2000           @ the page below can be read
        bl      wd_canread
        subeq   r5, r4, #0x2000
        sub     r4, r4, #20               @ the highest place a frame can be
1:      cmp     r4, r5
        blo     9f
        cmp     r8, #10
        bhs     9f
        ldr     r6, [r4]                  @ the SWI number?
        bic     r0, r6, #0x20000
        cmp     r0, #0x100000
        bhs     5f
        ldr     r7, [r4, #4]              @ the return address?
        tst     r7, #3
        bne     5f
        cmp     r7, #0x8000
        blo     5f
        sub     r0, r7, #4
        bl      wd_canread
        bne     5f
        ldr     r0, [r7, #-4]
        and     r1, r0, #0x0F000000
        cmp     r1, #0x0F000000
        bne     5f
        eor     r0, r0, r6
        lsls    r0, r0, #8                @ the low 24 bits match?
        bne     5f
        add     r1, r11, #0x800
        add     r1, r1, #MW_WDFR-0x800
        add     r1, r1, r8, lsl #3
        stmia   r1, {r6, r7}
        add     r8, r8, #1
        sub     r4, r4, #20               @ (past this frame)
        b       1b
5:      sub     r4, r4, #4
        b       1b
9:      str     r8, [r11, #MW_WDFRN]
        pop     {r0-r8, pc}

@ Z set if the word at r0 can be read here (a privileged read, ATS1CPR).
wd_canread:
        push    {r1, lr}
        mrs     r1, cpsr
        cpsid   i
        mcr     p15, 0, r0, c7, c8, 0
        isb
        mrc     p15, 0, lr, c7, c4, 0     @ PAR: bit 0 set = it would fault
        msr     cpsr_c, r1
        tst     lr, #1
        pop     {r1, pc}

@ Append the NUL-terminated string r0 at r9.
wd_put: push    {r1, lr}
1:      ldrb    r1, [r0], #1
        cmp     r1, #0
        strneb  r1, [r9], #1
        bne     1b
        pop     {r1, pc}
@ Append r0 as 8 hex digits (wd_hex) or 2 (wd_hex2) at r9.
wd_hex: push    {r1-r3, lr}
        mov     r2, #28
        b       1f
wd_hex2:
        push    {r1-r3, lr}
        mov     r2, #4
1:      mov     r1, r0, lsr r2
        and     r1, r1, #15
        cmp     r1, #10
        addlo   r1, r1, #'0'
        addhs   r1, r1, #'A'-10
        strb    r1, [r9], #1
        subs    r2, r2, #4
        bpl     1b
        pop     {r1-r3, pc}
@ Append r0 in decimal at r9.
wd_dec: push    {r0-r4, lr}
        mov     r3, #0
        mov     r4, #10
1:      DIVU    r1, r0, r4
        mls     r2, r1, r4, r0
        add     r2, r2, #'0'
        push    {r2}
        add     r3, r3, #1
        movs    r0, r1
        bne     1b
2:      pop     {r2}
        strb    r2, [r9], #1
        subs    r3, r3, #1
        bne     2b
        pop     {r0-r4, pc}

@ Draw the text r8..r9 as row r10 (then r10 += 1), white on dark red, at
@ twice the font's size: 16 x 24 pixels a character, from (8, 8).
@ r11 = MW. Registers: r12 the row's first screen line, r7 line length,
@ r6 log2 bpp, r5 the character's x, r4 the text, r3 colours.
wd_line:
        push    {r0-r12, lr}
        mov     r0, #0
        strb    r0, [r9]
        ldr     r12, [r11, #MW_WDSCR]
        ldr     r7, [r11, #MW_WDLL]
        ldr     r6, [r11, #MW_WDBPP]
        mov     r0, #24
        mul     r0, r10, r0
        ldr     r1, [r11, #MW_WDY]
        add     r0, r0, r1                @ y of the row
        ldr     r1, [r11, #MW_WDH]
        add     r2, r0, #24
        cmp     r2, r1
        bhi     10f
        mla     r12, r0, r7, r12          @ the row's first line
        mov     r5, #8                    @ x in pixels
        mov     r4, r8
1:      ldrb    r0, [r4], #1
        cmp     r0, #0
        beq     9f
        ldr     r2, [r11, #MW_WDW]
        add     r1, r5, #16
        cmp     r1, r2
        bhi     9f
        bl      wd_glyph                  @ r0 -> the glyph's 12 rows
        mov     r1, #0                    @ screen line in the row, 0-23
2:      ldrb    r2, [r0, r1, lsr #1]      @ the glyph row's bits
        mla     r9, r1, r7, r12
        cmp     r6, #5
        addeq   r9, r9, r5, lsl #2
        addne   r9, r9, r5, lsl #1
        mov     lr, #0x80                 @ glyph column bit
3:      tst     r2, lr
        beq     4f
        cmp     r6, #5
        ldreq   r3, wd_white
        ldrne   r3, wd_white16
        b       5f
4:      cmp     r6, #5
        ldreq   r3, wd_red
        ldrne   r3, wd_red16
5:      streq   r3, [r9], #4              @ 32 bpp: 2 pixels
        streq   r3, [r9], #4
        strne   r3, [r9], #4              @ 16 bpp: 2 pixels in one word
        movs    lr, lr, lsr #1
        bne     3b
        add     r1, r1, #1
        cmp     r1, #24
        blo     2b
        add     r5, r5, #16
        b       1b
9:      mov     r1, #0                    @ clean what was drawn to memory, in
        cmp     r6, #5                    @ case the screen is cached here
        moveq   r3, r5, lsl #2
        movne   r3, r5, lsl #1
        moveq   r2, #8*4
        movne   r2, #8*2
11:     mla     r0, r1, r7, r12
        add     r4, r0, r3                @ the line's end
        add     r0, r0, r2
        bic     r0, r0, #63
12:     mcr     p15, 0, r0, c7, c10, 1    @ DCCMVAC
        add     r0, r0, #64
        cmp     r0, r4
        blo     12b
        add     r1, r1, #1
        cmp     r1, #24
        blo     11b
        dsb
10:     pop     {r0-r12, lr}
        add     r10, r10, #1
        mov     pc, lr

@ r0 = a character -> r0 = its glyph (unknown: space).
wd_glyph:
        push    {r1-r3, lr}
        cmp     r0, #'a'
        subhs   r0, r0, #0x20
        adrl    r1, wd_chars
        mov     r2, #0
1:      ldrb    r3, [r1, r2]
        cmp     r3, #0
        moveq   r2, #36                   @ (space)
        beq     2f
        cmp     r3, r0
        addne   r2, r2, #1
        bne     1b
2:      adrl    r0, wd_font
        mov     r1, #12
        mla     r0, r2, r1, r0
        pop     {r1-r3, pc}

wd_white:   .word 0x00FFFFFF
wd_red:     .word 0x00000080
wd_white16: .word 0x7FFF7FFF
wd_red16:   .word 0x00100010
wds_title:  .asciz "MWC WATCHDOG: "
wds_test:   .asciz "TEST (NOT A HANG)"
wds_stop:   .asciz "CORE 0 STOPPED: NO TICK FOR "
wds_ms:     .asciz " MS"
wds_pcs:    .asciz "CORE 0 PC/MODE, LAST TICKS: "
wds_serv:   .asciz "SERVING "
wds_swi:    .asciz " SWI "
wds_r1:     .asciz " R1 "
wds_inup:   .asciz "  IN GPU WAIT "
wds_cbp:    .asciz " CB "
wds_def:    .asciz " DEFER "
wds_hold:   .asciz "CORE 0 TASK "
wds_lock:   .asciz "  SCHED LOCK "
wds_fwd:    .asciz "  FWD QUEUE "
wds_in:     .asciz "INSIDE GPU WAITS: "
wds_wk:     .asciz "WORKERS THREAD/MS SINCE LOOK: "
wds_irqf:   .asciz "LAST IRQ FRAME NOW: "
wds_svct:   .asciz "  SVC STACK TOP "
wds_swis:   .asciz "SWIS ON SVC STACK (SWI:RET): "
wds_gic:    .asciz "GIC ACTIVE (WORD:BITS) "
wds_pend:   .asciz " PENDING "
wds_irqs:   .asciz "IRQ STACK: "
wds_gap:    .asciz "LONGEST GAP "
wd_chars:   .asciz "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ :/&.-(),"
            .balign 4
wd_font:   @ 8x12, one byte a row (bit 7 = left), for: 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ :/&.-(),
        .byte   0x00, 0x00, 0x38, 0x6C, 0x4C, 0x4C, 0x7C, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ '0'
        .byte   0x00, 0x00, 0x70, 0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x7C, 0x00, 0x00   @ '1'
        .byte   0x00, 0x00, 0x78, 0x0C, 0x0C, 0x08, 0x18, 0x30, 0x60, 0x7C, 0x00, 0x00   @ '2'
        .byte   0x00, 0x00, 0x78, 0x0C, 0x0C, 0x38, 0x0C, 0x0C, 0x0C, 0x78, 0x00, 0x00   @ '3'
        .byte   0x00, 0x00, 0x18, 0x18, 0x38, 0x68, 0x48, 0xFC, 0x08, 0x08, 0x00, 0x00   @ '4'
        .byte   0x00, 0x00, 0x78, 0x40, 0x40, 0x78, 0x0C, 0x0C, 0x0C, 0x78, 0x00, 0x00   @ '5'
        .byte   0x00, 0x00, 0x3C, 0x60, 0x40, 0x78, 0x6C, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ '6'
        .byte   0x00, 0x00, 0x7C, 0x0C, 0x18, 0x18, 0x18, 0x30, 0x30, 0x20, 0x00, 0x00   @ '7'
        .byte   0x00, 0x00, 0x38, 0x6C, 0x6C, 0x38, 0x6C, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ '8'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x4C, 0x7C, 0x0C, 0x08, 0x78, 0x00, 0x00   @ '9'
        .byte   0x00, 0x00, 0x30, 0x38, 0x38, 0x68, 0x6C, 0x7C, 0x4C, 0xC4, 0x00, 0x00   @ 'A'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x78, 0x4C, 0x44, 0x4C, 0x78, 0x00, 0x00   @ 'B'
        .byte   0x00, 0x00, 0x38, 0x64, 0x60, 0x60, 0x60, 0x60, 0x64, 0x38, 0x00, 0x00   @ 'C'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x4C, 0x4C, 0x4C, 0x4C, 0x78, 0x00, 0x00   @ 'D'
        .byte   0x00, 0x00, 0x7C, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x60, 0x7C, 0x00, 0x00   @ 'E'
        .byte   0x00, 0x00, 0x7C, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x60, 0x60, 0x00, 0x00   @ 'F'
        .byte   0x00, 0x00, 0x38, 0x64, 0x60, 0x40, 0x4C, 0x64, 0x64, 0x3C, 0x00, 0x00   @ 'G'
        .byte   0x00, 0x00, 0x4C, 0x4C, 0x4C, 0x7C, 0x4C, 0x4C, 0x4C, 0x4C, 0x00, 0x00   @ 'H'
        .byte   0x00, 0x00, 0x7C, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x7C, 0x00, 0x00   @ 'I'
        .byte   0x00, 0x00, 0x38, 0x08, 0x08, 0x08, 0x08, 0x08, 0x18, 0x78, 0x00, 0x00   @ 'J'
        .byte   0x00, 0x00, 0x4C, 0x58, 0x78, 0x70, 0x78, 0x58, 0x4C, 0x4C, 0x00, 0x00   @ 'K'
        .byte   0x00, 0x00, 0x60, 0x60, 0x60, 0x60, 0x60, 0x60, 0x60, 0x7C, 0x00, 0x00   @ 'L'
        .byte   0x00, 0x00, 0xEC, 0xEC, 0xFC, 0xFC, 0xF4, 0xC4, 0xC4, 0xC4, 0x00, 0x00   @ 'M'
        .byte   0x00, 0x00, 0x64, 0x64, 0x64, 0x74, 0x5C, 0x5C, 0x4C, 0x4C, 0x00, 0x00   @ 'N'
        .byte   0x00, 0x00, 0x38, 0x6C, 0x4C, 0xCC, 0xCC, 0x4C, 0x6C, 0x38, 0x00, 0x00   @ 'O'
        .byte   0x00, 0x00, 0x78, 0x6C, 0x6C, 0x6C, 0x78, 0x60, 0x60, 0x60, 0x00, 0x00   @ 'P'
        .byte   0x00, 0x00, 0x38, 0x6C, 0x4C, 0xCC, 0xCC, 0x4C, 0x6C, 0x38, 0x08, 0x00   @ 'Q'
        .byte   0x00, 0x00, 0x78, 0x4C, 0x4C, 0x4C, 0x78, 0x58, 0x4C, 0x44, 0x00, 0x00   @ 'R'
        .byte   0x00, 0x00, 0x38, 0x60, 0x60, 0x70, 0x3C, 0x0C, 0x4C, 0x78, 0x00, 0x00   @ 'S'
        .byte   0x00, 0x00, 0xFC, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x00, 0x00   @ 'T'
        .byte   0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0x4C, 0x6C, 0x78, 0x00, 0x00   @ 'U'
        .byte   0x00, 0x00, 0xC4, 0x4C, 0x4C, 0x6C, 0x68, 0x38, 0x38, 0x38, 0x00, 0x00   @ 'V'
        .byte   0x00, 0x00, 0xC6, 0xC6, 0xF4, 0xF4, 0xFC, 0x6C, 0x6C, 0x6C, 0x00, 0x00   @ 'W'
        .byte   0x00, 0x00, 0xCC, 0x6C, 0x38, 0x30, 0x38, 0x38, 0x6C, 0xCC, 0x00, 0x00   @ 'X'
        .byte   0x00, 0x00, 0xC4, 0x6C, 0x68, 0x38, 0x30, 0x30, 0x30, 0x30, 0x00, 0x00   @ 'Y'
        .byte   0x00, 0x00, 0x7C, 0x0C, 0x18, 0x18, 0x30, 0x60, 0x60, 0x7C, 0x00, 0x00   @ 'Z'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00   @ ' '
        .byte   0x00, 0x00, 0x00, 0x00, 0x30, 0x30, 0x00, 0x00, 0x30, 0x30, 0x00, 0x00   @ ':'
        .byte   0x00, 0x00, 0x04, 0x08, 0x08, 0x10, 0x10, 0x30, 0x20, 0x60, 0x40, 0x00   @ '/'
        .byte   0x00, 0x00, 0x38, 0x68, 0x60, 0x70, 0xF6, 0xDC, 0xCC, 0x7C, 0x00, 0x00   @ '&'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x30, 0x30, 0x00, 0x00   @ '.'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00   @ '-'
        .byte   0x00, 0x18, 0x10, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0x10, 0x18, 0x00   @ '('
        .byte   0x00, 0x20, 0x30, 0x10, 0x10, 0x18, 0x18, 0x10, 0x10, 0x30, 0x20, 0x00   @ ')'
        .byte   0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x30, 0x30, 0x30, 0x20   @ ','
        .balign 4
        .ifdef  PLAT_A9
@ (b61, A9) The platform layer's routines, called by the macros (RDCNT,
@ DIVU, TMRCTL, TMRVAL) from core 0 and the workers alike. They may
@ corrupt r0-r3 and r12 (the macros keep them), never lr's caller's flags.
a9_gtva: .word  0                         @ the global timer's logical address (CBAR+&200; set at init)
a9_epva: .word  0                         @ EPIT2's logical address
a9_cxblk: .word 0                         @ MW_CXSEQ: the counter's top word and the last bottom word
a9_gicdva: .word 0                        @ (b65) the GIC distributor (CBAR+&1000)
a9_l2va: .word  0                         @ (b65) the L2C-310 outer cache (CBAR+&2000)
a9_srcva: .word 0                         @ (b72) the i.MX6 System Reset Controller

@ (b72) A worker stops for good: RISC OS is restarting (Service_PreReset),
@ which on the ARMX6 doesn't reset this core. Its private timer off, its
@ L1 data cache off, cleaned and invalidated (so nothing of its is lost or
@ written later over the new system), out of coherency (b118), said so in
@ the SRC, then WFI for ever with everything masked. Core 0 then holds it in reset
@ through the SRC. r12 = D2.
a9_resetpark:
        cpsid   aif
        mov     r0, #0
        TMRCTL  r0
        ldr     r9, [r12, #D2_CORE]
        adr     r10, a9_srcva
        ldr     r10, [r10]
        cmp     r10, #0                   @ (its translation in the TLB while
        ldrne   r0, [r10, #0x24]          @ the caches are on)
        dsb
        mrc     p15, 0, r0, c1, c0, 0     @ (b118) out of coherency, as Linux
        bic     r0, r0, #4                @ takes a core off line: its data cache
        mcr     p15, 0, r0, c1, c0, 0     @ off first, so nothing more comes in
        isb                               @ (only registers from here)
        mov     r0, #0
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4
        ubfx    r2, r0, #3, #10
        ubfx    r3, r0, #13, #15
        clz     r4, r2
.Lrp_w: mov     r5, r3
.Lrp_s: lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c14, 2    @ DCCISW
        subs    r5, r5, #1
        bge     .Lrp_s
        subs    r2, r2, #1
        bge     .Lrp_w
        dsb
        mrc     p15, 0, r0, c1, c0, 1     @ then out of the SCU's sight
        bic     r0, r0, #0x41             @ (ACTLR.SMP and FW)
        mcr     p15, 0, r0, c1, c0, 1
        isb
        dsb
        cmp     r10, #0                   @ done: say so in the SRC (GPR4, 6, 8
        beq     .Lrp_f                    @ for cores 1-3)
        movw    r0, #0x5041               @ "APRK"
        movt    r0, #0x4B52
        add     r1, r10, r9, lsl #3
        str     r0, [r1, #0x24]
        dsb
.Lrp_f: wfi
        b       .Lrp_f

@ (b65) MWC_CacheOp's outer half: the L2C-310 (PL310), which the CP15
@ operations to the point of coherency don't reach on a Cortex-A9. r0 = 0
@ clean and invalidate, 1 clean, 2 invalidate; r1 start, r2 end
@ (exclusive). By physical address, a line at a time: each page is
@ translated as USR would see it (ATS1CUR, or ATS1CUW to invalidate), so
@ a page the caller couldn't read (write) is left alone. Partial lines at
@ the ends of an invalidate are cleaned too. Then a cache sync. Keeps
@ every register and the flags.
a9_l2op:
        push    {r0-r12, lr}
        mrs     r10, apsr
        adr     r9, a9_l2va
        ldr     r9, [r9]
        cmp     r9, #0
        beq     9f
        cmp     r0, #3                    @ (b92) op 3 (to the point of
        bhs     9f                        @ unification): no outer-cache work
        ldr     r3, [r9, #0x100]          @ control: enabled?
        tst     r3, #1
        beq     9f
        mov     r6, r1                    @ the range as asked (for partial lines)
        mov     r7, r2
        cmn     r7, #32                   @ (b127) past the last line but one: the
        mvncs   r7, #31                   @ line's address would wrap to 0 and never
                                          @ get there (no program's memory is there)
        bic     r4, r1, #31               @ r4 = this line
        cmp     r0, #1
        movweq  r8, #0x7B0                @ clean line by PA
        movwhi  r8, #0x770                @ invalidate line by PA
        movwlo  r8, #0x7F0                @ clean and invalidate line by PA
@ (b120) No line operation may be given to the L2C-310 while one by way is
@ running, and RISC OS's whole-cache clean on core 0 is one, which MWC
@ doesn't hear of. So: wait for it before each page, and look again after:
@ one that began meanwhile is still running (a page takes some 10 us, a
@ whole clean over 100), and then that page is done again.
1:      cmp     r4, r7
        bhs     8f
        bl      l2_waybusy
        bne     1b
        mrs     r12, cpsr                 @ (b92) IRQs off from the ATS to the
        cpsid   i                         @ PAR read: an interrupt handler's own
        bl      l2_waybusy                @ ATS would replace the PAR. (b120)
        msrne   cpsr_c, r12               @ And to the end of the page
        bne     1b
        mov     r11, r4                   @ r11 = this page's first line
        cmp     r0, #2
        mcreq   p15, 0, r4, c7, c8, 3     @ ATS1CUW
        mcrne   p15, 0, r4, c7, c8, 2     @ ATS1CUR
        isb
        mrc     p15, 0, r5, c7, c4, 0     @ PAR
        tst     r5, #1
        bne     6f                        @ not allowed: skip the page
        lsr     r5, r5, #12
        lsl     r5, r5, #12               @ the page's PA
2:      ubfx    r3, r4, #0, #12
        orr     r3, r5, r3                @ this line's PA
        mov     r1, r8
        cmp     r8, #0x770                @ an invalidate's partial line:
        bne     3f                        @ clean it too
        cmp     r4, r6
        movlo   r1, #0x7F0
        add     r2, r4, #32
        cmp     r2, r7
        movhi   r1, #0x7F0
3:      str     r3, [r9, r1]
        add     r4, r4, #32
        cmp     r4, r7
        bhs     4f
        tst     r4, #0xFF0
        tsteq   r4, #0x00F                @ (a new page?)
        bne     2b
4:      dsb
        bl      l2_waybusy                @ (b120) did one begin? This page
        movne   r4, r11                   @ again
        msr     cpsr_c, r12
        b       1b
6:      msr     cpsr_c, r12
        orr     r4, r4, #0xFF0
        orr     r4, r4, #0x00F
        adds    r4, r4, #1                @ the next page
        bne     1b                        @ (b127: the top page was the last)
8:      bl      l2_waybusy
        bne     8b
        mov     r3, #0
        str     r3, [r9, #0x730]          @ cache sync
7:      ldr     r3, [r9, #0x730]
        tst     r3, #1
        bne     7b
9:      msr     apsr_nzcvq, r10
        pop     {r0-r12, pc}

@ (b120) NE: the L2C-310 (r9) is doing an operation by way. Corrupts r2, r3.
l2_waybusy:
        ldr     r2, [r9, #0x7FC]          @ clean and invalidate by way
        ldr     r3, [r9, #0x7BC]          @ clean by way
        orr     r2, r2, r3
        ldr     r3, [r9, #0x77C]          @ invalidate by way
        orr     r2, r2, r3
        lsls    r2, r2, #16
        bx      lr

@ (b111) The doorbells (DBRING): r1 = a mask of cores -> SGI 0 to them,
@ straight to GICD_SGIR. The HAL puts every interrupt in group 1 (IRQ), and
@ RISC OS runs in the secure state here, so the write needs NSATT (bit 15):
@ the HAL's own DBell_Ring writes without it (group 0, FIQ) and then with
@ it. Corrupts r0, r1.
a9_ring:
        adr     r0, a9_gicdva
        ldr     r0, [r0]
        and     r1, r1, #0xFF             @ (review) the target list only: no filter bits
        lsl     r1, r1, #16
        orr     r1, r1, #0x8000
        dsb                               @ what we wrote is out before the ring
        str     r1, [r0, #0xF00]          @ GICD_SGIR
        bx      lr

@ -> r0, r1 the counter: EPIT2 counted up (it counts down from &FFFFFFFF),
@ its top word from the block a9_cntupd keeps (a seqlock: a9_cntupd on
@ core 0 every 2 cs; the bottom word wraps every 65 s at 66 MHz).
a9_rdcnt:
        mrs     r12, apsr
        push    {r4, r5}
        adr     r5, a9_cxblk              @ (b82) the block, once
        ldr     r5, [r5]
1:      ldr     r4, [r5, #0]              @ seq
        tst     r4, #1
        bne     1b
        dmb
        ldr     r1, [r5, #4]              @ top word
        ldr     r2, [r5, #8]              @ bottom word then
        adr     r0, a9_epva
        ldr     r0, [r0]
        ldr     r0, [r0, #16]             @ EPITCNR (+&10; +&0C is the compare register)
        mvn     r0, r0
        dmb
        ldr     r3, [r5, #0]
        cmp     r3, r4
        bne     1b
        cmp     r0, r2
        addlo   r1, r1, #1                @ it wrapped since
        pop     {r4, r5}
        msr     apsr_nzcvq, r12
        bx      lr

@ (core 0: init, and smp_tick every 2 cs, IRQs off) the counter's top word
@ kept up. Keeps every register and the flags.
a9_cntupd:
        push    {r0-r4, lr}
        mrs     r4, apsr
        adr     r3, a9_cxblk
        ldr     r3, [r3]
        ldr     r0, [r3, #0]
        add     r0, r0, #1                @ seq odd: being changed
        str     r0, [r3, #0]
        dmb
        adr     r1, a9_epva
        ldr     r1, [r1]
        ldr     r1, [r1, #16]             @ EPITCNR
        mvn     r1, r1
        ldr     r2, [r3, #8]
        cmp     r1, r2
        ldrlo   r2, [r3, #4]
        addlo   r2, r2, #1
        strlo   r2, [r3, #4]
        str     r1, [r3, #8]
        dmb
        add     r0, r0, #1                @ even: settled
        str     r0, [r3, #0]
        msr     apsr_nzcvq, r4
        pop     {r0-r4, pc}

@ r0 / r1 -> r0 (0 if r1 is 0), unsigned: shift and subtract.
a9_udiv:
        mrs     r12, apsr
        mov     r2, r0
        mov     r0, #0
        cmp     r1, #0
        beq     9f
        mov     r3, #1
1:      cmp     r1, #0x80000000           @ divisor up to just below the dividend
        cmplo   r1, r2
        lsllo   r1, r1, #1
        lsllo   r3, r3, #1
        blo     1b
2:      cmp     r2, r1
        subhs   r2, r2, r1
        orrhs   r0, r0, r3
        lsr     r1, r1, #1
        lsrs    r3, r3, #1
        bne     2b
9:      msr     apsr_nzcvq, r12
        bx      lr

@ This core's private timer (the global timer's address + &400; banked per
@ core): r0 = 1 on (IRQ on reaching 0), 0 off. The event flag is cleared
@ either way (the IRQ follows it, as the generic timer's ISTATUS).
a9_ptctl:
        adr     r3, a9_gtva
        ldr     r3, [r3]
        add     r3, r3, #0x400
        mov     r1, #0
        str     r1, [r3, #8]              @ control: off
        mov     r1, #1
        str     r1, [r3, #12]             @ the event flag cleared
        add     r1, r0, r0, lsl #2        @ 1 -> 5: enable, IRQ
        str     r1, [r3, #8]
        dsb
        bx      lr

@ r0 = ticks from now (the load register: the counter starts from it).
a9_ptval:
        adr     r3, a9_gtva
        ldr     r3, [r3]
        add     r3, r3, #0x400
        str     r0, [r3, #0]
        bx      lr
        .endif
        .balign 64
wk_end:

@ =========================================================================
@ Stage 1: copied into the bootstrap page (PCI RAM), entered at its
@ physical address with the MMU off, in Hyp or SVC mode.
        .balign 0x200
s1_start:
        adr     r12, s1data
        mov     r0, #1
        str     r0, [r12, #D1_PROG]
        mrs     r0, cpsr
        str     r0, [r12, #D1_CPSR]
        .ifndef PLAT_A9                   @ (an A9 has no Hyp mode)
        and     r0, r0, #0x1f
        cmp     r0, #0x1a                 @ Hyp?
        bne     1f
        mov     r0, #1
        str     r0, [r12, #D1_STEP]
        mrc     p15, 0, r0, c0, c0, 0     @ (b119) a Cortex-A7 (Pi 2) has no
        ubfx    r0, r0, #4, #12           @ CPUECTLR: its SMP bit is ACTLR's
        movw    r1, #0xC07
        cmp     r0, r1
        beq     5f
        mrrc    p15, 1, r0, r1, c15       @ CPUECTLR (Cortex-A72, A53)
        str     r0, [r12, #D1_ECTLR]
        str     r1, [r12, #D1_ECTLRH]
        mrc     p15, 0, r2, c1, c0, 1
        str     r2, [r12, #D1_ACTLR]
        mov     r2, #2
        str     r2, [r12, #D1_STEP]
        tst     r0, #0x40                 @ SMPEN
        bne     3f
        orr     r0, r0, #0x40
        mcrr    p15, 1, r0, r1, c15
        isb
        mov     r2, #3
        str     r2, [r12, #D1_STEP]
3:      mrrc    p15, 1, r0, r1, c15
        str     r0, [r12, #D1_ECTLR2]
        b       6f
5:      mrc     p15, 0, r0, c1, c0, 1     @ (b119) Cortex-A7: ACTLR.SMP
        str     r0, [r12, #D1_ACTLR]
        tst     r0, #0x40
        orreq   r0, r0, #0x40
        mcreq   p15, 0, r0, c1, c0, 1
        isb
6:      mov     r0, #0
        mcr     p15, 4, r0, c1, c1, 0     @ HCR = 0
        movw    r0, #0x33ff
        mcr     p15, 4, r0, c1, c1, 2     @ HCPTR: no CP10/11 traps
        mov     r0, #0
        mcr     p15, 4, r0, c1, c1, 3     @ HSTR = 0
        mov     r0, #3
        mcr     p15, 4, r0, c14, c1, 0    @ CNTHCTL: PL1 may use the counter and timer
        mov     r0, #0
        mov     r1, #0
        mcrr    p15, 4, r0, r1, c14       @ CNTVOFF = 0
        mrc     p15, 0, r0, c9, c12, 0    @ (0.39) HDCR: no PMU traps, every
        ubfx    r0, r0, #11, #5           @ counter (PMCR.N) to PL1 and PL0
        mcr     p15, 4, r0, c1, c1, 1
        isb
        movw    r0, #0x1d3                @ SVC, A I F masked
        msr     spsr_cxsf, r0
        adr     lr, 2f
        msr     elr_hyp, lr
        eret
        .endif
1:      cpsid   aif, #0x13
2:      adr     r12, s1data
        mov     r0, #2
        str     r0, [r12, #D1_PROG]
        .ifdef  PLAT_A9
        @ (b61) A Cortex-A9 comes out of reset with its L1 data cache holding
        @ junk: invalidate it by set/way before the caches go on. Then SMP
        @ (coherency, bit 6) and FW (maintenance broadcast, bit 0) in ACTLR,
        @ as core 0 has them.
        mov     r0, #0
        mcr     p15, 2, r0, c0, c0, 0     @ CSSELR: L1 data
        isb
        mrc     p15, 1, r0, c0, c0, 0     @ CCSIDR
        and     r1, r0, #7
        add     r1, r1, #4                @ log2(line bytes)
        ubfx    r2, r0, #3, #10           @ ways - 1
        ubfx    r3, r0, #13, #15          @ sets - 1
        clz     r4, r2                    @ the way's shift
3:      mov     r5, r3
4:      lsl     r6, r2, r4
        orr     r6, r6, r5, lsl r1
        mcr     p15, 0, r6, c7, c6, 2     @ DCISW
        subs    r5, r5, #1
        bge     4b
        subs    r2, r2, #1
        bge     3b
        dsb
        mrc     p15, 0, r0, c1, c0, 1     @ ACTLR
        str     r0, [r12, #D1_ACTLR]      @ (as it came: for *MWCInfo)
        orr     r0, r0, #0x41
        mcr     p15, 0, r0, c1, c0, 1
        isb
        mrc     p15, 0, r0, c15, c0, 1    @ (b95) the Cortex-A9 errata bits in
        str     r0, [r12, #D1_DIAGB]      @ the diagnostic register, as Linux
        ldr     r1, [r12, #D1_DIAGSET]    @ sets them on every core (the boot
        orr     r0, r0, r1                @ loader sets core 0's only)
        mcr     p15, 0, r0, c15, c0, 1
        isb
        mrc     p15, 0, r0, c15, c0, 1
        str     r0, [r12, #D1_DIAGA]
        .endif
        mrc     p15, 0, r0, c9, c12, 0    @ (0.39) PMU: the cycle counter
        orr     r0, r0, #1                @ running (PMCR.E), and user mode
        mcr     p15, 0, r0, c9, c12, 0    @ may read it (PMUSERENR.EN), so a
        mov     r0, #0x80000000           @ thread can time itself in cycles
        mcr     p15, 0, r0, c9, c12, 1    @ (PMCNTENSET.C)
        mov     r0, #1
        mcr     p15, 0, r0, c9, c14, 0
        mov     r0, #0
        mcr     p15, 0, r0, c8, c7, 0
        mcr     p15, 0, r0, c7, c5, 0
        mcr     p15, 0, r0, c7, c5, 6
        dsb
        isb
        ldr     r0, [r12, #D1_DACR]
        mcr     p15, 0, r0, c3, c0, 0
        mov     r0, #0
        mcr     p15, 0, r0, c2, c0, 2     @ TTBCR = 0
        ldr     r0, [r12, #D1_PRRR]
        mcr     p15, 0, r0, c10, c2, 0
        ldr     r0, [r12, #D1_NMRR]
        mcr     p15, 0, r0, c10, c2, 1
        mov     r0, #0
        mcr     p15, 0, r0, c13, c0, 1    @ CONTEXTIDR
        ldr     r0, [r12, #D1_VBAR]
        mcr     p15, 0, r0, c12, c0, 0
        ldr     r0, [r12, #D1_TTTBR]
        mcr     p15, 0, r0, c2, c0, 0
        isb
        mov     r0, #3
        str     r0, [r12, #D1_PROG]
        ldr     r0, [r12, #D1_SCTLR]
        mcr     p15, 0, r0, c1, c0, 0     @ MMU and caches on
        isb
        mov     r0, #4
        str     r0, [r12, #D1_PROG]
        ldr     r2, [r12, #D1_LOGDATA]
        ldr     r3, [r12, #D1_D2]
        ldr     r4, [r12, #D1_OSTTBR2]
        ldr     r1, [r12, #D1_STAGE2]
        bx      r1
        .if     (. - s1_start) > 0x200
        .error  "stage 1 is over &200 bytes: start_cores puts s1data at +&200"
        .endif
        .balign 0x200, 0
s1data:
s1_end:
