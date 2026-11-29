#!/bin/bash
# tests/ctlp.sh: ^P. En el indicador del shell, ^P VER ^P DIR: el VER sale
# tambien por la impresora (LST: = SIOB, siob.out) y el DIR no. En PIP (BDOS
# 10), ^P CON:=T.TXT ^P CON:=U.TXT: la linea y T.TXT van a la impresora, U.TXT no.
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/PIP.COM $T/
printf 'texto de T\r\n\x1a' > $T/T.TXT
printf 'texto de U\r\n\x1a' > $T/U.TXT
rm -f build/sd.img siob.out; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_ctlp.txt -E 5 -c 20000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep -a -v "^$" | tail -12
echo "=== impresora (siob.out) ==="
tr -d '\r' < siob.out
rm -rf $T
