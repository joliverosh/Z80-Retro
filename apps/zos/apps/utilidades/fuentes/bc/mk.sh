#!/bin/bash
# mk.sh: BC.COM (SDCC) y hbc (Linux, para comparar con GNU bc)
set -e
cd "$(dirname "$0")"
python3 mklib.py
gcc -O1 -g -Wall -Wno-unused-function -o hbc bc.c plat_host.c
gcc -O1 -g -Wall -Wno-unused-function -o hdc dc.c plat_host.c
mkdir -p obj
CF="-mz80 --std-sdcc11 --opt-code-size"
sdasz80 -g -o obj/crt0.rel crt0.s
sdcc $CF -c cpm.c -o obj/cpm.rel
sdcc $CF -c plat_cpm.c -o obj/plat_cpm.rel
sdcc $CF -c bc.c -o obj/bc.rel
sdasz80 -g -o obj/bcz.rel bcz.s
sdcc $CF --no-std-crt0 --code-loc 0x0110 --data-loc 0 -o obj/bc.ihx obj/crt0.rel obj/bc.rel obj/bcz.rel obj/plat_cpm.rel obj/cpm.rel
python3 - obj/bc.ihx BC.COM <<'Y'
import sys
mem={}
for l in open(sys.argv[1]):
    l=l.strip()
    if not l.startswith(':'): continue
    n=int(l[1:3],16); a=int(l[3:7],16); t=int(l[7:9],16)
    if t==0:
        for i in range(n): mem[a+i]=int(l[9+2*i:11+2*i],16)
hi=max(mem); b=bytes(mem.get(i,0) for i in range(0x100,hi+1))
open(sys.argv[2],'wb').write(b); print(f"{sys.argv[2]}: {len(b)} bytes, hasta {hi:04X}h")
Y
# DC: los mismos numeros (num.inc, bcz.s) y la misma maquina (plat_cpm.c)
sdcc $CF -c dc.c -o obj/dc.rel
sdcc $CF -DRESERVA=10240 -c plat_cpm.c -o obj/plat_dc.rel   # mas pila: las macros se anidan
sdcc $CF --no-std-crt0 --code-loc 0x0110 --data-loc 0 -o obj/dc.ihx obj/crt0.rel obj/dc.rel obj/bcz.rel obj/plat_dc.rel obj/cpm.rel
python3 - obj/dc.ihx DC.COM <<'Y'
import sys
mem={}
for l in open(sys.argv[1]):
    l=l.strip()
    if not l.startswith(':'): continue
    n=int(l[1:3],16); a=int(l[3:7],16); t=int(l[7:9],16)
    if t==0:
        for i in range(n): mem[a+i]=int(l[9+2*i:11+2*i],16)
hi=max(mem); b=bytes(mem.get(i,0) for i in range(0x100,hi+1))
open(sys.argv[2],'wb').write(b); print(f"{sys.argv[2]}: {len(b)} bytes, hasta {hi:04X}h")
Y
