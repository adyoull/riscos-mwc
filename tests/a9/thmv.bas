10 REM thmv: MWC threads' moves and slices, twice 5 s apart, to a file
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 ON ERROR ON ERROR OFF : PRINT REPORT$;" at ";ERL : END
30 DIM b% 256, h%(256), m0%(256), s0%(256)
40 o$="<MWCThMv$Out>" : IF o$="" THEN o$="thmvout"
50 f%=OPENOUT(o$)
60 FOR pass%=0 TO 1
70   BPUT#f%,"pass "+STR$pass%+" t="+STR$TIME
80   h%=0 : n%=0 : tm%=0 : ts%=0
90   REPEAT
100    SYS "MWC_EnumThreads",h% TO h%,t%,w%,st%,c%
110    IF h%<>0 THEN PROCone
120  UNTIL h%=0 OR n%>=256
130  BPUT#f%,"threads "+STR$n%+" moves "+STR$tm%+" slices "+STR$ts%
140  IF pass%=0 THEN T%=TIME : REPEAT UNTIL TIME>T%+500
150 NEXT
160 CLOSE#f%
170 END
180 DEF PROCone
190 LOCAL z%,mv%,sl%,i%,k%,d$
200 SYS "MWC_ReadThread",h%,b%,256 TO z%
210 mv%=b%!48 : sl%=b%!52 : tm%+=mv% : ts%+=sl%
220 d$=""
230 IF pass%=1 THEN k%=-1 : FOR i%=0 TO np%-1 : IF h%(i%)=h% THEN k%=i%
240 IF pass%=1 THEN NEXT : IF k%>=0 THEN d$=" d-moves "+STR$(mv%-m0%(k%))+" d-slices "+STR$(sl%-s0%(k%))
250 IF pass%=0 THEN h%(n%)=h% : m0%(n%)=mv% : s0%(n%)=sl% : np%=n%+1
260 BPUT#f%,"  "+STR$~h%+" "+FNz(b%+64)+" state "+STR$st%+" core "+STR$c%+" moves "+STR$mv%+" slices "+STR$sl%+d$
270 n%+=1
280 ENDPROC
290 DEF FNz(p%) : LOCAL s$ : WHILE ?p%<>0 AND LEN s$<15 : s$+=CHR$?p% : p%+=1 : ENDWHILE
300 =s$
