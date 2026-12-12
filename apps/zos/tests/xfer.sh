#!/bin/bash
# tests/xfer.sh: XFER por la SIO B (pseudoterminal) con sx y sb de lrzsz, en tiempo real.
#  1) XFER R A:P.BIN sobre un P.BIN viejo, bien -> queda el nuevo
#  2) lo mismo sin RTS/CTS (NOFLOW=1) -> el nuevo. Hasta el 11-dic-2026 la SIO se desbordaba y
#     fallaba (quedaba el VIEJO, sin XFERTMP.$$$); ahora XFER lee la SIO directo durante cada bloque
#  3) XFER RB A: con sb -k P.BIN G.BIN, P.BIN ya estaba -> los dos nuevos
#  4) lo mismo sin RTS/CTS y a 230400 (PTYBAUD) -> los dos nuevos
#  5) XFER R A:P.BIN cancelado (el PC no manda nada; tres Ctrl-C) -> queda el VIEJO, sin XFERTMP.$$$
#  6) XFER SB A:P.BIN (con rb en el PC) -> llega igual al PC
#  7) XFER RB sin RTS/CTS, el PC empieza 8 s tarde (la espera va por el nucleo: el primer bloque
#     llega a medias, se descarta y se pide de nuevo) -> los dos nuevos
# Usa build/zos.bin. Tarda unos dos minutos y medio.
cd "$(dirname "$0")/.."
T=$(mktemp -d); cd $T
head -c 7000 /dev/urandom > VIEJO.BIN; head -c 5000 /dev/urandom > P.BIN; head -c 30000 /dev/urandom > G.BIN
Z=$OLDPWD
corre() { # $1 orden de XFER, $2 orden de lrzsz, $3 espera al final
  rm -f sd.img; mkdir -p v; cp VIEJO.BIN v/P.BIN
  python3 $Z/tools/mksd.py sd.img 80 v/P.BIN >/dev/null
  printf '~A>\n%s\n' "$1" > b.txt; : > a.txt
  timeout 200 $Z/emu/zemu $Z/build/zos.bin -s sd.img -i a.txt -b b.txt -P pty.txt -r -E 400 > emu.out 2>&1 &
  EP=$!; sleep 4; PTY=$(cat pty.txt)
  timeout 45 bash -c "$2" < $PTY > $PTY 2>/dev/null
  sleep $3; kill $EP 2>/dev/null; wait $EP 2>/dev/null
  python3 - "$Z" <<'P'
import sys
sys.path.insert(0, sys.argv[1] + '/tools')
from cpmfs import sd_vdisk
fs = sd_vdisk(bytearray(open('sd.img','rb').read()), 1)
def es(f, o):
    d = fs.read(f); o = open(o,'rb').read(); return d[:len(o)] == o
nombres = sorted(n.replace(' ','') for u, n in fs.files())
p = 'nuevo' if es('P.BIN','P.BIN') else 'VIEJO' if es('P.BIN','VIEJO.BIN') else 'ni nuevo ni viejo'
print('   A:', ' '.join(nombres), '| P.BIN:', p, '| G.BIN:', 'nuevo' if 'GBIN' in nombres and es('G.BIN','G.BIN') else '-')
P
}
echo "1) XFER R, bien";               corre "XFER R A:P.BIN" "sx -k P.BIN" 4
echo "2) XFER R, sin RTS/CTS";       NOFLOW=1 corre "XFER R A:P.BIN" "sx -k P.BIN" 4
echo "3) XFER RB";                    corre "XFER RB A:" "sb -k P.BIN G.BIN" 6
echo "4) XFER RB, sin RTS/CTS, 230400"; NOFLOW=1 PTYBAUD=230400 corre "XFER RB A:" "sb -k P.BIN G.BIN" 6
echo "5) XFER R cancelado con Ctrl-C"; corre "XFER R A:P.BIN" "sleep 2; printf '\\003\\003\\003'" 6
echo "6) XFER SB al PC";              mkdir -p pc; rm -f pc/*; corre "XFER SB A:P.BIN" "cd pc && rb" 6
# (XFER manda el nombre en minusculas y el tamano en registros: 7040 bytes)
cmp -s -n 7000 pc/p.bin VIEJO.BIN && echo "   PC: p.bin igual" || echo "   PC: p.bin distinto o no llego"
echo "7) XFER RB, el PC empieza tarde"; NOFLOW=1 corre "XFER RB A:" "sleep 8; sb -k P.BIN G.BIN" 6
cd /; rm -rf $T
