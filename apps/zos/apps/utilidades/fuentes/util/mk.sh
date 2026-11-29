#!/bin/bash
# mk.sh [prog...]: cada prog.c -> PROG.COM (SDCC, con u.c y cpm.c) y h/prog (Linux, para probar)
set -e
cd "$(dirname "$0")"
mkdir -p obj h
CF="-mz80 --std-sdcc11 --opt-code-size -DRDN=4"
[ obj/crt0.rel -nt crt0.s ] || sdasz80 -g -o obj/crt0.rel crt0.s
[ obj/cpm.rel -nt cpm.c ] || sdcc $CF -c cpm.c -o obj/cpm.rel
[ obj/u.rel -nt u.c ] && [ obj/u.rel -nt u.h ] || sdcc $CF -c u.c -o obj/u.rel
progs="$@"; [ -z "$progs" ] && progs=$(ls *.c | grep -v '^cpm.c$\|^u.c$' | sed 's/\.c$//')
for p in $progs; do
  grep -q "solo para la Z80" $p.c || gcc -O1 -g -Wall -Wno-unused-function -Wno-pointer-sign -o h/$p $p.c u.c
  xo=""; [ -f ${p}_a.s ] && { sdasz80 -g -o obj/${p}_a.rel ${p}_a.s; xo=obj/${p}_a.rel; }
  sdcc $CF -c $p.c -o obj/$p.rel 2>&1 | grep -v "EVELYN\|^$" || true
  sdcc $CF --no-std-crt0 --code-loc 0x0110 --data-loc 0 -o obj/$p.ihx obj/crt0.rel obj/$p.rel $xo obj/u.rel obj/cpm.rel
  python3 - obj/$p.ihx ${p^^}.COM <<'Y'
import sys
mem={}
for l in open(sys.argv[1]):
    l=l.strip()
    if not l.startswith(':'): continue
    n=int(l[1:3],16); a=int(l[3:7],16); t=int(l[7:9],16)
    if t==0:
        for i in range(n): mem[a+i]=int(l[9+2*i:11+2*i],16)
hi=max(mem); b=bytes(mem.get(i,0) for i in range(0x100,hi+1))
open(sys.argv[2],'wb').write(b); print(f"{sys.argv[2]}: {len(b)} bytes")
Y
done
