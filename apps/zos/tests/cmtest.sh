#!/bin/bash
# tests/cmtest.sh: el modo de consola de CP/M 3 (BDOS 109) con CMTEST.COM.
# Debe dar: " 03 51" (^C llega como tecla), " CC 78 CC 03 CC 51" (la 11 solo
# con ^C), " 13 51" (^S como tecla), las 256 lineas de CMTEST P con ^S y ^Q,
# y en la segunda pasada (^S sin ^Q) la salida parada: 1 linea y sin END.
cd "$(dirname "$0")/.."
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/CMTEST.COM >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_cm.txt -E 3 -c 6000000000 2>&1 | tr -d '\r' | grep -v '^0123'
echo "=== ^S sin ^Q: lineas $(./emu/zemu build/zos.bin -s build/sd.img -i tests/t_cm2.txt -E 3 -c 6000000000 2>&1 | tr -d '\r' | grep -c '^0123') (esperado 1)"
