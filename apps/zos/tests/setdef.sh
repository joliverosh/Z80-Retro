#!/bin/bash
# tests/setdef.sh: SETDEF de CP/M 3 (cadena de unidades, ORDER, TEMPORARY,
# fecha) y '!' entre ordenes. T.SUB tiene "VER!DIR T.SUB" y "VER"; XREF.SUB
# dice VER: con ORDER=(SUB,COM) XREF corre el .SUB y B:XREF.COM el programa
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/SETDEF.COM $U/XREF.COM $T/
printf 'VER!DIR T.SUB\r\nVER\r\n\x1a' > $T/T.SUB
printf 'VER\r\n\x1a' > $T/XREF.SUB
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_setdef.txt -E 6 -c 20000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
rm -rf $T
