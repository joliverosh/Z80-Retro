#!/bin/bash
# Arma ZOS: nucleo, shell e imagen de la flash (build/zos.bin)
set -e
cd "$(dirname "$0")"
SJ=${SJASMPLUS:-sjasmplus}
mkdir -p kernel/build build
asm() { out=$(cd $1 && $SJ --nologo --msg=err $2 2>&1); echo "$out"; ! echo "$out" | grep -qi "error:"; }
asm kernel kernel.asm
asm shell sh.asm
asm apps xfer.asm
python3 tools/mksys.py kernel/build/kernel.bin kernel/build/shell.bin kernel/build/kernel2.bin build/ZOS.SYS
ZR=${ZR:-../zr}
H=""
for f in $ZR/apps/cpmc/{VI,MD,MORE,GREP,WC,HEAD,TAIL,CAT,SORT,UNIQ,SED,AWK,TR,CUT,NL,TAC,REV,ZAS,BENCH,MANDEL,LIFE,TETRIS,SNAKE,HEXDUMP,CMP,SHA256,ZIP,UNZIP,CALC,FACTOR,CLOCK,TALK}.COM \
         apps/XFER.COM $ZR/apps/mpm/prl/SDIR.PRL $ZR/apps/mpm/prl/SHOW.PRL $ZR/apps/mat/PRIMOS.COM $ZR/apps/pi/PI1K.COM $ZR/apps/basic/bas/*.BAS $ZR/apps/cpmc/HOLA.Z80; do
  [ -f "$f" ] && H="$H $f"
done
python3 tools/pkgx.py $ZR/images/cpm22apps.pkg build/pkg MBASIC.COM PIP.COM STAT.COM ED.COM DUMP.COM ASM.COM LOAD.COM DDT.COM SUBMIT.COM
python3 tools/mkrom.py build/zos.bin kernel/build/kernel.bin kernel/build/shell.bin kernel/build/kernel2.bin build/pkg/*.COM $H
