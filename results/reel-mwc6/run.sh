#!/bin/bash
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# run.sh ID NAME [playsecs]  (Reel mwc5; prints the PagesUnsafe calls during the run)
cd "$(dirname "$0")/../.." ; ID=$1; N=$2; S=${3:-12}
TA_USER=multicore ./ask.sh $ID "cli MWCInfo" "run SDFS::ePic.\$.Test.MWC.R153.p$N" "sleep 9" "sleep $S" "shot queue/${ID}b.png 2" "move 1598 1168" "click menu" "sleep 2" "click 1598 1140" "sleep 3" "cli MWCInfo" "get SDFS::ePic.\$.Test.MWC.C4.N$N mwc/r153/N$N.txt" > /tmp/$ID.o 2>&1
grep "bytes\|already" /tmp/$ID.o
u=($(grep "pages moved" /tmp/$ID.o | sed 's/.*unsafe \([0-9]*\).*/\1/')); echo "PagesUnsafe during run: $(( ${u[1]} - ${u[0]} ))"
python3 mwc/r151/sum.py mwc/r153/N$N.txt
