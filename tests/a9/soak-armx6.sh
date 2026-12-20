#!/bin/bash
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# soak.sh N [mix|46] : one soak round on the ARMx6 with whatever L2 prefetch is set; prints a result line
N=$1; K=${2:-mix}
cd $HOME/mnt/RiscOS/TestAgent2; export TA_USER=multicore TA_TASK="L2 data-prefetch soak (owner asked)"
D='SCSI::HardDisc4.$.mwct'; P=sk$(date +%H%M%S)$N
if [ $K = mix ]; then
  timeout 60 ./ask.sh ${P}a "cli Wipe $D.o44 ~CFR~V" "cli Wipe $D.o46 ~CFR~V" "task Obey $D.tw44s" 'sleep 3' "task Obey $D.tw46" >/dev/null 2>&1
  sleep 80
else
  timeout 60 ./ask.sh ${P}a "cli Wipe $D.o46 ~CFR~V" "task Obey $D.tw46" >/dev/null 2>&1
  sleep 40
fi
timeout 90 ./ask.sh ${P}b 'cli MWCL2Prefetch' "get $D.o44 queue/${P}-o44.txt" "get $D.o46 queue/${P}-o46.txt" > queue/${P}-b.txt 2>&1
pf=$(grep -o "prefetch control &[0-9A-F]*" queue/${P}-b.txt)
r44=""; [ $K = mix ] && r44="t44: $(grep -o 'blocks.*wrong' queue/${P}-o44.txt | grep -o '[0-9]* wrong') stream $(grep -o 'stream rounds [0-9]*' queue/${P}-o44.txt | grep -o '[0-9]*$') $(tail -1 queue/${P}-o44.txt | cut -c1-4) |"
echo "round $N $K ($pf): $r44 t46: $(grep -o 'core 0: [0-9]* cycles' queue/${P}-o46.txt) $(grep -o 'words wrong [1-9][0-9]*' queue/${P}-o46.txt | head -1) $(tail -1 queue/${P}-o46.txt | cut -c1-4)"
