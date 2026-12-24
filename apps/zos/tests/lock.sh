#!/bin/bash
# tests/lock.sh: borrar, renombrar o crear encima de un archivo que otro proceso esta escribiendo
# (1.0.7). Todo lo que se intenta mientras LKHOLD escribe da "File Currently Open" y LKHOLD termina
# "OK"; al cerrarlo, al borrarlo el mismo o al matarlo, el archivo queda libre. CHKDSK sin errores.
# Con la 1.0.6: ERA lo borraba y LKHOLD terminaba "BAD".
cd "$(dirname "$0")/.."
T=$(mktemp -d); python3 -c "open('$T/BIG.TXT','wb').write(b'0123456789ABCDEF0123456789ABCD\\r\\n'*256)"
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/LKHOLD.COM $T/BIG.TXT >/dev/null
p() { for l in "$@"; do echo "$l"; echo '~A>'; done; }
{ echo '~A>'; echo 'LKHOLD A &'; echo '~WRITING'
p 'ERA LOCK.DAT' 'ERA *.DAT' 'REN X.DAT=LOCK.DAT' 'COPY BIG.TXT LOCK.DAT' 'TYPE BIG.TXT > LOCK.DAT' 'COPY BIG.TXT B.TXT' 'ERA B.TXT' 'SLEEP 15' 'DIR *.DAT' 'REN Y.DAT=LOCK.DAT' 'ERA Y.DAT'
echo 'LKHOLD A &'; echo '~WRITING'; p 'PIP LOCK.DAT=BIG.TXT' 'SLEEP 15'
echo 'LKHOLD U &'; echo '~WRITING'; p 'ERA LOCK.DAT' 'SLEEP 15'
p 'LKHOLD D' 'DIR *.DAT'
echo 'LKHOLD A &'; echo '~WRITING'; p "KILL ${PID:-8}" 'SLEEP 1' 'ERA LOCK.DAT' 'PS' 'ERA *.$$$' 'CHKDSK A:' 'DIR'; } > $T/g.txt
./emu/zemu build/zos.bin -s build/sd.img -i $T/g.txt -E 5 -c 6000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | sed '1,/sh: pid/d'
rm -rf $T
