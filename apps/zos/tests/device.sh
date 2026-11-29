#!/bin/bash
# tests/device.sh: DEVICE de CP/M 3 (CRT y SIOB). Muestra la consola y,
# al final, lo que salio por la SIO B (siob.out): debe tener el VER
# que se espejo con CONOUT:=CRT,SIOB y el T.TXT del primer PIP LST:
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/DEVICE.COM $U/PIP.COM $T/
printf 'Hola mundo\r\nlinea dos\r\n\x1a' > $T/T.TXT
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_device.txt -E 8 -c 20000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
echo "=== SIO B (siob.out) ==="
tr -d '\r' < siob.out
rm -rf $T
