#!/bin/bash
# zrun2.sh dir guion : SD nueva (24 MB: discos 1-5) con los .COM de tort en A:, corre el guion en zemu
Z=/tmp/claude-0/zb/zos; D=$1
rm -f $D/sd.img; python3 $Z/tools/mksd.py $D/sd.img 24 /tmp/claude-0/tort/*.COM >/dev/null
timeout ${TMO:-1500} ${ZEMU:-$Z/emu/zemu} ${ZBIN:-$Z/build/zos.bin} -s $D/sd.img -i "$2" -E ${E:-8} -c ${C:-60000000000} 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
[ -n "$KEEP" ] || rm -f $D/sd.img
