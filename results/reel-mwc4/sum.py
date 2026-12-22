# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
import re,sys
for fn in sys.argv[1:]:
    L=open(fn,errors='replace').read().splitlines()
    pics=0;t=0;asl=[];conv=[];dec=[];last=None;ends=None;wk=0;conv_busy=0;conv_idle=0;cl=0
    first=None
    for l in L:
        m=re.search(r'^\s*([\d.]+) pos ([\d.]+).*?(\d+) late.*?(\d+) skip spells.*?(\d+) late skips.*?(\d+) clock slips.*?(\d+) pictures in ([\d.]+) s, asleep (\d+)%; ms a picture: decode ([\d.]+).*?convert ([\d.]+)',l)
        if m:
            if first is None: first=float(m.group(1))
            pics+=int(m.group(7)); t+=float(m.group(8)); asl.append(int(m.group(9)))
            if int(m.group(7)): dec.append(float(m.group(10))); conv.append(float(m.group(11)))
            last=m.groups(); ends=float(m.group(1))
        m=re.search(r'converted (\d+) with it busy.*?(\d+) with it idle',l)
        if m: conv_busy+=int(m.group(1)); conv_idle+=int(m.group(2))
        if re.search('worker',l,re.I): wk+=1
    print(f"{fn}: shown {pics} in {t:.1f}s = {pics/max(t,.01):.1f}/s; final pos {last[1]} at {ends}; late {last[2]}, skip spells {last[3]}, late skips {last[4]}, clock slips {last[5]}; asleep avg {sum(asl)/len(asl):.0f}%; decode avg {sum(dec)/max(len(dec),1):.1f} ms, convert avg {sum(conv)/max(len(conv),1):.1f} ms; HEVC conv busy {conv_busy} idle {conv_idle}; 'worker' lines {wk}")
