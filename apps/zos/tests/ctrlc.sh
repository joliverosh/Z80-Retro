#!/bin/bash
# tests/ctrlc.sh: Ctrl-C contra programas desbocados que no llaman a la BDOS.
#  LAZO   (JR $)                                  -> Killed
#  HALT   (HALT; JR -3)                           -> Killed
#  LLENA2 (pone 00 en 0000-00FF y 0200-FBFF, toda su memoria menos el codigo, y JR $) -> Killed
# No se pueden matar, y aqui no se prueban: DI y un lazo (sin interrupciones no hay
# Ctrl-C; el NMI solo puede venir de una tarjeta del bus y 0066h cae en el FCB de
# CP/M), ni un programa que escribe en FC00-FFFF (el puente con el nucleo).
cd "$(dirname "$0")/.."
T=$(mktemp -d)
python3 - "$T" <<'P'
import sys
d=sys.argv[1]
open(d+'/LAZO.COM','wb').write(bytes([0x18,0xFE]))
open(d+'/HALT.COM','wb').write(bytes([0x76,0x18,0xFD]))
open(d+'/LLENA2.COM','wb').write(bytes([0x21,0,0,0x36,0,0x23,0x7C,0xB7,0x20,0xFA,
    0x21,0,2,0x36,0,0x23,0x7C,0xFE,0xFC,0x20,0xF8,0x18,0xFE]))
P
rm -f build/sd.img
python3 tools/mksd.py build/sd.img 80 $T/LAZO.COM $T/HALT.COM $T/LLENA2.COM >/dev/null
for p in LAZO HALT LLENA2; do printf '~A>\n%s\n!wait 2000\n\003\\n\n!wait 1500\n\n' $p; done > $T/g.txt
printf 'PS\n~A>\n' >> $T/g.txt
timeout 300 ./emu/zemu build/zos.bin -s build/sd.img -i $T/g.txt -E 6 -c 3000000000 2>&1 | tr -d '\r' \
  | grep -E '^A>(LAZO|HALT|LLENA2)|Killed|lazo|halt|llena'
rm -rf $T
