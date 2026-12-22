#!/bin/bash
# tests/alv.sh: lo que arreglo la 1.0.5.
#  1) Dos WBG a la vez (cada uno escribe 64 KB y los verifica) mientras RST13 llama 150 veces a la
#     BDOS 13: los dos "WBG OK" y CHKDSK sin errores. Con la 1.0.4: "WBG BAD DATA" y decenas de
#     bloques usados por mas de un archivo.
#  2) La tarjeta acepta un bloque y no lo graba (!werr: solo lo dice la CMD13): se reintenta, WBG OK.
#  3) ITEST: el programa pone I = 0 e IM 1 y llama a la BDOS. Con la 1.0.4 se colgaba todo.
#  4) TYPE a un disco lleno: avisa.
cd "$(dirname "$0")/.."
T=$(mktemp -d); python3 -c "open('$T/BIG.TXT','wb').write(b'0123456789ABCDEF0123456789ABCD\\r\\n'*2048)"
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 tests/WBG.COM tests/RST13.COM tests/ITEST.COM $T/BIG.TXT >/dev/null
cat > $T/g.txt <<'E'
WBG 1 &
WBG 2 &
RST13
~A>
SLEEP 25
~A>
CHKDSK A:
~A>
!werr 0 1
WBG 3
~WBG
~A>
ITEST
~A>
RAMDISK 32
~A>
TYPE BIG.TXT > G:X.TXT
~A>
CHKDSK A:
~A>
E
./emu/zemu build/zos.bin -s build/sd.img -i $T/g.txt -E 5 -c 2000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep -a 'WBG [OB]\|blocks used\|No errors\|^\.\.\|incomplete'
rm -rf $T
