#!/bin/bash
# tests/cpm3.sh: las utilidades de CP/M 3 (de $ZR/apps/cpm3/dri/util) en A:,
# INITDIR B: (en una pasada sola: lo que se escribe mientras corre lo corta)
# y despues las fechas y la etiqueta (t_cpm3b.txt)
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/*.COM $U/HELP.HLP $T/
printf 'Hola mundo\r\nlinea dos\r\n\x1a' > $T/T.TXT
printf '\torg 100h\r\n\tret\r\n\tend\r\n\x1a' > $T/X.ASM
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_cpm3.txt -E 30 -c 9000000000 >/dev/null 2>&1
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_cpm3b.txt -E 30 -c 30000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
rm -rf $T
