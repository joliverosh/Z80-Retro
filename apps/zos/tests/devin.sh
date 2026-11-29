#!/bin/bash
# tests/devin.sh: CONIN: y AUXIN: por la SIO B (DEVICE de CP/M 3). Con
# CONOUT:=CRT,SIOB y CONIN:=CRT,SIOB, RBTEST recibe sus lineas de la SIO B
# (t_devinb.txt): [HOLA+aXbc]9 y [Q]1. Despues PIP T.TXT=RDR: lee de la SIO B
# (AUXIN:, lo de siempre) hasta el ^Z, y TYPE muestra hola y mundo.
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/DEVICE.COM tests/RBTEST.COM $T/
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_devin.txt -b tests/t_devinb.txt -E 5 -c 20000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep -v "^ \|Physical\|I=Input\|Current\|^CRT\|^$\|AUXIN\|AUXOUT\|LST"
rm -rf $T
