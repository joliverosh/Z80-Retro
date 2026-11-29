#!/bin/bash
# tests/run.sh guion [segundos-quietos] : SD nueva, corre el guion, muestra la salida
cd "$(dirname "$0")/.."
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/FSTEST.COM tests/BIOSTEST.COM
timeout ${T:-200} ./emu/zemu build/zos.bin -s build/sd.img -i "$1" -E ${2:-4} -c ${C:-20000000000} 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
