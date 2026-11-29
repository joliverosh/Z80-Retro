#!/bin/bash
# tests/rotest.sh: archivo y disco de solo lectura y los errores de CP/M 3.
# ERA y REN de un archivo R/O dan "Read/Only File" y no lo tocan; PIP a H:
# da "Read/Only Disk" y PIP termina; con R/W se borra. Tambien BCTEST (el
# conteo de bytes, BDOS 30 con f6'): debe dar 3900.
cd "$(dirname "$0")/.."
T=$(mktemp -d); printf 'hola\r\n\x1a' > $T/T.TXT
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/T.TXT tests/BCTEST.COM >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_ro.txt -E 3 -c 9000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
printf '~A>\nBCTEST\n~A>\n' > $T/b.txt
./emu/zemu build/zos.bin -s build/sd.img -i $T/b.txt -E 3 -c 3000000000 2>&1 | tr -d '\r' | grep -a '^3900\|^[0-9A-F]\{4\}$'
rm -rf $T
