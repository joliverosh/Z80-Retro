#!/bin/bash
# zprof.sh "programa" [opciones de BC] [n]: tiempo en zemu y perfil por funcion
cd /tmp/claude-0/bc
sed -E '/^static [^=;]*\(/s/^static //' bc.c > pf/bc.c; cp lib.h plat.h cpm.h pf/
(cd pf && sdcc -mz80 --std-sdcc11 ${PCF:---opt-code-size} -c bc.c -o bc.rel 2>&1 | grep -i " error" ; sdcc -mz80 --std-sdcc11 --opt-code-size --no-std-crt0 --code-loc 0x0110 --data-loc 0 -o bc.ihx ../obj/crt0.rel bc.rel ../obj/bcz.rel ../obj/plat_cpm.rel ../obj/cpm.rel && python3 -c "
mem={}
for l in open('bc.ihx'):
    l=l.strip(); n=int(l[1:3],16); a=int(l[3:7],16); t=int(l[7:9],16)
    if t==0:
        for i in range(n): mem[a+i]=int(l[9+2*i:11+2*i],16)
hi=max(mem); open('BC.COM','wb').write(bytes(mem.get(i,0) for i in range(0x100,hi+1)))
")
W=/tmp/claude-0/bc/pf/w; mkdir -p $W; cd $W
rm -f s.img; python3 /tmp/claude-0/zb/zos/tools/mksd.py s.img 24 /tmp/claude-0/bc/pf/BC.COM >/dev/null
printf "BC $2\n~A\n$1\nquit\n~A>\n" > bt.txt; rm -f profu.out
PROF=1 timeout 900 /tmp/claude-0/zemu2 /tmp/claude-0/zos.nuevo.bin -s s.img -i bt.txt -E 2 -c 80000000000 2>&1 | tr -d '\r' | grep -a "emulados\|rror" 
python3 - $W/profu.out <<'Y'
import sys
t=sum(int(l.split()[1]) for l in open(sys.argv[1])); print(f'programa: {t/7372800:.2f} s')
Y
python3 /tmp/claude-0/bc/uprof.py /tmp/claude-0/bc/pf/bc.map profu.out ${3:-10}
