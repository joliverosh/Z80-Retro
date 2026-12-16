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
asm apps/edit edit.asm
python3 tools/mksys.py kernel/build/kernel.bin kernel/build/shell.bin kernel/build/kernel2.bin build/ZOS.SYS
ZR=${ZR:-../zr}
# H: de la flash: solo el sistema. Los juegos y demostraciones (TETRIS, SNAKE,
# LIFE, MANDEL, PI1K, BENCH, FACTOR y los .BAS menos HANOI y PALITOS, que usan
# las pruebas) van en el disco 152 (apps/utilidades/H).
H=""
# Los de apps/cpmc van armados con apps/cpmc-zos.patch (camino rapido de ZOS,
# entrada redirigida en GREP, WC, MORE y los filtros): los .COM de apps/cpmc
# del repositorio no lo traen, asi que se toman de apps/hflash (los mismos que
# van en la flash desde la 0.8.1). CLOCK (asm/clock.z80) ya reconoce ZOS solo.
for f in apps/hflash/{VI,MD,MORE,GREP,WC,HEAD,CAT,SORT,UNIQ,SED,AWK,TR,CUT,NL,TAC,REV,ZAS,HEXDUMP,CMP,SHA256,ZIP,UNZIP,CALC}.COM \
         $ZR/apps/cpmc/CLOCK.COM apps/hflash/TALK.COM \
         apps/utilidades/H/TAIL.COM apps/utilidades/H/LESS.COM apps/XFER.COM apps/edit/EDIT.COM $ZR/apps/mpm/prl/SDIR.PRL $ZR/apps/mpm/prl/SHOW.PRL $ZR/apps/mat/PRIMOS.COM $ZR/apps/basic/bas/{HANOI,PALITOS}.BAS; do
  [ -f "$f" ] && H="$H $f"
done
# SUBMIT.COM de CP/M 2.2 no va: deja $$$.SUB para el CCP y el shell de ZOS no lo lee (SUBMIT es orden del shell)
python3 tools/pkgx.py $ZR/images/cpm22apps.pkg build/pkg MBASIC.COM PIP.COM STAT.COM ED.COM DUMP.COM ASM.COM LOAD.COM DDT.COM
# MBASIC 5.21 de H: es el de apps/hflash: armado desde la fuente reconstruida
# (github.com/avwohl/mbasic2025, mbasic_521) con apps/mbasic-zos.patch: ^C cada
# 16 sentencias (cada CONST cruza el puente) e INKEY$ cede la CPU (BDOS DDh).
cp apps/hflash/MBASIC.COM build/pkg/MBASIC.COM
python3 tools/mkrom.py build/zos.bin kernel/build/kernel.bin kernel/build/shell.bin kernel/build/kernel2.bin build/pkg/*.COM $H
