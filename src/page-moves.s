@ MWC, page-moves.s: core 0: pages RISC OS moves or takes while threads run.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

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
        A15TLB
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
        A15TLB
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
        A15TLB  a15_dummy         @ (no thread uses the alias)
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
        A15TLB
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
