#!/bin/bash
# tests/xfer.sh: XFER por la SIO B (pseudoterminal) con sx y sb de lrzsz, en tiempo real.
#  1) XFER R A:P.BIN sobre un P.BIN viejo, bien -> queda el nuevo
#  2) lo mismo sin RTS/CTS (NOFLOW=1: la SIO se desborda y falla) -> queda el VIEJO, sin XFERTMP.$$$
#     (hasta el 6-dic-2026 XFER borraba el viejo antes de empezar y, si fallaba, no quedaba ninguno)
#  3) XFER RB A: con sb -k P.BIN G.BIN, P.BIN ya estaba -> los dos nuevos
# Usa build/zos.bin. Tarda unos dos minutos.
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
  timeout 45 $2 < $PTY > $PTY 2>/dev/null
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
echo "2) XFER R, sin RTS/CTS (falla)"; NOFLOW=1 corre "XFER R A:P.BIN" "sx -k P.BIN" 25
echo "3) XFER RB";                    corre "XFER RB A:" "sb -k P.BIN G.BIN" 6
cd /; rm -rf $T
