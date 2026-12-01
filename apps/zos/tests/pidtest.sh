#!/bin/bash
# tests/pidtest.sh: 300 procesos esperados por su pid, pasando la vuelta de
# los pid (FD). Debe dar "PIDTEST OK" y PS sin zombies
cd "$(dirname "$0")/.."
T=$(mktemp -d)
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/PIDTEST.COM tests/NOP.COM >/dev/null
printf '~A>\nPIDTEST\n~A>\nPS\n~A>\nMEM\n~A>\n' > $T/b.txt
./emu/zemu build/zos.bin -s build/sd.img -i $T/b.txt -E 5 -c 30000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
rm -rf $T
