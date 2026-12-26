# (how the runs were made, through our test machines' agent; its paths are ours)
# vers.sh MACHINE TAG SETS ORDER... : on each MWC version in turn, from one Obey file, mwcbench (SETS has m) and sysbench and 7-Zip (SETS has r); ends with 1.24 loaded
# Copyright (c) 2026 Andrew Youll. MIT licence
[ $1 = TestAgent ] && { B='SDFS::ePic.$'; M=Pi4; } || { B='SCSI::HardDisc4.$'; M=iMX6; }
cd $HOME/mnt/RiscOS/$1; export TA_USER=multicore TA_TASK="benchmarking MWC 1.18 to 1.24 (20 min, desktop stops)"; D="$B.Test"; T=$2; S=$3; shift 3; O=queue/v$T; mkdir -p $O; R=$HOME/mnt/RiscOS/Multicore; P=$R/_to_delete/v124
cp $P/$M-1*,ffa $P/bench,ff8 $R/apps/sysbench/sysbench,ff8 $R/apps/7zip/7zz,ff8 $O/
timeout 170 ./ask.sh -w ${W:-140} va$T 'shot queue/va.png 2' 'cli MWCInfo' 'sum 1500 1080 420 120' 'sleep 2' 'sum 1500 1080 420 120' > $O/a.txt 2>&1
grep -q "threads: 0 live" $O/a.txt && [ $(grep -E "^[0-9a-f]{8}$" $O/a.txt | sort -u | wc -l) = 2 ] || { echo "STOP $1"; tail -3 $O/a.txt | cut -c1-200; exit 1; }
{ for v in "$@"; do echo "RMLoad $D.V$v"
 case $S in *m*) echo 'WimpSlot 12000K 12000K'; echo "Run $D.MBen $D.VO$v { > null: }";; esac
 case $S in *r*) echo 'Set UnixLib$MWC 1'; echo 'WimpSlot -min 32000K -max 32000K'; echo "$D.VSB cpu --threads=4 --time=5 run { > $D.VA$v }"; echo "$D.VSB threads --threads=4 --time=5 run { > $D.VB$v }"; echo "$D.VSB memory --threads=4 --memory-total-size=20G --time=5 run { > $D.VC$v }"; echo 'WimpSlot -min 200000K -max 200000K'; echo "$D.V7Z b 2 -md22 -mmt4 { > $D.VZ$v }"; echo 'Unset UnixLib$MWC';; esac
done; echo "RMLoad $D.V118"; echo "RMLoad $D.V124"; echo "Echo done { > $D.VDone }"; } > $O/vgo,feb
Q=(); for v in 118 119 120 121 124; do Q+=("put $O/$M-$v,ffa $D.V$v ffa"); done
case $S in *r*) Q+=("put $O/sysbench,ff8 $D.VSB ff8" "put $O/7zz,ff8 $D.V7Z ff8");; esac
timeout 100 ./ask.sh -w 40 vb$T "${Q[@]}" "put $O/bench,ff8 $D.MBen ff8" "put $O/vgo,feb $D.VGo feb" > $O/b.txt 2>&1; grep -c "bytes, checked" $O/b.txt
timeout 60 ./ask.sh vd$T "cli Remove $D.VDone" >/dev/null 2>&1; timeout 60 ./ask.sh vc$T "task Obey $D.VGo" 2>&1 | tail -1; echo "started $1 $(date +%T)"
