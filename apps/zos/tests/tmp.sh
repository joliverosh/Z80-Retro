#!/bin/bash
# tests/tmp.sh: los .$$$ que no van a la tarjeta en el acto (1.0.6).
#  1) CORTES: un guion de tuberias, PIP, COPY, REN y ERA con un corte de luz (-c) en N momentos;
#     al arrancar de nuevo, CHKDSK no puede encontrar bloques de mas de un archivo.
#  2) Un .$$$ que queda despues del programa: a los 8 s del indicador esta entero en la tarjeta.
#  3) Renombrado y corte enseguida: el archivo nuevo tiene sus datos.
#  4) Borrar mientras otro programa escribe: los datos del otro no se tocan.
cd "$(dirname "$0")/.."
N=${1:-12}; T=$(mktemp -d); I=$T/sd.img
python3 - "$T" <<'E'
import sys,random
random.seed(5); t=sys.argv[1]
open(t+'/BIG.TXT','wb').write(b''.join(b'%06d %s\r\n'%(i,bytes(random.choice(b'ABCDEFGHIJ') for _ in range(23))) for i in range(1500)))
open(t+'/MED.TXT','wb').write(b''.join(b'%06d medio\r\n'%i for i in range(900)))
E
sd() { rm -f $I; python3 tools/mksd.py $I 80 tests/WBG.COM $T/BIG.TXT $T/MED.TXT >/dev/null; }
z() { ./emu/zemu build/zos.bin -s $I -i $1 -E ${3:-4} -c $2 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
o() { for l in "$@"; do echo "$l"; echo '~A>'; done; }
for k in 1 2 3; do o 'TYPE BIG.TXT > T1.$$$' "PIP Y$k.TXT=MED.TXT" 'ERA T1.$$$' "COPY BIG.TXT X$k.TXT" 'TYPE MED.TXT | WC' "TYPE MED.TXT > Z.\$\$\$" "COPY MED.TXT W$k.TXT" "REN R$k.TXT=Z.\$\$\$" "ERA X$k.TXT" "PIP V$k.TXT=BIG.TXT" "ERA W$k.TXT"; done > $T/a.txt
o 'CHKDSK A:' 'DIR' > $T/c.txt
mal=0
for i in $(seq 1 $N); do sd; z $T/a.txt $((60000000 + i * ${PASO:-41000000})) >/dev/null
  z $T/c.txt 600000000 > $T/c.out; grep -aq 'files, ' $T/c.out || { echo "corte $i: CHKDSK no termino"; mal=1; }
  if grep -aqi 'more than\|cross\|invalid\|bad' $T/c.out; then echo "corte $i:"; grep -ai 'more than\|cross\|invalid\|bad\|used' $T/c.out; mal=1; fi; done
[ $mal = 0 ] && echo "1) $N cortes: ningun bloque cruzado"
sd; { o 'TYPE BIG.TXT > Q.$$$' 'SLEEP 8'; } > $T/b.txt; z $T/b.txt 250000000 9 >/dev/null
o 'CMP BIG.TXT Q.$$$' 'CHKDSK A:' > $T/d.txt; echo "2)"; z $T/d.txt 400000000 | grep -ai 'identical\|differ\|equal\|same\|errors\|not found'
sd; o 'TYPE BIG.TXT > Q.$$$' 'REN Q.TXT=Q.$$$' 'UPTIME' > $T/b.txt; z $T/b.txt 2000000000 0 >/dev/null
o 'CMP BIG.TXT Q.TXT' 'CHKDSK A:' > $T/d.txt; echo "3)"; z $T/d.txt 400000000 | grep -ai 'identical\|differ\|equal\|same\|errors\|not found'
sd; o 'WBG 1 &' 'TYPE BIG.TXT > T1.$$$' 'ERA T1.$$$' 'TYPE MED.TXT | WC' 'COPY BIG.TXT X.TXT' 'ERA X.TXT' 'TYPE BIG.TXT > T1.$$$' 'ERA T1.$$$' 'SLEEP 20' 'CHKDSK A:' > $T/b.txt
echo "4)"; z $T/b.txt 2000000000 | grep -a 'WBG [OB]\|errors\|more than'
rm -rf $T
