# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# MWC developer-guide diagrams, in the style of RISC3D's art/diagram.py.
# Brought up to MWC 1.35 (30 Dec 2026).
# python3 art/diagram.py  ->  docs/images/mwc-*.png, jobs/MWCJobs/images/mwcjobs-how-it-works.png
import math, os
from PIL import Image, ImageDraw, ImageFont

S = 2
B = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
R = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
NAVY = (10, 18, 48); BLUE = (30, 110, 215); TEXT = (40, 48, 70); SOFT = (70, 80, 110)
LBLUE = (225, 238, 255); CYAN = (214, 246, 255); GREY = (242, 242, 245)
GREEN = (228, 246, 232); AMB = (255, 243, 222); PINK = (252, 232, 236)
DGREY = (150, 150, 160); RED = (200, 60, 70)
OUT = os.environ.get('MWC_ART_OUT') or os.path.join(os.path.dirname(__file__), '..', 'docs', 'images')


class Pic:
    def __init__(self, w, h, title):
        self.W, self.H = w * S, h * S
        self.im = Image.new('RGB', (self.W, self.H), 'white')
        self.d = ImageDraw.Draw(self.im)
        self.fb = ImageFont.truetype(B, 24 * S); self.fr = ImageFont.truetype(R, 18 * S)
        self.fs = ImageFont.truetype(R, 16 * S); self.ft = ImageFont.truetype(B, 34 * S)
        self.fl = ImageFont.truetype(B, 21 * S)
        self.center(title, 20, self.ft, NAVY)

    def center(self, t, y, f, col, x0=0, w=None):
        w = self.W if w is None else w * S
        self.d.text((x0 * S + (w - self.d.textlength(t, font=f)) / 2, y * S), t, font=f, fill=col)

    def box(self, x, y, w, h, title, lines, fill, edge=NAVY, tcol=NAVY):
        X, Y, Wd, Hd = [v * S for v in (x, y, w, h)]
        self.d.rounded_rectangle([X, Y, X + Wd, Y + Hd], radius=14 * S, fill=fill, outline=edge, width=3 * S)
        self.center(title, y + 10, self.fb, tcol, x, w)
        yy = y + 46
        for l in lines:
            self.center(l, yy, self.fr, TEXT, x, w); yy += 25

    def diamond(self, cx, cy, w, h, lines, fill=AMB):
        p = [(cx * S, (cy - h / 2) * S), ((cx + w / 2) * S, cy * S), (cx * S, (cy + h / 2) * S), ((cx - w / 2) * S, cy * S)]
        self.d.polygon(p, fill=fill, outline=NAVY, width=3 * S)
        yy = cy - len(lines) * 12.5
        for l in lines:
            self.center(l, yy, self.fr, NAVY, cx - w / 2, w); yy += 25

    def arrow(self, x0, y0, x1, y1, label=None, col=BLUE, lx=0, ly=0, width=5, lcol=SOFT, font=None):
        X0, Y0, X1, Y1 = [v * S for v in (x0, y0, x1, y1)]
        self.d.line([X0, Y0, X1, Y1], fill=col, width=width * S)
        a = math.atan2(Y1 - Y0, X1 - X0); L = 18 * S
        self.d.polygon([(X1, Y1), (X1 - L * math.cos(a - 0.45), Y1 - L * math.sin(a - 0.45)),
                        (X1 - L * math.cos(a + 0.45), Y1 - L * math.sin(a + 0.45))], fill=col)
        if label:
            self.d.text(((x0 + x1) / 2 * S + lx * S, (y0 + y1) / 2 * S + ly * S), label,
                        font=font or self.fs, fill=lcol)

    def line(self, pts, col=BLUE, width=5):
        self.d.line([(x * S, y * S) for x, y in pts], fill=col, width=width * S)

    def label(self, x, y, t, f=None, col=BLUE):
        self.d.text((x * S, y * S), t, font=f or self.fl, fill=col)

    def save(self, name):
        os.makedirs(OUT, exist_ok=True)
        self.im.resize((self.W // S, self.H // S), Image.LANCZOS).save(os.path.join(OUT, name))


# 1. How MWC works -------------------------------------------------------
p = Pic(1400, 1060, 'How MWC works (1.35)')
p.box(400, 75, 600, 105, 'A program', ['Reel, FFmpeg, Strada ... written with pthreads,',
                                        'as on Linux'], GREY)
p.box(400, 215, 600, 130, 'UnixLib 5.0.3.13 and later', ['pthread_create: on a worker if MWC is loaded',
                                                'and the program asked; else on core 0;',
                                                'the same binary either way'], LBLUE)
p.arrow(700, 180, 700, 213)
p.box(40, 75, 300, 105, 'A native program', ['DDE C, GCC or BBC BASIC,', 'without UnixLib'], GREY)
p.box(40, 215, 300, 130, 'MWCJobs', ['runs a function for each', 'item, on every worker;', 'without MWC, on core 0'], LBLUE)
p.arrow(190, 180, 190, 213)
p.arrow(340, 318, 440, 376)
p.box(1060, 215, 300, 130, 'No MWC?', ['every thread runs on', 'core 0, time-sliced by', 'UnixLib, as before'], GREY, edge=DGREY)
p.arrow(1000, 280, 1058, 280, col=DGREY)
p.box(400, 380, 600, 130, 'MWC module', ['starts cores 1-3 on the stock ROM (Pi 4 or i.MX6),',
                                          'or Linux threads on RISC OS on Linux; 1 ms slices;',
                                          "each thread sees its task's memory"], CYAN)
p.arrow(700, 345, 700, 378)
p.box(40, 380, 300, 130, 'LoadMWC', ['in !Boot.Resources.!Cores:', 'at start-up, loads the', 'build for this machine'], GREY)
p.arrow(340, 445, 398, 445)
p.line([(700, 510), (700, 545)]); p.line([(330, 545), (1070, 545)])
p.arrow(330, 545, 330, 598); p.arrow(1070, 545, 1070, 598)
p.label(345, 556, 'Core 0: RISC OS as always')
p.label(1085, 556, 'Cores 1, 2, 3')
p.box(60, 600, 540, 130, 'The desktop and every task', ['Wimp_Poll, redraws, filing systems, sound;',
                                                          "the program's own core-0 threads",
                                                          '(its Wimp task and pump)'], GREEN)
p.box(60, 765, 540, 130, "Worker threads' SWIs", ["run here in a callback: in the task's turn,",
                                                   'or any turn if no Wimp context is needed;',
                                                   "at most 40% of each 10 ms while core 0 is busy"], GREEN)
p.box(800, 600, 540, 130, 'Worker threads ("aux")', ['user mode: decoding, converting, JIT, ...',
                                                       'each with its own registers, VFP/NEON,',
                                                       'stack and thread pointer'], AMB)
p.box(990, 765, 370, 180, 'On the worker', ['futexes, Yield, ThreadExit,', 'CacheOp, CurrentCore,',
                                             'ReadCounter, ResumeContext,', 'OS_ReadMonotonicTime,', 'OS_SynchroniseCodeAreas (range)'], AMB)
p.arrow(800, 690, 604, 785, 'any other SWI', lx=-232, ly=1)
p.arrow(604, 860, 900, 734, 'the result: back on the queue', lx=-40, ly=22)
p.arrow(1175, 730, 1175, 763)
p.center('A program changes two calls (or none, with UnixLib$MWC=1); MWC and UnixLib do the rest.', 980, p.fr, SOFT)
p.center('Without MWC loaded, the same program runs exactly as it did before.', 1010, p.fr, SOFT)
p.save('mwc-how-it-works.png')

# 2. Where does a thread run? ---------------------------------------------
p = Pic(1400, 1000, 'Where does a new thread run?')
p.box(450, 75, 500, 90, 'pthread_create (...)', ['in a program linked with UnixLib 5.0.3.13+'], GREY)
p.diamond(700, 255, 420, 120, ['Is MWC loaded?', '(XMWC_Info works)'])
p.arrow(700, 165, 700, 193)
p.box(1020, 210, 330, 90, 'On core 0', ['UnixLib time-slices it, as before'], GREEN)
p.arrow(910, 255, 1018, 255, 'no', lx=-20, ly=-28, font=p.fl, lcol=RED)
p.diamond(700, 425, 460, 130, ["Does its attribute say", "pthread_attr_setmwc_np", "(&attr, 0)?"])
p.arrow(700, 315, 700, 358, 'yes', lx=14, ly=-12, font=p.fl, lcol=BLUE)
p.box(1020, 380, 330, 90, 'On core 0', ['kept home on purpose'], GREEN)
p.arrow(930, 425, 1018, 425, 'yes', lx=-20, ly=-28, font=p.fl, lcol=RED)
p.diamond(700, 625, 600, 190, ['Did the program ask?', 'pthread_attr_setmwc_np(&attr, 1),',
                                'pthread_mwc_default_np(1),', 'or UnixLib$MWC=1'])
p.arrow(700, 490, 700, 528, 'no', lx=14, ly=-12, font=p.fl, lcol=BLUE)
p.box(40, 580, 330, 90, 'On core 0', ['the default: nothing changes'], GREEN)
p.arrow(400, 625, 372, 625, 'no', lx=-14, ly=-28, font=p.fl, lcol=RED)
p.box(450, 760, 500, 110, 'On a worker core', ['MWC_ThreadCreate: its stack mapped first,',
                                                'a thread pointer, a name for !Cores'], AMB)
p.arrow(700, 720, 700, 758, 'yes', lx=14, ly=-12, font=p.fl, lcol=BLUE)
p.center('Keep home: threads that call the Wimp, or make SWIs nonstop (network, sockets, file reading).',
         905, p.fr, SOFT)
p.center('Send out: threads that compute (decoders, converters, compression, JIT, physics, image filters).',
         935, p.fr, SOFT)
p.save('mwc-where-threads-run.png')

# 3. A SWI from a worker thread -------------------------------------------
p = Pic(1400, 900, 'A SWI from a worker thread')
p.label(150, 80, 'Worker core', p.fb, NAVY); p.label(890, 80, 'Core 0', p.fb, NAVY)
p.line([(700, 70), (700, 740)], col=DGREY, width=2)
steps_w = [(120, 'The thread calls a SWI', ['(say OS_File, or malloc growing the', 'heap with OS_ChangeDynamicArea)']),
           (270, 'MWC takes it off the core', ['state 6: "waiting for core 0";', 'the core runs another thread meanwhile']),
           (620, 'Back on the run queue', ['with the SWI\'s results in its registers;', 'it carries on where it was'])]
steps_c = [(270, 'The doorbell rings', ['a callback is asked for (and the', 'forward word set, for a pump)']),
           (420, 'In the task\'s turn', ['the callback runs the SWI (X form) with the', 'task paged in (any turn if no Wimp context)']),
           (570, 'Within the budget', ['40% of each 10 ms, then core 0 has a rest', '(1.19); no limit when every task is idle'])]
for y, t, l in steps_w:
    p.box(80, y, 520, 115, t, l, AMB)
for y, t, l in steps_c:
    p.box(800, y, 520, 115, t, l, GREEN)
p.arrow(340, 235, 340, 268)
p.arrow(600, 320, 798, 320, 'doorbell', lx=-40, ly=-30)
p.arrow(1060, 385, 1060, 418); p.arrow(1060, 535, 1060, 568)
p.arrow(798, 650, 602, 670, 'done', lx=-30, ly=-34)
p.center('A forwarded SWI costs about 3 µs of core 0 on a Pi 4. Fine for a few thousand a second;', 760, p.fr, SOFT)
p.center('batch I/O into bigger reads, and keep SWI-heavy threads on core 0.', 790, p.fr, SOFT)
p.center('Futexes, Yield, ThreadExit, CacheOp, ReadCounter and OS_ReadMonotonicTime never leave the worker.', 820, p.fr, SOFT)
p.save('mwc-forwarded-swi.png')

# 4. A page move with threads running (1.08, 1.09) ------------------------
p = Pic(1400, 1120, 'A page move with threads running (1.35)')
p.label(110, 80, 'RISC OS (core 0)', p.fb, NAVY); p.label(830, 80, 'MWC', p.fb, NAVY)
p.line([(700, 70), (700, 890)], col=DGREY, width=2)
p.box(60, 120, 580, 115, 'A page is to move', ['a PMP claim by page number, a dynamic area', 'needing a specific page, the GPU or VPU'], GREY)
p.box(60, 420, 580, 115, 'The kernel copies the page', ['to its replacement; if the old page is "not', 'mapped" here, through an uncached mapping'], GREY)
p.box(60, 720, 580, 115, 'Service_PagesSafe', ['the move is done: new physical', 'addresses for the same pages'], GREY)
p.box(760, 120, 580, 130, 'Service_PagesUnsafe', ['does a threaded program have the page? A', 'map says at once (1.35); if so, only that', "program's threads are held"], CYAN)
p.box(760, 270, 580, 115, 'Their cores\' doorbells ring', ['a held thread stops at once (1.09),', 'not at its next 1 ms tick'], AMB)
p.box(760, 420, 580, 115, 'Out of every cache (1.08)', ['each moving page a thread may have cached', 'is written back first, so the copy is right'], AMB)
p.box(760, 720, 580, 130, 'Patch and go on', ['just the entries found are rewritten (1.09);', 'TLBs invalidated on every core; the held', 'threads go on. Other tasks never stopped.'], GREEN)
p.arrow(640, 177, 758, 177, 'Unsafe', lx=-30, ly=-30)
p.arrow(1050, 250, 1050, 268); p.arrow(1050, 385, 1050, 418)
p.arrow(758, 477, 642, 477, 'go ahead', lx=-40, ly=-30)
p.arrow(350, 535, 350, 718)
p.arrow(640, 777, 758, 777, 'Safe', lx=-20, ly=-30)
p.center('Threads stopped per move (MWCTest46): Pi 4 893 \u00b5s \u2192 20 \u00b5s; ARMx6 390 \u00b5s \u2192 99 \u00b5s.', 905, p.fr, SOFT)
p.center('Strada stage 2 on the Pi: 805 ms of page-move holds a run with 1.07, none with 1.09.', 935, p.fr, SOFT)
p.center('*Set MWC$PageHold all (before loading) holds every thread for every move, as 1.07 did.', 965, p.fr, SOFT)
p.center('Finding the tasks (1.12): Pi 4 94 \u00b5s \u2192 60 \u00b5s; ARMx6 463 \u00b5s \u2192 245 \u00b5s per move. 1.35: none for a page the map rules out.', 995, p.fr, SOFT)
p.center('If RISC OS crashes inside the move, Safe never comes: MWC lets the threads go on after 3 s (1.27).', 1025, p.fr, SOFT)
p.center('RISC OS on Linux needs none of this: Linux moves the pages and keeps the caches coherent.', 1055, p.fr, SOFT)
p.save('mwc-page-move.png')

# 5. Which MWC loads (1.16) -------------------------------------------------
p = Pic(1400, 1120, 'Which MWC loads?')
p.box(450, 75, 500, 90, 'LoadMWC', ['in !Boot.Resources.!Cores, run by PreDesk-MWC'], GREY)
p.diamond(700, 250, 440, 120, ['Is IXSupport loaded?', '(RISC OS on Linux)'])
p.arrow(700, 165, 700, 188)
p.box(1010, 205, 360, 90, 'Modules.Linux', ['Linux threads in a helper'], CYAN)
p.arrow(920, 250, 1008, 250, 'yes', lx=-20, ly=-28, font=p.fl, lcol=BLUE)
p.diamond(700, 440, 520, 140, ['Modules.iMX6: a Cortex-A9,', "the i.MX6's CBAR (&00A00000)", 'and its DIGPROG ID?'])
p.arrow(700, 310, 700, 368, 'no', lx=14, ly=-12, font=p.fl, lcol=RED)
p.box(1010, 395, 360, 90, 'MWC-A9 loads', ['EPIT2, GPT WAITEN, L2 prefetch'], CYAN)
p.arrow(960, 440, 1008, 440, 'yes', lx=-26, ly=-28, font=p.fl, lcol=BLUE)
p.diamond(700, 650, 520, 130, ['Modules.Pi4: a Cortex-A72,', "and a Pi's doorbells?"])
p.arrow(700, 510, 700, 583, 'no: it refuses', lx=14, ly=-12, font=p.fl, lcol=RED)
p.box(1010, 605, 360, 90, 'MWC loads', ['generic timer, HAL doorbells'], CYAN)
p.arrow(960, 650, 1008, 650, 'yes', lx=-26, ly=-28, font=p.fl, lcol=BLUE)
p.box(450, 800, 500, 100, 'No MWC', ['programs run on core 0, as before'], GREY, edge=DGREY)
p.arrow(700, 715, 700, 798, 'no: it refuses', lx=14, ly=-12, font=p.fl, lcol=RED)
p.center('Each module checks before it touches any hardware, and refuses with an error on a machine', 950, p.fr, SOFT)
p.center("that isn't its own: native builds on RISC OS on Linux (35), the A9 build on other boards (36),", 980, p.fr, SOFT)
p.center('the Pi 4 build on a Pi 2 or 3 (39) or another board (38). LoadMWC hides those errors.', 1010, p.fr, SOFT)
p.center('!Boot.Resources.!Cores holds all three builds, so one install serves every machine.', 1050, p.fr, SOFT)
p.save('mwc-which-build.png')

# 6. MWCJobs ----------------------------------------------------------------
p = Pic(1400, 1010, 'MWCJobs: one function, every core')
p.label(230, 80, 'Your program (core 0)', p.fb, NAVY); p.label(930, 80, 'The worker cores', p.fb, NAVY)
p.line([(700, 70), (700, 800)], col=DGREY, width=2)
p.box(60, 120, 580, 130, 'mwcj_start (row, &picture, 480, 0)', ['makes a job of 480 items and a thread', 'for each worker core, then returns at once'], GREEN)
p.box(60, 330, 580, 130, 'Wimp_Poll as usual', ['on null events, mwcj_poll says how many', 'items are left; or sleep on the poll word'], GREEN)
p.box(60, 650, 580, 130, 'mwcj_poll gives 0', ['the results are all there: use them,', 'then mwcj_end (job)'], GREEN)
for i, c in enumerate((760, 960, 1160)):
    p.box(c, 120, 180, 130, 'Core %d' % (i + 1), ['a thread, with', 'its own stack'], AMB)
    p.arrow(c + 90, 250, c + 90, 328)
p.box(760, 330, 580, 220, 'Each thread, until no items are left', ['take the next item number (one at a time,', 'so a core with easy items does more);', 'call row (&picture, item);', 'one fewer left', '', 'If row crashes, only that thread stops'], AMB)
p.box(760, 650, 580, 130, 'The last item done', ['sets the poll word (in the RMA) to 1', 'and wakes anything waiting; the threads end'], AMB)
p.arrow(640, 185, 758, 185)
p.arrow(350, 250, 350, 328); p.arrow(350, 460, 350, 648)
p.arrow(1050, 550, 1050, 648)
p.arrow(758, 715, 642, 715)
p.center('Without MWC, or with none of its threads to be had, mwcj_poll does the items itself on core 0,', 835, p.fr, SOFT)
p.center('for about as long as you tell it each time, so the same program works on any machine.', 865, p.fr, SOFT)
p.center('mwcj_wait (job) instead of polling: core 0 does items too, and the desktop waits.', 895, p.fr, SOFT)
p.center('BASIC: PROCmwcj_start, FNmwcj_poll, FNmwcj_wait and PROCmwcj_end, with row in its assembler.', 935, p.fr, SOFT)
p.save(os.path.join('..', '..', 'jobs', 'MWCJobs', 'images', 'mwcjobs-how-it-works.png'))
# 7. One module --------------------------------------------------------------
p = Pic(1400, 760, 'Only one module can run the cores')
for x, ok in ((60, True), (740, False)):
    col = (40, 140, 80) if ok else RED
    p.center('One multicore module: works' if ok else 'Two at once: RISC OS crashes', 82, p.fb, col, x, 600)
    if ok:
        p.box(x + 100, 130, 400, 100, 'MWC', ["starts the cores and runs", "every program's threads"], GREEN)
    else:
        p.box(x, 130, 280, 100, 'MWC', ['starts the cores'], PINK, edge=RED)
        p.box(x + 320, 130, 280, 100, 'Another module', ['starts the same cores'], PINK, edge=RED)
    for i in range(4):
        cx = x + 5 + i * 150
        p.box(cx, 420, 140, 110, 'Core %d' % i, ['RISC OS'] if i == 0 else (['threads'] if ok else ['whose?']), GREY if i == 0 else (AMB if ok else PINK), edge=NAVY if ok or i == 0 else RED)
        if i:
            if ok: p.arrow(x + 300, 230, cx + 70, 418, col=col)
            else:
                p.arrow(x + 140, 230, cx + 55, 418, col=RED, width=4); p.arrow(x + 460, 230, cx + 85, 418, col=RED, width=4)
p.line([(700, 80), (700, 560)], col=DGREY, width=2)
p.center('A core can be started once and has one owner. A second module that starts it breaks both.', 590, p.fr, SOFT)
p.center('Any number of programs can share MWC. Only the modules can\'t share the cores.', 622, p.fr, SOFT)
p.center('To change from one multicore module to another, swap them in your boot sequence and restart.', 670, p.fb, NAVY)
p.save('mwc-one-module.png')
print('ok')
