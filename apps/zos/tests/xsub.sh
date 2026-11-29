#!/bin/bash
# tests/xsub.sh: XSUB. A.SUB le da a PIP dos copias y la linea vacia que lo
# termina, y despues corre DIR B:. C.SUB le da una sola: PIP vuelve a pedir,
# el .SUB se acabo y la linea vacia sale del teclado. XSUB afuera de un .SUB
# avisa.
cd "$(dirname "$0")/.."
T=$(mktemp -d)
printf 'Hola mundo\r\nlinea dos\r\n\x1a' > $T/T.TXT
printf 'XSUB\r\nPIP\r\nB:=T.TXT\r\nB:X.TXT=T.TXT\r\n\r\nDIR B:\r\n' > $T/A.SUB
printf 'XSUB\r\nPIP\r\nB:Y.TXT=T.TXT\r\n' > $T/C.SUB
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_xsub.txt -E 5 -c 9000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
rm -rf $T
