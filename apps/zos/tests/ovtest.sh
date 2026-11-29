#!/bin/bash
# tests/ovtest.sh: BDOS 59 (overlays). Debe dar "00" + las 3 lineas de OVL.DAT
# (la ultima "fin del overlay") y "FF" por el que no esta. Despues OVPRL:
# tests/OVL.PRL (armado para 0100h y 0200h) en 8000h, llamado ahi:
# "00desde el PRL: reubicado"; en 8010h, "FE".
cd "$(dirname "$0")/.."
T=$(mktemp -d)
python3 - $T/OVL.DAT <<'P'
import sys
s=b"".join(b"linea %03d del overlay, para pasar de un registro\r\n"%i for i in range(1,4))+b"fin del overlay\r\n$"
open(sys.argv[1],'wb').write(s+b"\x1a"*(-len(s)%128))
P
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/OVTEST.COM tests/OVPRL.COM tests/OVL.PRL $T/OVL.DAT >/dev/null
printf '~A>\nOVTEST\n~A>\nOVPRL\n~A>\n' > $T/b.txt
./emu/zemu build/zos.bin -s build/sd.img -i $T/b.txt -E 3 -c 3000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep -a -A9 '^A>OVTEST'
rm -rf $T
