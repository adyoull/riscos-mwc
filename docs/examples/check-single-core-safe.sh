#!/bin/sh
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Looks through a program's source for common ways to break MWC's rules: it
# must work on one core without MWC, and mustn't load a multicore module.
#   sh check-single-core-safe.sh SOURCE-DIRECTORY
# Ends with 1 if it found something wrong. A pass isn't proof: test without MWC.
# It reads text only, so save BASIC programs as text first.
D=${1:?usage: check-single-core-safe.sh SOURCE-DIRECTORY}
[ -d "$D" ] || { echo "$D isn't a directory"; exit 2; }
bad=0
look() { grep -rnIE $3 --exclude='*.md' --exclude='check-single-core-safe.sh' --exclude-dir=.git -e "$1" "$D" | head -${2:-5}; }
fail() { echo "FAIL: $1"; [ -n "$2" ] && echo "$2" | sed 's/^/  /'; bad=1; }
warn() { echo "CHECK: $1"; [ -n "$2" ] && echo "$2" | sed 's/^/  /'; }

r=$(look 'RM(Ensure|Load|Run)[[:space:]]+([^[:space:]]*[.:])?(MWC|SMP)([[:space:]"]|$)' 5 -i)
[ -n "$r" ] && fail "it loads or insists on a multicore module. Find MWC at run time, and do without." "$r"
r=$(look 'HAL_SMPStartup')
[ -n "$r" ] && fail "it starts the cores itself. Use MWC's threads." "$r"

r=$(look '(SYS[[:space:]]*"X?MWC_|(SWI|SVC)[[:space:]]+"?X?MWC_|X?MWC_ThreadCreate)')
if [ -n "$r" ]; then
  [ -z "$(look 'SWINumberFromString' 1)" ] && fail "it calls MWC's SWIs but never looks for them (XOS_SWINumberFromString)." "$r"
  [ -z "$(look 'MWC_TaskExit' 1)" ] && fail "it uses MWC's SWIs but never calls MWC_TaskExit." "$r"
fi

for f in pthread_mwc_default_np pthread_attr_setmwc_np; do
  r=$(look "$f" 1)
  [ -n "$r" ] && [ -z "$(look "$f.*weak" 1)" ] && warn "$f isn't declared weak, so an older UnixLib won't link." "$r"
done
r=$(look 'while[[:space:]]*\([^;{]*\)[[:space:]]*;[[:space:]]*(/[*/].*)?$' 200 | grep -vE '\}[[:space:]]*while|\+\+|--|=[^=]')
[ -n "$r" ] && warn "these loops may wait without letting another thread run, which hangs on one core." "$r"
if [ -n "$(look 'pthread_mwc_default_np|pthread_attr_setmwc_np|mwcj_start|MWC_ThreadCreate' 1)" ]; then
  [ -z "$(look '[$](No)?MWC' 1)" ] && warn "there's no switch to keep it on one core, such as MyApp\$NoMWC."
else
  warn "nothing here uses MWC."
fi

[ $bad = 0 ] && echo "Nothing found that breaks the rules. Now test it with MWC not loaded."
exit $bad
