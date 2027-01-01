@ MWC, tables.s: core 0: the private page table each program with threads has.
@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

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
