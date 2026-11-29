#!/bin/bash
# tests/rbtest.sh: la BDOS 10 con la edicion de CP/M 3 (RBTEST.COM). Muestra
# como queda la pantalla (tools/screen.py, con pyte): cada linea escrita y,
# debajo, [lo que recibio el programa] y su largo. Debe dar HOLA+aXbc (DE = 0),
# abc (^K), Yhola (^B), ef (^X), ab (BS), ab (^G), xyz (^U ^W), xyz (^W),
# aZb (^B ^F), abc# y abc (^R), Q.
cd "$(dirname "$0")/.."
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/RBTEST.COM >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_rb.txt -E 3 -c 6000000000 2>/dev/null | python3 tools/screen.py
