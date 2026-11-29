#!/bin/bash
# tests/page.sh: SETDEF [UK]/[US]/[YMD] en el DATE del shell, y [PAGE] en TYPE:
# sin [PAGE] las 60 lineas de L.TXT salen de una vez; con [PAGE] para en la 23
# y en la 46 ([more]); ^C en la segunda corta el resto. Redirigida no para
# (WC cuenta 60).
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/SETDEF.COM $T/
python3 -c "
import sys
open(sys.argv[1],'wb').write(b''.join(b'linea %02d\r\n'%i for i in range(1,61))+b'\x1a')" $T/L.TXT
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_page.txt -E 5 -c 20000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
rm -rf $T
