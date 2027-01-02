@ MWC, defs.s: the SWI and error bases, SWI numbers, the layout of every block (workspace, scheduler, cores, threads, tasks), and the shared macros.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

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
        .ifdef  PLAT_TI
        .equ EX_TI_WUGEN,652              @ (Titanium) MPU_WUGEN, mapped
        .equ EX_TI_ACTIVE,656             @ ... 1 core 1 running, 2 stopping, 0 off
        .equ EX_TI_C1,   660              @ ... core 1's power registers, mapped
        .equ EX_A15N,    664              @ ... erratum 798181: times core 1 was asked,
        .equ EX_A15BAD,  668              @ ... didn't answer in 5 ms,
        .equ EX_A15MAX,  672              @ ... the longest wait (counter ticks)
        .equ EX_TI_MA0,  676              @ TI's erratum i878: MPU_MA's register as found
        .equ EX_TI_MA1,  680              @ ... and as we left it (both 0: not mapped)
        .equ EX_TI_DOOR, 684              @ core 0's doorbell: 0 works, else the step that failed
        .equ EX_TI_RATE, 688              @ the counter's rate as measured at load (Hz; 0: it wasn't)
        .equ EX_END,     692
        .else
        .equ EX_END,     652
        .endif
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
        .ifdef  PLAT_TI                   @ (SC_QW's core 2: a Titanium has one worker)
        .equ SC_A15REQ,  1472             @ erratum 798181: core 0 asks core 1 for DMB, CLREX
        .equ SC_A15ACK,  1476             @ ... the last one core 1 has done
        .equ SC_A15ACR,  1480             @ ... core 1's ACTLR then
        .equ SC_A15CNT,  1488             @ ... and its counter (low) then
        .equ SC_A15DEV,  1484             @ erratum 799270: a device register core 1 can read
        .endif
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

@ After core 0 drops translations on every core (TLBI*IS; dsb; isb):
@ Cortex-A15 erratum 798181, a15_tlb in titanium.inc. Nothing on the other
@ builds. Keeps every register and the flags.
        .macro A15TLB fn=a15_tlb
        .ifdef  PLAT_TI
        push    {lr}
        bl      \fn
        pop     {lr}
        .endif
        .endm

@ (b111) Ring the doorbells: r0 = the doorbell device, r1 = a mask of
@ cores. Corrupts r0-r3, r12 and lr, as the HAL's DBellRing. The A9 build
@ writes GICD_SGIR itself (a9_ring); the Pi calls the HAL.
        .macro DBRING
        .ifdef PLAT_TI
        bl      ti_ring
        .else
        .ifdef  PLAT_A9
        bl      a9_ring
        .else
        ldr     r2, [r0, #68]             @ HALDevice_DBellRing (cores mask)
        blx     r2
        .endif
        .endif
        .endm

        .text
