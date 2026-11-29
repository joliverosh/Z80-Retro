#!/bin/bash
# tests/b3test.sh: la BIOS de CP/M 3 (B3TEST). Debe dar D, MOVE, BDOS50,
# CRT, "FFFF FF 00" y "B3 OK"
cd "$(dirname "$0")/.."
T=$(mktemp -d)
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/B3TEST.COM >/dev/null
printf '~A>\nB3TEST\n~A>\n' > $T/b.txt
./emu/zemu build/zos.bin -s build/sd.img -i $T/b.txt -E 3 -c 3000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
rm -rf $T
