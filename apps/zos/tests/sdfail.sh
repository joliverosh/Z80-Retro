#!/bin/bash
# tests/sdfail.sh: una tarjeta que falla en SD1 (zemu: !blip, !cdoff, !dead, !alive)
#  t_sdblip:  11 cortes de 60 ms del contacto durante PIP K:=H:*.COM -> los 38 archivos
#             quedan bien (con la 0.8.1 la copia se cortaba: Invalid Drive)
#  t_sdquita: la tarjeta deja de responder y despues se saca -> "SD1 removed, n blocks not written"
#  t_sdmuerta: deja de responder, PIP B: en SD0 sigue (antes: NO DIRECTORY SPACE), vuelve,
#             SYNC y lo pendiente llega: los archivos de K: identicos
cd "$(dirname "$0")/.."
for t in t_sdblip t_sdquita t_sdmuerta; do
  echo "=== $t"
  rm -f build/sd.img build/sd1.img
  python3 tools/mksd.py build/sd.img 80 >/dev/null
  python3 tools/mksd.py build/sd1.img 16 >/dev/null
  timeout 600 ./emu/zemu build/zos.bin -s build/sd.img -S build/sd1.img -i tests/$t.txt -E 10 -c 20000000000 2>&1 \
    | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' \
    | grep -E 'removed|disk error|DIRECTORY|WRITE ERROR|Invalid|file\(s\)|identical|differ|not found'
done
